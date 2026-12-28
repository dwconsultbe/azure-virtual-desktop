# Admin group in local Administrators (Intune Remediation)

**For:** administrators of Entra joined AVD host pools, especially host pools with a session host configuration.
**Result:** your Entra admin group is always a member of the local Administrators group on the session hosts.

**In 4 steps:** fill in the group SID, create the remediation, assign it, verify on a host.

> [!IMPORTANT]
> On hosts from a session host configuration, the Azure RBAC role *Virtual Machine Administrator Login* has **no effect**. The Entra device is not linked to its Azure VM. That is why admin rights come from this local group. See the [project README](../README.md) for the background.

## Prerequisites

- [ ] Session hosts are Entra joined and enrolled in Intune
- [ ] Single sign-on is on for the host pool (`enablerdsaadauth:i:1`). The scripts were only tested with single sign-on
- [ ] A role-assignable Entra group with your AVD admins, for example `CG-USR-AVD-ADMINS`
- [ ] A device group with the session hosts, for example `CG-DEV-AVD-SESSIONHOSTS`
- [ ] A license that includes Intune Remediations (Windows Enterprise E3/E5, or the AVD per-user access rights)

## Steps

1. Get the SID of your admin group:

   ```powershell
   Connect-MgGraph -Scopes 'Group.Read.All'
   (Get-MgGroup -GroupId '<object-id-of-your-admin-group>' -Property securityIdentifier).SecurityIdentifier
   ```

2. Put the SID in `$targetSids` in **both** scripts, in place of `S-1-12-1-<your-group-sid>`:

   ```powershell
   $targetSids = @(
       'S-1-12-1-1234567890-1234567890-1234567890-1234567890'   # Entra group with your AVD admins
   )
   ```

3. In the Intune admin center, go to **Devices > Scripts and remediations > Remediations > Create**.
4. Name it, for example, `AVD - Admin group in local Administrators`.
5. Upload `Detect-LocalAdministratorsMembers.ps1` as the detection script and `Remediate-LocalAdministratorsMembers.ps1` as the remediation script.
6. Use these settings:

   | Setting | Value |
   | --- | --- |
   | Run this script using the logged-on credentials | No |
   | Enforce script signature check | No |
   | Run script in 64-bit PowerShell | Yes |

7. Assign the remediation to your device group, with the schedule **Hourly**.

> [!NOTE]
> The remediation only adds members. It never removes the local admin account or the built-in Entra role SIDs for Global Administrator and Device Local Administrator.

## Verify

1. Activate your membership of the admin group in PIM.
2. Sign out of the session host and sign in again. Only disconnecting is not enough.
3. Run:

   ```powershell
   whoami /groups | findstr /i "S-1-5-32-544 S-1-12-1-"
   ```

| Result | Meaning |
| --- | --- |
| `BUILTIN\Administrators` and your group SID | Admin. In a normal prompt, `BUILTIN\Administrators` shows *Group used for deny only*: that is UAC |
| Only the `S-1-12-1-…` line | The group is in your token, but not in local Administrators. Check the remediation status in Intune |
| Nothing | You are not a member yet, or your token is older than the membership. Sign out and in again |

> [!TIP]
> `net localgroup administrators` does not show Entra SIDs. Use `whoami /groups`, or list the members with ADSI as the detection script does.

## Troubleshooting

| Symptom | Cause | Fix |
| --- | --- | --- |
| Output: *replace the placeholder in $targetSids* | The SID was not filled in | Do steps 1 and 2 |
| Admin rights gone after recreating the group | A new group gets a new SID | Put the new SID in both scripts. The old SID stays on the hosts as an unknown SID; remove it by hand if you want |
| Remediation status *Failed* | The script did not run as SYSTEM or in 64-bit | Check the settings in step 6 |
