# Admin access on Entra joined AVD session hosts

**For:** administrators of Entra joined Azure Virtual Desktop host pools, especially host pools with a **session host configuration** (automated host pools).
**Result:** your admins get just-in-time local admin rights on the session hosts, and can reach a specific host through Azure Bastion with Microsoft Entra ID.

**In 4 steps:**

1. Create a role-assignable admin group with PIM for Groups.
2. Add the group SID to local Administrators with an Intune Remediation.
3. Run Device-Sync after the Entra join with an Intune platform script.
4. Prepare the hosts for Bastion: the `AADLoginForWindows` extension and RBAC roles.

Background and screenshots are in the blog post [Admin access on automated AVD host pools: why RBAC fails and what works](https://dwconsult.tech/2026/12/28/avd-session-host-configuration-admin-access/).

## Why this is needed

On a classic host, the `AADLoginForWindows` extension joins the VM to Entra ID and links the Entra device to the Azure VM. With a session host configuration, the AVD agent does the join, and there is no link.

| | Classic host pool | Session host configuration |
| --- | --- | --- |
| Who joins the VM to Entra ID | `AADLoginForWindows` extension | AVD agent |
| Entra device linked to the Azure VM | Yes (`profileType: SecureVM`) | No (`profileType: Shared`) |
| RBAC *Virtual Machine Administrator Login* works on the host | Yes | **No** |
| `hostnames` on the Entra device | Filled in | Empty until a later boot |
| Bastion with Entra ID | Works | Fails with AADSTS293004 |

This project gives admin rights through a local group instead of RBAC, and fills in `hostnames` right after the join.

## What is in this folder

| Folder | What it does | Intune type |
| --- | --- | --- |
| [`local-admin-group/`](local-admin-group/README.md) | Adds your Entra admin group to local Administrators, by SID | Remediation |
| [`device-sync/`](device-sync/README.md) | Enables and starts the Device-Sync task after the join, so `hostnames` is filled in | Platform script |

## Prerequisites

- [ ] Entra joined session hosts, enrolled in Intune
- [ ] Single sign-on on for the host pool. Everything here was tested with single sign-on on Windows 11 Enterprise multi-session 25H2
- [ ] Microsoft Entra ID P2 or Microsoft Entra ID Governance, for PIM for Groups
- [ ] A license that includes Intune Remediations (Windows Enterprise E3/E5, or the AVD per-user access rights)
- [ ] Azure Bastion that can reach the session hosts, for example in a peered hub network

## 1. Create the admin group with PIM for Groups

1. Create a security group, for example `CG-USR-AVD-ADMINS`.
2. Turn on **Microsoft Entra roles can be assigned to the group**. You cannot change this later.
3. Go to **Identity Governance > Privileged Identity Management > Groups** and add your admins as **eligible members**.

> [!NOTE]
> In a role-assignable group, only Global Administrators, Privileged Role Administrators and the group owners can add members. Membership means local admin on every host, so keep that list short.

## 2. Add the group SID to local Administrators

Follow [`local-admin-group/README.md`](local-admin-group/README.md).

## 3. Run Device-Sync after the join

Follow [`device-sync/README.md`](device-sync/README.md). Only needed for host pools with a session host configuration.

## 4. Prepare the hosts for Bastion

1. Open the VM in the Azure portal and go to **Bastion**.
2. Choose **Microsoft Entra ID** and click **Configure Entra ID**. The wizard adds the `AADLoginForWindows` extension.
3. Give the admin group these roles:

   | Role | Scope | Why |
   | --- | --- | --- |
   | Virtual Machine Administrator Login | Resource group of the session hosts | The Bastion portal checks it (*IAM role access*) |
   | Reader | Resource group of the session hosts | Needed for Bastion with Entra ID |
   | Reader | The Bastion resource and, with peering, the hub virtual network | Needed for Bastion with Entra ID |

> [!WARNING]
> Don't deploy `AADLoginForWindows` with Azure Policy on these hosts. Added after the AVD agent's join, it fails with *"VM is already joined but not in SecureVM state"*. Added before it, the AVD agent joins the host again and the link is lost.

> [!NOTE]
> The extension does not create the link, and the RBAC roles give no rights on the host itself. The Bastion portal only checks that both exist.

## Support scenario: reach the host of a user

1. Find the host: **Azure Virtual Desktop > Users**, search for the user, tab **Sessions**, column **Active VM**. Or with PowerShell:

   ```powershell
   Get-AzWvdUserSession -ResourceGroupName '<rg>' -HostPoolName '<host-pool>' |
       Where-Object ActiveDirectoryUserName -like '*<user>*' |
       Select-Object Name, ActiveDirectoryUserName, SessionState
   ```

2. Activate your membership of the admin group in PIM.
3. Open the session host in the Azure portal, go to **Bastion**, choose **Microsoft Entra ID** and connect.
4. Check that you are an admin with `whoami /groups`.

> [!TIP]
> Bastion with Entra ID signs you in with the account you use in the Azure portal. If you use a separate admin account, sign in to the portal with that account.

## Disclaimer

> [!WARNING]
> These are community examples, not an official Microsoft solution. They are provided under the [MIT License](../../LICENSE), without warranty or support. Test them outside production first.
