# ZMS Azure Lab: Terraform

Azure port of the ZMS AWS lab infrastructure. Terraform builds the network, identities, Key Vault and VMs; Ansible (separate repo) configures everything inside the guests. The design and decisions are in the work-breakdown doc for this project.

## Status

Steps 1-7 and 9 of 9 are written: three ported deployments (`adds`, `web-app`, the ring fence) plus `web-app-adds` (new on Azure). The fourth, `custom`, was removed on 2026-11-03 together with the ZMS microservices app it alone could host. Step 8 (full converge) is Ansible work in the other repo.

| Path | State |
| --- | --- |
| `modules/naming`, `keypair`, `identity`, `secrets` | Written (step 2) |
| `modules/network` | Written (step 3) |
| `modules/ansible-control`, `compute-linux` | Written (steps 4-5) |
| `modules/compute-windows`, `bastion`, `bastion-windows` | Written (step 6) |
| `modules/dns`, `estate`; `deployments/adds`, `web-app` | Written (step 7; `deployments/custom` removed 2026-11-03) |
| `modules/network-ringfence`, `estate-ringfenced`; `deployments/multi-environment-ring-fencing` | Written (step 9) |
| `deployments/web-app-adds` (Service Desk on a chosen distro + AD forest in its own subnet) | Written, 2026-10-21; plan-tested, not applied yet |

**Validation so far.** On 2026-10-16 the four deployments passed `validate` and `fmt` under OpenTofu 1.10.7 with azurerm 5.5.0, built from the same provider source as Terraform's. The naming, subnet, ring address-plan, Windows, Linux and template logic was also evaluated with real inputs, and `verify-ring-fence.sh` was exercised against live sockets for its pass and fail paths. Since then `deployments/web-app` has been applied with HashiCorp Terraform 1.14.4 and converged by Ansible end to end (latest check 2026-10-29: every tier healthy, re-converges report no changes). The other deployments have not yet run against a live estate.

## Prerequisites

- Terraform 1.9 or later (the latest release is recommended for azurerm 5.x).
- Azure CLI, signed in with `az login`, default subscription set.
- On the subscription: **Owner**, or **Contributor + User Access Administrator**, or **Contributor + Role Based Access Control Administrator** constrained to the three roles Terraform assigns (Reader, Key Vault Secrets User, Key Vault Secrets Officer). Role assignments need `Microsoft.Authorization/roleAssignments/write`; purging the vault on destroy needs Contributor-level rights.
- Once per subscription, before step 4 (first VM): register encryption at host and wait for `Registered`. If the subscription cannot register it, set `encryption_at_host_enabled = false` in the deployment's `terraform.tfvars` instead.

  ```powershell
  az feature register --namespace Microsoft.Compute --name EncryptionAtHost
  az feature show --namespace Microsoft.Compute --name EncryptionAtHost --query properties.state
  az provider register --namespace Microsoft.Compute
  ```

- Before step 4, confirm the VM size supports encryption at host and Trusted Launch in your region and that you have quota (the step-4 test uses 2 VMs of 2 vCPUs):

  ```powershell
  az vm list-skus -l centralindia --size Standard_B2ls_v2 --query "[].{size:name, encAtHost:capabilities[?name=='EncryptionAtHostSupported'].value|[0], trustedLaunchDisabled:capabilities[?name=='TrustedLaunchDisabled'].value|[0], restrictions:restrictions[0].reasonCode}" -o table
  az vm list-usage -l centralindia --query "[?contains(name.value,'BSv2') || name.value=='cores'].{name:name.localizedValue, used:currentValue, limit:limit}" -o table
  ```

  If `encAtHost` is not `True`, set `vm_size` to a size that reports it (for example `Standard_D2s_v5`).

## Deployments

| Deployment | Environment | VNet | Builds | Private DNS zone |
| --- | --- | --- | --- | --- |
| `deployments/adds` | `adds` | 10.192.0.0/16 | 5 Windows (dc, adc, rodc, client, share), Windows bastion (default `bastion_type`), control node: 7 VMs. All five in `private-app` (dc, adc, rodc static .10, .11, .12), the control node in `management`. Forest `ad_domain_name` (default `safemarch.local`), published on every Windows VM as the `ADDomain` / `ADNetBIOS` tags | none (the DCs own the forest's DNS) |
| `deployments/web-app` | `webapp` | 10.191.0.0/16 | 4 Ubuntu (web, middleware, db, client), Linux bastion, control node: 6 VMs. The client is in its own `client` subnet (10.191.40.0/24), the control node in `ansible-management` (10.191.60.0/24); `infra` (10.191.50.0/24) is kept empty for infrastructure services | `webapp.internal.local` |
| `deployments/multi-environment-ring-fencing` | `ringfence` | 10.90.0.0/16 | 3 rings (prod, uat, dev) x 4 Ubuntu tiers (web, middleware, db, client), one subnet per tier per ring, ring NSGs open to the whole VNet; shared Linux bastion, control node in the shared `management` subnet: 14 VMs | `ringfence.internal.local` |
| `deployments/web-app-adds` | `webappad` | 10.193.0.0/16 | The `web-app` Service Desk on Ubuntu 22.04/24.04/26.04, RHEL 8/9/10 or SLES 15/16 (`linux_distro`, `linux_os_version`, per tier `tier_os`), plus 2 Windows (dc, rodc) for the forest you name in `ad_domain_name` (prompted if unset), Linux bastion, control node: 8 VMs. The client is in its own `client` subnet (10.193.40.0/24), both DCs in `infra` (10.193.50.0/24, DCs .10 and .12) and the control node in `ansible-management` (10.193.60.0/24) | `webappad.internal.local` (must differ from the forest) |

### Configuring a deployment

Each deployment's `terraform.tfvars.example` lists every setting with its default, in the same sections:

| Section | Variables |
| --- | --- |
| 1. Azure | `subscription_id`, `location` |
| 2. Naming and tags | `name_prefix`, `environment`, `project`, `owner`, `cost_center`, `tags` (your own; `ManagedBy` and the VM contract tags cannot be overridden) |
| 3. Network | `vnet_cidr`, `bastion_allowed_cidrs` (required), `private_dns_zone_name` (not `adds`); `web-app` and `web-app-adds` also `client_subnet_cidr`, `infra_subnet_cidr`, `ansible_management_subnet_cidr` |
| 4. Bastion | `bastion_type`: `linux`, `windows`, `both` or `none` |
| 5. Instance types | `vm_size` (default), `vm_sizes` (per instance: host keys plus `ansible_control`, `bastion`, `windows_bastion`; in the ring fence also a tier key such as `web`); `encryption_at_host_enabled`, `trusted_launch` (both default `true`) |
| 6. Availability zones | `availability_zones` (empty = none), `vm_zones` (per-instance override, `""` = no zone) |
| 7. Control node | `control_repo_url`, `control_repo_branch`, `reconverge_minutes` |
| 8+. Deployment-specific | `adds`: `ad_domain_name` (default `safemarch.local`), `ad_netbios_name`; ring fence: `environments`, `tier_os`, `blocked_egress_rings`; `web-app-adds`: `linux_distro`, `linux_os_version`, `tier_os` (its section 4) and `ad_domain_name`, `ad_netbios_name` (its section 5), so its Bastion to Control node sections are numbered 6-9 |

Passwords go in `secrets.auto.tfvars`: copy the deployment's `secrets.auto.tfvars.example`, which lists only the passwords that deployment uses and what each is for. `terraform plan` rejects a missing or weak `dsrm_password` (at least 8 characters with 3 of lowercase, uppercase, digit, symbol) in `adds` and `web-app-adds`. `terraform plan` also shows the resolved size and zone of every VM in the `instances` output.

What forces a rebuild: changing `name_prefix`, `environment` or `location` (every resource), `windows_admin_password` (every Windows VM, the DCs included), a VM's zone or a Linux host's distro or version (that VM), and `control_repo_url`, `control_repo_branch` or `reconverge_minutes` (the control node only). Size changes are in place with a restart. Changing `ad_domain_name` after the forest exists only changes the tags: Ansible builds a forest once and never renames it, so rebuild the DCs instead.

`reconverge_minutes` sets the estate converge interval (`ansible-estate.timer`); the repo refresh (`ansible-bootstrap.timer`) runs at half of it, minimum 5. Cloud-init writes both as systemd drop-ins (`/etc/systemd/system/ansible-*.timer.d/10-terraform-cadence.conf`), so the Ansible repo's unit files stay unchanged. The value is also in `estate.env` as `ANSIBLE_RECONVERGE_MINUTES`.

Each deployment writes `connection-details.txt` (SSH/RDP/serial-console commands, no secrets) next to its state. Every host in it except the bastions has a private IP only, so its `ssh` and `mstsc` lines work only from inside the VNet or through an SSH config that jumps via the Linux bastion; the file says so. The ring-fence deployment also writes `verify-ring-fence.sh`; `terraform output -raw verify_ring_fence` runs it from the control node and from each ring's web host; with the open ring NSGs every probe should be OPEN, and it exits non-zero if any is BLOCKED (a host firewall or a host-level policy).

**Ring address plan** (as on AWS): shared block 10.90.0.0/20 with public 10.90.0.0/24 and management 10.90.8.0/24; rings prod 10.90.16.0/20, uat 10.90.32.0/20, dev 10.90.48.0/20; tiers web/middleware/db/client at .16/.17/.18/.19 inside prod (likewise for the others). The `environments` list is append-only: position sets each ring's block.

```powershell
cd deployments\web-app
Copy-Item terraform.tfvars.example terraform.tfvars      # set bastion_allowed_cidrs; review sections 2-7
Copy-Item secrets.auto.tfvars.example secrets.auto.tfvars   # then fill in the passwords it lists
terraform init
terraform apply
Get-Content connection-details.txt
Invoke-Expression (terraform output -raw verify_vms)
Invoke-Expression (terraform output -raw verify_control_node)   # uses ..\..\scripts\verify-control-node.sh
```

The first apply pauses for 60 seconds after granting you Key Vault Secrets Officer, so the role has propagated before the secret is written. A 403 on the secret write means it needed longer: re-run `terraform apply`, which succeeds once the role has propagated.

## Decisions that shape this code

| Decision | Effect here |
| --- | --- |
| azurerm 5.x (the doc said 4.x; 5.0 shipped July 2026) | `rbac_authorization_enabled` is required on the vault; no resource providers are registered unless listed in `resource_providers_to_register` |
| Local state | `*.tfstate`, `*.pem` and `secrets.auto.tfvars` are git-ignored |
| Encryption at host, no CMK | No Key Vault key or disk encryption set; the vault holds only the credentials secret, so purge protection stays off |
| Run Command for WinRM | `enabled_for_deployment = false` on the vault |
| One consolidated secret | 8 keys: the 9 AWS keys minus `samba_password` (the Linux file share is gone) |

## Differences from the AWS modules

- **naming** also emits the resource group, Key Vault and secret names, plus a 6-character `computer_name_prefix` for 15-character Windows computer names. The secret name uses hyphens; the AWS `/` is invalid in Key Vault.
- **keypair** no longer registers a key pair (Azure has none) and drops the optional SSM copy; the private key already lives in the consolidated secret.
- **identity** replaces `deployment` and the control node's IAM role with user-assigned identities, created before any VM so role assignments propagate before first boot.
- **network** builds one subnet per tier instead of one per AZ per tier, on the same `cidrsubnet` offsets (0, 10, 20, 30). A deployment can add subnets through the estate's `extra_subnets`: `web-app` and `web-app-adds` add `client` (offset 40), `infra` (50) and `ansible-management` (60), each overridable by CIDR, and each with its own NSG and the NAT Gateway like the tiers. Plan fails early, naming the subnets, if any subnet lies outside `vnet_cidr` or two overlap. No internet gateway, route tables or VPC endpoints: one NAT Gateway serves every subnet, and every subnet has default outbound access disabled. Every NSG keeps Azure's default `AllowVnetInBound`, which is the Azure form of the flat AWS workload security group; the only custom rule admits tcp/22 and tcp/3389 from `bastion_allowed_cidrs` to the public subnet. Subnets cannot carry tags in Azure, so the `Tier` tag is on each subnet's NSG.
- **compute-linux** replaces compute-ubuntu, -rhel, -sles and -amazonlinux. Hosts are a map keyed by a stable host key, so adding or removing one never replaces another. Contract tags (`OS=linux`, `Distro`, `Role`, and `OSVersion` whenever a version is set: always on RHEL and SLES, on Ubuntu only when `os_version` is given, which `web-app-adds` always does) are applied last and cannot be overridden. A host can name its subnet (`subnet`, default `private-app`); `web-app` and `web-app-adds` put the client in `client`. The `linux_hosts` output and `connection-details.txt` report each host's real version (Ubuntu 22.04, 24.04 or 26.04). `admin_username` per distro (`ubuntu`, `ec2-user`, `ec2-user`) matches the Ansible `distro_*.yml` files. No per-VM NSG and no `trusted_cidrs`: the flat model lives in the subnet NSGs, the ring NSGs included. No SSM user-data, no IMDSv2 block, no `ignore_changes = [ami]`.
- **ansible-control** keeps the AWS cloud-init design (no `packages:` block, five files, self-disabling retry timer, Ansible from the PPA). Its subnet is the estate's `control_subnet`: `management` by default, `ansible-management` in `web-app` and `web-app-adds`. `estate.env` now carries `AZURE_LOCATION`, `AZURE_SUBSCRIPTION_ID`, `AZURE_CLIENT_ID`, `ANSIBLE_AZURE_AUTH_SOURCE=msi`, `ANSIBLE_RESOURCE_GROUP`, `ANSIBLE_KEYVAULT_NAME`, `ANSIBLE_SECRET_NAME`, `ANSIBLE_ESTATE`, `ANSIBLE_RECONVERGE_MINUTES` and `CONTROL_REPO_DIR` (no failure-alert webhook: alerting was removed by design). The bootstrap installs `azure.azcollection`'s Python requirements with `--break-system-packages`. The node is tagged `Role=ansible-control` and `OS=linux`, so it joins `os_linux` and `site.yml`'s Linux baseline converges it too; it has no `Distro` tag, so its `ansible_user` (`ubuntu`) comes from the Ansible repo's `group_vars/role_ansible_control.yml`.
- **compute-windows** keys hosts by a host key of at most 8 characters; the computer name is `<prefix>-<key>` (at most 15). The AWS "first entry must be dc" rule becomes "exactly one dc, at most one adc and one rodc". dc, adc and rodc always get static IPs (default host numbers .10, .11, .12) in the estate's `windows_subnet`: `private-app` by default, `infra` in `web-app-adds`. With the estate's `publish_ad_domain` (on in `adds` and `web-app-adds`) every Windows host is tagged `ADDomain` and `ADNetBIOS`, which the Ansible AD plays use as the forest to build or join; without the tags they fall back to `alcor.co.in`. The admin account comes from `admin_username`/`admin_password` (changing the password rebuilds the VMs, including the DCs). `winrm-bootstrap.ps1` runs through Run Command: same steps as the AWS user-data minus SSM, transcript at `C:\Windows\Temp\winrm-bootstrap.log`, and a non-zero exit code when no 5986 listener exists. Editing the script re-runs it without rebuilding VMs. Windows Update is off (`patch_mode = Manual`).
- **bastion** and **bastion-windows** each get a Standard static public IP and a NIC NSG for their one port (22 or 3389) from `bastion_allowed_cidrs`. Tags as on AWS: Linux `Role=bastion` with no `OS` tag, Windows `OS=bastion`, `Role=bastion`. No user-data: Azure creates the admin account and enables RDP itself.
- **dns** creates the Azure Private DNS zone with auto-registration on the VNet link (VMs register under their computer name), so the AWS per-host A records go. It adds one alias A record per host key (for example `web.<zone>`). The estate warns if the zone name equals the AD forest name while a dc exists.
- **network-ringfence** keeps the AWS address plan and flat routing, but has **no network fence**: each ring has one NSG (shared by its four tier subnets) with no custom rules, so Azure's `AllowVnetInBound` admits the whole VNet and every ring reaches every other ring, as the flat deployments do. Separating rings is left to host-level policy (ZMS microsegmentation). Until 2026-11-03 the NSG allowed its own /20 (100) and the shared /24s (110) and denied the rest of the VNet (4000); the rule list is now an explicit `security_rule = []`, because the attribute is computed and omitting it would keep rules from an earlier apply. `verify-ring-fence.sh` now expects every probe OPEN. Each ring also has its own route table; `blocked_egress_rings` adds `0.0.0.0/0 -> None` to cut that ring's internet egress (Microsoft documents that None drops traffic but not its interplay with NAT Gateway, so confirm on first use). `AppEnv` and `Tier` tags sit on NSGs and route tables, since subnets cannot be tagged.
- **estate-ringfenced** needs no ring logic in compute: one `compute-linux` call with per-host subnets, hosts keyed `<ring>-<tier>`, `Role=<tier>`, `AppEnv=<ring>`. Rings are no longer Ubuntu-only (`tier_os`). The stale AWS comment claiming the `AppEnv` inventory group is missing is not carried over.
- **estate** composes all of the above. It has 29 outputs against AWS's 51: SSM and IAM outputs have no counterpart, and per-host maps replace per-module lists. `connection-details.tftpl` is rewritten: one section per bastion, the control node, Linux and Windows hosts, each with a plain `ssh -i <key> user@<private IP>` (or `mstsc`) command, plus serial console and Run Command for when the network is the problem, and a note that every host except the bastions has a private IP only.
- **secrets** grants the control identity **Key Vault Secrets User** on the vault (the vault holds only this secret). The `attach_secrets_policy` flag and its precondition are kept for the same plan-time-unknown reason as on AWS.
