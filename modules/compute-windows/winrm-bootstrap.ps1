# WinRM-over-HTTPS bootstrap for Ansible, run as SYSTEM by Azure Run Command
# (decision 3). Ported from the AWS compute-windows <powershell> user-data.
#
# Same design as AWS: every step wrapped in its own try/catch with
# ErrorActionPreference Continue, and a transcript at
# C:\Windows\Temp\winrm-bootstrap.log. On AWS the transcript was the only way
# to tell a dead script from a working listener, because EC2Launch opened its
# own 5986 listener. Azure opens none, so a closed 5986 means this script
# failed; the final check below also sets a non-zero exit code, visible with
#   az vm run-command show ... --instance-view
#
# Changes from AWS: no SSM agent step; the admin account is created by Azure
# from admin_username/admin_password, so step 1 only re-asserts group
# membership and the token policy; an existing self-signed certificate is
# reused instead of minting a new one on every run; idempotent firewall rule.

param(
    [string]$AdminUser = ""
)

$ErrorActionPreference = "Continue"
$log = "C:\Windows\Temp\winrm-bootstrap.log"
Start-Transcript -Path $log -Append | Out-Null
Write-Output "=== winrm-bootstrap $(Get-Date -Format o) on $env:COMPUTERNAME ==="

# 1. Administrator account. Skipped on a domain controller, where local groups
#    no longer exist (a re-run after promotion lands here).
try {
    $isDc = (Get-CimInstance Win32_ComputerSystem).DomainRole -ge 4
    if ($AdminUser -and -not $isDc) {
        $inGroup = Get-LocalGroupMember -Group "Administrators" -ErrorAction Stop |
            Where-Object { $_.Name -like "*\$AdminUser" }
        if (-not $inGroup) {
            Add-LocalGroupMember -Group "Administrators" -Member $AdminUser -ErrorAction Stop
        }
        Write-Output "step 1: $AdminUser is in Administrators"
    } else {
        Write-Output "step 1: skipped (domain controller or no AdminUser)"
    }
} catch { Write-Output "WARN step 1 (Administrators membership): $_" }

# Without this, UAC remote token filtering gives a local administrator a
# filtered token over WinRM and every Ansible task fails.
try {
    New-ItemProperty -Path "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\System" `
        -Name "LocalAccountTokenFilterPolicy" -Value 1 -PropertyType DWord -Force -ErrorAction Stop | Out-Null
    Write-Output "step 1: LocalAccountTokenFilterPolicy = 1"
} catch { Write-Output "WARN step 1 (LocalAccountTokenFilterPolicy): $_" }

# 2. (AWS: SSM agent.) Nothing to do: the Azure VM agent is in the image.

# 3. WinRM over HTTPS on 5986.
try {
    # -SkipNetworkProfileCheck: the NIC may be on the Public profile.
    Enable-PSRemoting -Force -SkipNetworkProfileCheck -ErrorAction Stop | Out-Null
    Set-Service -Name WinRM -StartupType Automatic -ErrorAction Stop
    Write-Output "step 3: PSRemoting enabled"
} catch { Write-Output "ERROR step 3 (Enable-PSRemoting): $_" }

$cert = $null
try {
    $cert = Get-ChildItem Cert:\LocalMachine\My |
        Where-Object { $_.Subject -eq "CN=$env:COMPUTERNAME" -and $_.NotAfter -gt (Get-Date).AddDays(30) } |
        Sort-Object NotAfter -Descending | Select-Object -First 1
    if (-not $cert) {
        $cert = New-SelfSignedCertificate -DnsName $env:COMPUTERNAME -CertStoreLocation Cert:\LocalMachine\My -ErrorAction Stop
        Write-Output "step 3: new self-signed certificate $($cert.Thumbprint)"
    } else {
        Write-Output "step 3: reusing certificate $($cert.Thumbprint)"
    }
} catch { Write-Output "ERROR step 3 (certificate): $_" }

try {
    if ($cert) {
        Get-ChildItem WSMan:\localhost\Listener |
            Where-Object { $_.Keys -contains "Transport=HTTPS" } |
            Remove-Item -Recurse -Force -ErrorAction Stop
        New-Item -Path WSMan:\localhost\Listener -Transport HTTPS -Address * `
            -CertificateThumbPrint $cert.Thumbprint -Force -ErrorAction Stop | Out-Null
        Write-Output "step 3: HTTPS listener bound to $($cert.Thumbprint)"
    }
} catch { Write-Output "ERROR step 3 (listener): $_" }

try {
    Set-Item WSMan:\localhost\Service\Auth\Negotiate -Value $true -ErrorAction Stop
    Set-Item WSMan:\localhost\Service\AllowUnencrypted -Value $false -ErrorAction Stop
    Set-Item WSMan:\localhost\Shell\MaxMemoryPerShellMB -Value 2048 -ErrorAction Stop
    Write-Output "step 3: Negotiate on, AllowUnencrypted off, MaxMemoryPerShellMB 2048"
} catch { Write-Output "ERROR step 3 (WSMan settings): $_" }

try {
    if (-not (Get-NetFirewallRule -Name "WinRM-HTTPS-In-5986" -ErrorAction SilentlyContinue)) {
        New-NetFirewallRule -Name "WinRM-HTTPS-In-5986" -DisplayName "WinRM HTTPS (5986)" `
            -Direction Inbound -Protocol TCP -LocalPort 5986 -Action Allow -Profile Any -ErrorAction Stop | Out-Null
    }
    Write-Output "step 3: firewall rule WinRM-HTTPS-In-5986 present"
} catch { Write-Output "ERROR step 3 (firewall): $_" }

try {
    Restart-Service -Name WinRM -Force -ErrorAction Stop
    Write-Output "step 3: WinRM restarted"
} catch { Write-Output "ERROR step 3 (restart WinRM): $_" }

# 4. Self-verification into the transcript, and the exit code.
$exitCode = 0
Start-Sleep -Seconds 5   # let WinRM finish binding after the restart
try {
    Write-Output "--- Administrators"
    if (-not $isDc) { Get-LocalGroupMember -Group "Administrators" | Format-Table -AutoSize | Out-String | Write-Output }
    Write-Output "--- Listeners"
    winrm enumerate winrm/config/listener | Out-String | Write-Output
    $https = Get-ChildItem WSMan:\localhost\Listener | Where-Object { $_.Keys -contains "Transport=HTTPS" }
    $port = Get-NetTCPConnection -LocalPort 5986 -State Listen -ErrorAction SilentlyContinue
    if (-not $https -or -not $port) {
        Write-Output "FAIL: no HTTPS listener on 5986"
        $exitCode = 1
    } else {
        Write-Output "PASS: HTTPS listener on 5986"
    }
} catch { Write-Output "ERROR step 4 (verification): $_"; $exitCode = 1 }

Stop-Transcript | Out-Null
exit $exitCode
