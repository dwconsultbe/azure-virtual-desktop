<#
.SYNOPSIS
    Intune Remediation - REMEDIATION script.
    Adds the missing Entra ID groups to the local Administrators group.
    Only adds members; existing members are never removed (the local admin account and the
    built-in Entra role SIDs for Global Administrator and Device Local Administrator stay).

.NOTES
    Intune settings:
      - Run this script using the logged-on credentials : No  (runs as SYSTEM)
      - Enforce script signature check                  : No
      - Run script in 64-bit PowerShell                 : Yes
    Exit codes: 0 = done, 1 = failed. Intune runs the detection script again afterwards to confirm.
    Keep $targetSids identical in the detection script.

    Source: https://github.com/dwconsultbe/azure-virtual-desktop (MIT License)
#>

# --- Configuration ---------------------------------------------------------------
# Entra ID groups or users, by SID (S-1-12-1-...). Get a group SID with Microsoft Graph:
#   (Get-MgGroup -GroupId '<object-id>' -Property securityIdentifier).SecurityIdentifier
$targetSids = @(
    'S-1-12-1-<your-group-sid>'   # Entra group with your AVD admins
)

# --- Stop when the configuration was not filled in -------------------------------
if ($targetSids | Where-Object { $_ -notmatch '^S-1-12-1(-\d+){4}$' }) {
    Write-Output "Remediation failed: replace the placeholder in `$targetSids with the SID of your Entra group."
    exit 1
}

# --- Add missing members ---------------------------------------------------------
try {
    # Resolve the group name from its well-known SID, because the name is
    # localized ("Administrators", "Administrateurs", ...).
    $groupName = (New-Object System.Security.Principal.SecurityIdentifier('S-1-5-32-544')).Translate(
        [System.Security.Principal.NTAccount]).Value.Split('\')[1]

    # Use ADSI (WinNT provider) instead of Add-LocalGroupMember: the cmdlets fail
    # on groups that contain Entra ID SIDs or orphaned SIDs.
    $group = [ADSI]"WinNT://./$groupName,group"

    # Read the SID of every current member (binary ObjectSid -> "S-1-..." string).
    $current = @($group.Invoke('Members')) | ForEach-Object {
        $b = $_.GetType().InvokeMember('ObjectSid', 'GetProperty', $null, $_, $null)
        (New-Object System.Security.Principal.SecurityIdentifier($b, 0)).Value
    }

    foreach ($sid in $targetSids) {
        # "WinNT://<SID>" adds by SID, so Entra ID objects need no name lookup.
        if ($sid -notin $current) { $group.Add("WinNT://$sid"); Write-Output "Added $sid" }
    }
    exit 0
}
catch {
    Write-Output "Remediation failed: $($_.Exception.Message)"; exit 1
}
