# Development Tools

Small standalone utilities for tasks repeated across existing repositories. No application runtime dependency or mandatory development framework.

## Available tools

| Tool | Purpose |
|---|---|
| [verify-zip](tools/verify_zip.py) | Verify a locally built ZIP and its SHA-256 sidecar, detect duplicate/unsafe member names, special file types and corrupt contents. |

```sh
python tools/verify_zip.py --help
python tools/verify_zip.py dist/application.zip
python tools/verify_zip.py dist/application.zip --checksum dist/checksum.sha256
python -m unittest discover -s tests -v
```

Requires Python 3.11 or newer; no third-party packages. The default checksum file is the archive path with `.sha256` appended. The sidecar must contain one SHA-256 record naming that archive (GNU sha256sum text or binary format).

This tool consolidates the generic integrity and member checks repeated in MojDoktor and RasporedVoznji's release tests. Application-specific expected files, private/public boundaries, version, BUILD_ID, dependency locks and committed-source comparisons remain in each application. No consumer is changed by this extraction. Repo Seed's own pack builder and sync tooling remain in repo-seed.

Use this for trusted build artifacts. It does not extract archives, authenticate the publisher, certify application security, detect every platform-specific extraction collision, or impose decompression limits for untrusted ZIPs. Never treat a successful check as permission to extract arbitrary uploads.
