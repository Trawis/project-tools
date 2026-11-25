# Security

Report suspected vulnerabilities privately to the repository owner. Do not open a public issue for a vulnerability, and do not include secrets, credentials, private application data or production configuration in reports.

The infrastructure tools modify privileged Proxmox and systemd state when installed. Never test installation or live service commands on production infrastructure without explicit approval.

Component-specific guidance:

- [dev/SECURITY.md](dev/SECURITY.md)
- [infra/SECURITY.md](infra/SECURITY.md)
