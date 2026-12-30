# Tools

Standalone tools for recurring development, build and infrastructure maintenance tasks. Each tool is independently usable and owns its requirements, configuration, version and validation. There is no shared runtime or installation framework.

See the [ecosystem architecture and compatibility contract](https://github.com/Trawis/repo-seed/blob/main/docs/project/architecture.md)
for the boundaries between Repo Seed, Project Plugins, and Project Tools.

## Tools

| Area | Tool | Purpose | Requirements | Docs |
|---|---|---|---|---|
| [dev](dev/) | `verify_zip.py` | Verify a locally built ZIP and its SHA-256 sidecar: unsafe or duplicate member names, special file types, corrupt contents | Python 3.11+, standard library only | [README](dev/README.md) · [security](dev/SECURITY.md) |
| [dev](dev/) | `Update-GitRepos.ps1` | Fetch every Git repository under a folder and fast-forward it to its default branch | Windows PowerShell 5.1 or PowerShell 7, `git` | [README](dev/README.md#powershell-tools) |
| [dev](dev/) | `Get-MissingGitRepos.ps1` | Clone an owner's GitHub repositories missing under a folder; optionally delete clones of archived ones | Windows PowerShell 5.1 or PowerShell 7, `git`, authenticated `gh` | [README](dev/README.md#powershell-tools) |
| [dev](dev/) | `cleanup-objbin.ps1` | Delete `bin` and `obj` folders under the given folders | Windows PowerShell 5.1 or PowerShell 7 | [README](dev/README.md#powershell-tools) |
| [infra](infra/) | `pve-ip-mount-gate` | Gate Proxmox VE LXC startup on the availability and identity of external IP-backed mounts | Proxmox VE host, root for installation | [README](infra/proxmox/pve-ip-mount-gate/README.md) |
| [infra](infra/) | `pve-ip-mount-retry` | Retry missing IP-backed NFS/CIFS mounts using existing systemd-generated mount units | Proxmox VE host, root for installation | [README](infra/proxmox/pve-ip-mount-retry/README.md) |
| [ci-cd](ci-cd/) | `app-release` | Check, build, test and publish an app that is installed from a ZIP, as a reusable workflow | GitHub Actions | [README](ci-cd/app-release/README.md) |
| [ci-cd](ci-cd/) | `disposable-mariadb.sh` | Start a throwaway MariaDB server for tests | MariaDB programs | [README](ci-cd/README.md) |

## When to use them

- **`verify_zip.py`:** use it in a build or release pipeline to check archives you produced yourself before publishing them. It is not a scanner for untrusted uploads.
- **`app-release`:** use it in an app that is installed from a ZIP on PHP hosting. It publishes only when the app asks for it.
- **PowerShell tools:** use them on a development machine to keep a folder of local clones current or clean .NET build output. Some of them push to remotes or delete local folders; read their notes and use `-DryRun` or `-WhatIf` first.
- **Proxmox tools:** use them on a Proxmox VE host whose containers bind-mount network shares that may not be available at boot.

## State-changing tools

| Tool | Changes | Privileges | Preview | Undo |
|---|---|---|---|---|
| `Update-GitRepos.ps1` | Fetches, checks out and fast-forwards local clones under `-Root`; only with `-MigrateBranches` pushes missing `main`/`develop` to remotes owned by `-Owner` (GitFlow only) and, with `-DeleteOldRemoteBranches` as well, deletes `master`/`dev` there | Push access to your own remotes | `-WhatIf`, `-Confirm` | Delete created branches; push a deleted `master`/`dev` back from any clone that still has it |
| `Get-MissingGitRepos.ps1` | Clones missing repositories into `-Root`; deletes local clones of archived repositories only with `-DeleteArchived`, keeping any with local-only work | Authenticated `gh` | `-DryRun` | Re-clone from GitHub; deleted clones held nothing that was not on a remote |
| `cleanup-objbin.ps1` | Deletes `bin` and `obj` folders under the given folders; refuses drive roots | Write access to those folders | `-WhatIf` | Rebuild the projects |
| `pve-ip-mount-gate` | Installs a systemd service and timer, tags matching CTs and clears their `onboot` | root on a Proxmox VE host | `--status` (changes no CT or mount; only refreshes its own mount list) | `uninstall.sh` (`--restore-onboot` restores autostart), see its [README](infra/proxmox/pve-ip-mount-gate/README.md#uninstall) |
| `pve-ip-mount-retry` | Installs a systemd service and timer that start existing fstab mount units for missing IP-backed mounts | root on a Proxmox VE host | none | Manual steps in its [README](infra/proxmox/pve-ip-mount-retry/README.md#uninstall) |

| `app-release` | Publishes a GitHub Release of the calling app and its version tag; never changes an existing one | `contents: write` in the calling repository | Run it with `publish: false` | Delete the release and the tag |

`verify_zip.py` only reads files. CI never installs, deploys or touches live infrastructure: the Proxmox tools are tested with mocks, and the PowerShell tools against temporary local repositories.

## Usage

Each tool's README documents installation, configuration, commands and uninstallation. For example:

```sh
python dev/tools/verify_zip.py --help
python dev/tools/verify_zip.py dist/application.zip
```

The infrastructure tools change privileged Proxmox and systemd state when installed. Read the tool's README and [infra/SECURITY.md](infra/SECURITY.md) before running anything as root, and try them on a disposable host first. Nothing is installed or deployed by cloning this repository.

## Validation

- `dev/` ([dev.yml](.github/workflows/dev.yml)): CLI help, unit tests and compilation on Python 3.11 and 3.14, Linux and Windows.
- `infra/` ([infra.yml](.github/workflows/infra.yml)): runs as a non-root user on Ubuntu 24.04; checks shell syntax, `systemd-analyze verify` and the mocked unit tests for each tool.

- `ci-cd/` ([ci-cd.yml](.github/workflows/ci-cd.yml)): ShellCheck, unit tests with a stand-in for the GitHub CLI, and a start of the disposable database.

These workflows are read-only and publish nothing. Only [app-release.yml](.github/workflows/app-release.yml) can publish, and only in the repository of the app that calls it. CI never runs installers or live service commands, and the mocked tests do not prove installation or real network-share recovery.

## Security

See [SECURITY.md](SECURITY.md) and each area's `SECURITY.md`. Never include credentials, live mount configuration or private infrastructure details in issues or logs.

## Limitations

See each tool's README. In particular, neither Proxmox tool defines or changes mount configuration. The gate never runs mount operations, and the retry tool only starts the existing systemd-generated mount units for `/etc/fstab` entries. Neither tool unmounts a share or mounts over an occupied mountpoint.

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md). Coding agents start from [AGENTS.md](AGENTS.md) and [.agents/project.md](.agents/project.md); `infra/` has a scoped `AGENTS.md`. Agent guidance is managed by [Repo Seed](https://github.com/Trawis/repo-seed) (minimal profile); update it only through its sync command.

## License

MIT. See [LICENSE](LICENSE), which covers both `dev/` and `infra/`.
