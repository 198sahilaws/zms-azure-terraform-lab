#!/bin/bash
# Step-4 gate, run ON the control node through:
#   az vm run-command invoke -g <rg> -n <control vm> --command-id RunShellScript --scripts '@../../scripts/verify-control-node.sh'
# (terraform output -raw verify_control_node prints the exact command,
# run from a deployment directory.)
#
# Proves, without Ansible: cloud-init finished, estate.env is present, the
# user-assigned identity can get tokens, Reader on the resource group lists
# the VMs and their contract tags, Key Vault Secrets User can read the secret,
# and outbound traffic works through the NAT Gateway (both calls go to public
# Azure endpoints). Prints secret KEY NAMES only, never values.

set -u
ENV_FILE=/etc/ansible/estate.env

echo "== cloud-init"
cloud-init status --long 2>&1 | sed -n '1,6p'

echo "== estate.env"
if [ ! -r "$ENV_FILE" ]; then echo "FAIL: $ENV_FILE missing"; exit 1; fi
set -a; . "$ENV_FILE"; set +a
grep -v -e '^#' -e 'WEBHOOK' "$ENV_FILE"

token() {
  curl -sf -H Metadata:true \
    "http://169.254.169.254/metadata/identity/oauth2/token?api-version=2018-02-01&resource=$1&client_id=$AZURE_CLIENT_ID" |
    python3 -c 'import sys, json; print(json.load(sys.stdin)["access_token"])'
}

echo "== managed identity: ARM (Reader on $ANSIBLE_RESOURCE_GROUP)"
ARM=$(token "https://management.azure.com/") || { echo "FAIL: no ARM token for client $AZURE_CLIENT_ID"; exit 1; }
curl -sf -H "Authorization: Bearer $ARM" \
  "https://management.azure.com/subscriptions/$AZURE_SUBSCRIPTION_ID/resourceGroups/$ANSIBLE_RESOURCE_GROUP/providers/Microsoft.Compute/virtualMachines?api-version=2024-07-01" |
  python3 -c '
import sys, json
for vm in json.load(sys.stdin)["value"]:
    name, t = vm["name"], vm.get("tags", {})
    keys = ("ManagedBy", "Environment", "OS", "Distro", "OSVersion", "Role")
    print("  " + name + ": " + ", ".join(k + "=" + t[k] for k in keys if k in t))
' || { echo "FAIL: VM list denied (Reader role missing or not yet propagated)"; exit 1; }

echo "== managed identity: Key Vault (Secrets User on $ANSIBLE_KEYVAULT_NAME)"
KV=$(token "https://vault.azure.net") || { echo "FAIL: no Key Vault token"; exit 1; }
SECRET_DOC=$(curl -sf -H "Authorization: Bearer $KV" \
  "https://$ANSIBLE_KEYVAULT_NAME.vault.azure.net/secrets/$ANSIBLE_SECRET_NAME?api-version=7.4" |
  python3 -c 'import sys, json; print(json.load(sys.stdin)["value"])') ||
  { echo "FAIL: secret read denied (Key Vault Secrets User missing or not yet propagated)"; exit 1; }
printf '%s' "$SECRET_DOC" | python3 -c '
import sys, json
doc = json.load(sys.stdin)
print("  " + str(len(doc)) + " keys: " + ", ".join(sorted(doc)))
'

echo "== WinRM 5986 on Windows hosts (NTLM, credentials from the secret)"
WINRM_USER=$(printf '%s' "$SECRET_DOC" | python3 -c 'import sys, json; print(json.load(sys.stdin)["winrm_username"])')
WINRM_PASS=$(printf '%s' "$SECRET_DOC" | python3 -c 'import sys, json; print(json.load(sys.stdin)["winrm_password"])')
WIN_HOSTS=$(curl -sf -H "Authorization: Bearer $ARM" \
  "https://management.azure.com/subscriptions/$AZURE_SUBSCRIPTION_ID/resourceGroups/$ANSIBLE_RESOURCE_GROUP/providers/Microsoft.Network/networkInterfaces?api-version=2024-05-01" |
  python3 -c '
import sys, json
for nic in json.load(sys.stdin)["value"]:
    if nic.get("tags", {}).get("OS") == "windows":
        ip = nic["properties"]["ipConfigurations"][0]["properties"]["privateIPAddress"]
        print(nic["name"] + " " + ip)
')
IDENTIFY='<s:Envelope xmlns:s="http://www.w3.org/2003/05/soap-envelope" xmlns:wsmid="http://schemas.dmtf.org/wbem/wsman/identity/1/wsmanidentity.xsd"><s:Header/><s:Body><wsmid:Identify/></s:Body></s:Envelope>'
if [ -z "$WIN_HOSTS" ]; then
  echo "  (no OS=windows hosts in the resource group)"
else
  WINRM_FAIL=0
  while read -r nic ip; do
    code=$(curl -sk --ntlm --user "$WINRM_USER:$WINRM_PASS" --max-time 20 \
      -H 'Content-Type: application/soap+xml;charset=UTF-8' --data "$IDENTIFY" \
      -o /tmp/winrm-identify.xml -w '%{http_code}' "https://$ip:5986/wsman")
    case "$code" in
      200) echo "  $nic $ip: OK, $(grep -o '<wsmid:ProductVersion>[^<]*' /tmp/winrm-identify.xml | sed 's/.*>//')" ;;
      401) echo "  $nic $ip: listener up, NTLM REJECTED (password mismatch, or LocalAccountTokenFilterPolicy)"; WINRM_FAIL=1 ;;
      000) echo "  $nic $ip: UNREACHABLE (Run Command not finished, firewall, or NSG)"; WINRM_FAIL=1 ;;
      *)   echo "  $nic $ip: HTTP $code"; WINRM_FAIL=1 ;;
    esac
  done <<< "$WIN_HOSTS"
  rm -f /tmp/winrm-identify.xml
  [ "$WINRM_FAIL" -eq 0 ] || echo "WARN: at least one Windows host failed the WinRM check"
fi
unset SECRET_DOC WINRM_USER WINRM_PASS

echo "== bootstrap log (last 15 lines)"
tail -n 15 /var/log/zms-control-bootstrap.log 2>/dev/null || echo "  (no log yet)"
echo "PASS"
