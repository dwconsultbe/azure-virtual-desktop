# Device-Sync after the Entra join (Intune platform script)

**For:** administrators of Entra joined AVD host pools with a session host configuration.
**Result:** the Entra device of each new session host gets its `hostnames` value right after the join. Bastion with Entra ID and RDP with Entra authentication then work without a reboot.

**In 3 steps:** create the platform script, assign it, verify.

> [!IMPORTANT]
> On hosts from a session host configuration, the AVD agent joins the VM to Entra ID after the first boot. Right after that join, the scheduled task `\Microsoft\Windows\Workplace Join\Device-Sync` is **disabled**. Windows only enables it at a later boot. Until then, `hostnames` stays empty, and Bastion with Entra ID and `mstsc` with *Use a web account* fail with **AADSTS293004**: *"The target-device identifier in the request … was not found in the tenant"*.

The script checks that the device is joined, enables the task when it is disabled, starts it and waits for the result.

> [!NOTE]
> This script only fixes `hostnames`. The device is still not linked to its Azure VM, so the RBAC role *Virtual Machine Administrator Login* still has no effect on the host. Admin rights come from [`../local-admin-group/`](../local-admin-group/README.md).

## Prerequisites

- [ ] Session hosts are Entra joined and enrolled in Intune
- [ ] A device group with the session hosts, for example `CG-DEV-AVD-SESSIONHOSTS`

## Steps

1. In the Intune admin center, go to **Devices > Scripts and remediations > Platform scripts > Add > Windows 10 and later**.
2. Name it, for example, `AVD - Device-Sync after Entra join`.
3. Upload `Start-DeviceSync.ps1`.
4. Use these settings:

   | Setting | Value |
   | --- | --- |
   | Run this script using the logged on credentials | No |
   | Enforce script signature check | No |
   | Run script in 64 bit PowerShell Host | **Yes** (the default is No) |

5. Assign the script to your device group.

> [!TIP]
> Intune runs a platform script once per device, after enrollment, so always after the join. When the script exits with code 1, for example because the device is not joined yet, Intune tries again at a later check-in.

## Verify

1. Check the log on the session host:

   ```text
   C:\ProgramData\Microsoft\IntuneManagementExtension\Logs\Start-DeviceSync.log
   ```

   | Log line | Meaning |
   | --- | --- |
   | `Result: 0x0` and `Event 251: … updated successfully` | Done |
   | `Enabled … (was disabled)` | Normal on a new host |
   | `Device is not Entra joined yet` | Intune tries again later |
   | `Task did not complete successfully` | Check the task in Task Scheduler and the *User Device Registration/Admin* event log |

2. Check the Entra device in Graph Explorer (GET, version **beta**):

   ```text
   https://graph.microsoft.com/beta/devices?$filter=displayName eq '<host-name>'&$select=displayName,hostnames,physicalIds
   ```

   `hostnames` must contain the host name.

3. Connect with Bastion and choose **Microsoft Entra ID**.

## Troubleshooting

| Symptom | Cause | Fix |
| --- | --- | --- |
| AADSTS293004 in Bastion or `mstsc` | `hostnames` is empty | Run the script again, or restart the host once |
| Log: `The term 'dsregcmd' is not recognized` | The script ran in 32-bit PowerShell with an old version | Use the current version and set *Run script in 64 bit PowerShell Host* to **Yes** |
| Bastion does not offer *Microsoft Entra ID* | The `AADLoginForWindows` extension is missing | Add it with the Bastion wizard (*Configure Entra ID*). See the [project README](../README.md#4-prepare-the-hosts-for-bastion) |
| Bastion check *IAM role access* is red | No VM login role, for example because your PIM activation ended | Activate the membership of your admin group in PIM again |
