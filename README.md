# Tools

Standalone tools for recurring development, build and infrastructure maintenance tasks. Each tool is independently usable and owns its requirements, configuration, version and validation. There is no shared runtime or installation framework.

| Area | Tool | Purpose | Docs |
|---|---|---|---|
| [dev](dev/) | `verify_zip.py` | Verify a locally built ZIP and its SHA-256 sidecar: unsafe or duplicate member names, special file types, corrupt contents | [README](dev/README.md) · [security](dev/SECURITY.md) |
| [infra](infra/) | `pve-ip-mount-gate` | Gate Proxmox LXC startup on the availability and identity of external IP-backed mounts | [README](infra/proxmox/pve-ip-mount-gate/README.md) |
| [infra](infra/) | `pve-ip-mount-retry` | Retry missing IP-backed NFS/CIFS mounts using existing systemd-generated mount units | [README](infra/proxmox/pve-ip-mount-retry/README.md) |

The infrastructure tools change privileged Proxmox and systemd state when installed. Read the tool's README and [infra/SECURITY.md](infra/SECURITY.md) before running anything as root. Nothing is installed or deployed by cloning this repository, and CI never runs installers or live service commands.

## Validation

- `dev/` ([dev.yml](.github/workflows/dev.yml)): CLI help, unit tests and compilation on Python 3.11 and 3.14, Linux and Windows.
- `infra/` ([infra.yml](.github/workflows/infra.yml)): runs as a non-root user on Ubuntu 24.04 and checks shell syntax, `systemd-analyze verify` and the mocked unit tests for each tool.

Both workflows are read-only (`contents: read`) and publish nothing.

## Contributing and security

See [CONTRIBUTING.md](CONTRIBUTING.md) and [SECURITY.md](SECURITY.md). Coding agents start from [AGENTS.md](AGENTS.md) and [.agents/project.md](.agents/project.md); `infra/` has a scoped `AGENTS.md`.

Repository guidance is managed by [Repo Seed](https://github.com/Trawis/repo-seed) 6.17.0 (minimal profile). Update it only through its sync command; never hand-edit `.repo-seed-state.json` or managed files.

## Provenance

Each directory was imported unchanged from the source below (Git blobs and file modes verified, including nine executable files in `infra/`). Changes after import: CI paths adapted to this layout. The source repositories and pull requests are unchanged.

| Directory | Source |
|---|---|
| `dev/` | [dev-tools#1](https://github.com/Trawis/dev-tools/pull/1) at `16d56292db66d99b904f12cce4a8bf778508134b` |
| `infra/` | [infra-tools#1](https://github.com/Trawis/infra-tools/pull/1) at `23eaa9bfbb1b75b010ad33828febfd880776bbf9`, which imported the tools unchanged from `Trawis/playground@2e50bd535d22336c77fef0227ab363ab4f400659` (see [infra/docs/PROVENANCE.md](infra/docs/PROVENANCE.md)) |

## License

Neither source repository declares a license, and `playground`, where the infrastructure tools originate, has none either. No license is granted here. Licensing requires a separate decision by the owner.
