# Changelog

## Unreleased

- Extract the existing pve-ip-mount-gate and pve-ip-mount-retry tools, including their independent documentation, configuration, versions where present, systemd units and tests.
- Add build-only validation for the source tools; do not deploy or activate services.
- Make the gate's mocked cycle tests runnable as a non-root CI user without weakening the production privilege guard; pin CI to Ubuntu 24.04 LTS for systemd verification.
