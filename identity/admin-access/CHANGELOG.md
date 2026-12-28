# Changelog

All notable changes to the admin access scripts. Versions follow [semantic versioning](https://semver.org/).

## Unreleased

First version.

### Added

- `local-admin-group/`: Intune Remediation that adds an Entra group to the local Administrators group by SID. Only adds members, never removes them. Stops with a clear message when the SID placeholder is not filled in.
- `device-sync/`: Intune platform script that enables and starts the Device-Sync task after the Entra join, so the Entra device gets its `hostnames` value and Bastion with Entra ID works without a reboot.
