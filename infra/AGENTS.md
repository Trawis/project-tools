# AGENTS.md

Scoped instructions for `infra/`. They add to the root `AGENTS.md` and `.agents/project.md`.

- These tools modify privileged Proxmox and systemd state when installed or invoked. Never run `install.sh`, `uninstall.sh`, enrollment, the tools themselves or live `systemctl`/`pct` commands outside an approved, isolated test host. CI must not do so either.
- `pve-ip-mount-gate` and `pve-ip-mount-retry` are separate tools. Do not merge them, share code between them or rewrite them as part of unrelated changes. Keep each tool's README, configuration, version, systemd units and tests in its own directory.
- Validate only with the mocked, non-root tests: `bash infra/proxmox/<tool>/tests/smoke.sh`, which runs `bash -n`, `systemd-analyze verify` when available, and `tests/unit.sh`. These do not prove installation or real NAS recovery; report real-host validation as not performed.
- Preserve executable modes (`100755`) on scripts and tests.
- Provenance: imported unchanged from `Trawis/playground@2e50bd535d22336c77fef0227ab363ab4f400659` via infra-tools (see `docs/PROVENANCE.md`). The source has no declared license, and nothing here grants one.
- Keep ProxmoxVED community-script copies out of this repository unless their provenance, license and need are established.
