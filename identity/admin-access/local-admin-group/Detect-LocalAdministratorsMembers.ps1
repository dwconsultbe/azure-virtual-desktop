<#
.SYNOPSIS
    Intune Remediation - DETECTION script.
    Checks that the required Entra ID groups are members of the local Administrators group,
    so AVD admins get local admin rights on Entra joined session hosts.

.NOTES
    Intune settings:
      - Run this script using the logged-on credentials : No  (runs as SYSTEM)
      - Enforce script signature check                  : No
      - Run script in 64-bit PowerShell                 : Yes
    Exit codes: 0 = compliant, 1 = non-compliant (Intune then runs the remediation script).
    Keep $targetSids identical in the remediation script.

    Why not the Intune policy "Local user group membership"? It does not apply to
    Windows multi-session. Why not the Azure RBAC role "Virtual Machine Administrator Login"?
    It only works when the Entra device is linked to its Azure VM, which is not the case on
    hosts from a session host configuration.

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
    Write-Output "Non-compliant: replace the placeholder in `$targetSids with the SID of your Entra group."
    exit 1
}

# --- Compare current members with the target list --------------------------------
try {
    # Resolve the group name from its well-known SID, because the name is
    # localized ("Administrators", "Administrateurs", ...).
    $groupName = (New-Object System.Security.Principal.SecurityIdentifier('S-1-5-32-544')).Translate(
        [System.Security.Principal.NTAccount]).Value.Split('\')[1]

    # Use ADSI (WinNT provider) instead of Get-LocalGroupMember: the cmdlet fails
    # on groups that contain Entra ID SIDs or orphaned SIDs.
    $group = [ADSI]"WinNT://./$groupName,group"

    # Read the SID of every current member (binary ObjectSid -> "S-1-..." string).
    $current = @($group.Invoke('Members')) | ForEach-Object {
        $b = $_.GetType().InvokeMember('ObjectSid', 'GetProperty', $null, $_, $null)
        (New-Object System.Security.Principal.SecurityIdentifier($b, 0)).Value
    }

    $missing = $targetSids | Where-Object { $_ -notin $current }
    if ($missing) { Write-Output "Non-compliant: missing $($missing -join ', ')"; exit 1 }
    Write-Output 'Compliant'; exit 0
}
catch {
    Write-Output "Non-compliant: $($_.Exception.Message)"; exit 1
}
