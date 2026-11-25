# Infrastructure Tools

Standalone infrastructure maintenance utilities. No shared runtime service or mandatory installation framework.

## Proxmox VE

| Tool | Purpose |
|---|---|
| [pve-ip-mount-gate](proxmox/pve-ip-mount-gate/README.md) | Gate LXC startup on the availability and identity of external IP-backed mounts. |
| [pve-ip-mount-retry](proxmox/pve-ip-mount-retry/README.md) | Retry missing IP-backed NFS/CIFS mounts using existing systemd-generated mount units. |

Each tool is independently installable from its own directory. Consult its requirements, limitations and installation/uninstallation documentation before running anything as root. Neither tool is deployed merely by cloning this repository.

These implementations originate in [playground](https://github.com/Trawis/playground/tree/2e50bd535d22336c77fef0227ab363ab4f400659/proxmox). The original repository is unchanged; ownership transfer is staged until approved. Upstream ProxmoxVED script copies are outside this extraction.

## Validation

On a disposable Linux checkout, not a production Proxmox host:

```sh
bash proxmox/pve-ip-mount-gate/tests/smoke.sh
bash proxmox/pve-ip-mount-retry/tests/smoke.sh
```

Tests use simulated system commands and temporary state. They do not prove installation or real NAS recovery. CI never runs the installers, uninstaller or live service commands. Test on an isolated Proxmox host before production adoption.
