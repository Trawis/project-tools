# Development Tools

Small standalone utilities for tasks repeated across existing repositories. No application runtime dependency or mandatory development framework.

## Available tools

| Tool | Purpose |
|---|---|
| [verify-zip](tools/verify_zip.py) | Verify a locally built ZIP and its SHA-256 sidecar, detect duplicate/unsafe member names, special file types and corrupt contents. |
| [Update-GitRepos](tools/Update-GitRepos.ps1) | Fetch every Git repository under a folder and fast-forward it to `develop`, `dev`, `main` or `master`; with `-MigrateBranches`, migrate `master`/`dev` to `main`/`develop` on remotes you own (GitFlow only). |
| [Get-MissingGitRepos](tools/Get-MissingGitRepos.ps1) | Clone the GitHub repositories of an owner that are not yet cloned under a folder; optionally delete local clones of archived repositories. |
| [cleanup-objbin](tools/cleanup-objbin.ps1) | Delete every `bin` and `obj` folder under the given folders, or the current folder. |

```sh
python tools/verify_zip.py --help
python tools/verify_zip.py dist/application.zip
python tools/verify_zip.py dist/application.zip --checksum dist/checksum.sha256
python -m unittest discover -s tests -v
```

Requires Python 3.11 or newer; no third-party packages. The default checksum file is the archive path with `.sha256` appended. The sidecar must contain one SHA-256 record naming that archive (GNU sha256sum text or binary format).

It covers the generic integrity and member checks that application release tests tend to repeat. Application-specific checks, such as expected files, private/public boundaries, version, BUILD_ID, dependency locks and committed-source comparisons, stay in each application.

Use this for trusted build artifacts. It does not extract archives, authenticate the publisher, certify application security, detect every platform-specific extraction collision, or impose decompression limits for untrusted ZIPs. Never treat a successful check as permission to extract arbitrary uploads.

## PowerShell tools

```powershell
Get-Help .\tools\Update-GitRepos.ps1 -Detailed
.\tools\Update-GitRepos.ps1 -Root C:\src -WhatIf
.\tools\Get-MissingGitRepos.ps1 -Root C:\src -DryRun
.\tools\Get-MissingGitRepos.ps1 -Root C:\src -DeleteArchived -DryRun
.\tools\Update-GitRepos.ps1 -Root C:\src
.\tools\cleanup-objbin.ps1 -WhatIf
.\tools\cleanup-objbin.ps1 C:\src\RepoA, C:\src\RepoB
Get-ChildItem C:\src -Directory | .\tools\cleanup-objbin.ps1 -WhatIf
```

Windows PowerShell 5.1 or PowerShell 7 and `git` in `PATH`. `Get-MissingGitRepos.ps1` also needs an authenticated GitHub CLI (`gh auth login`). Both Git scripts default `-Owner` to `trawis`; pass your own account or organization.

`Update-GitRepos.ps1` pushes nothing by default. With `-MigrateBranches` it pushes to remotes owned by `-Owner` when it creates missing `main` or `develop` branches; use it only for GitFlow repositories, because GitHub Flow repositories have no `develop`. `-DeleteOldRemoteBranches` requires `-MigrateBranches` and then deletes `master` and `dev` there. Use `-WhatIf` first: it still fetches, but pushes, deletes, checks out and pulls nothing. `-Confirm` asks before each change. `Get-MissingGitRepos.ps1 -DeleteArchived` deletes local clones of archived repositories, but keeps any clone with uncommitted or untracked files, unpushed commits or stashes, any clone that also belongs to a repository that is not archived, and the clone you are inside; run it with `-DryRun` first. `cleanup-objbin.ps1` takes folders as arguments or from the pipeline and defaults to the current folder; if any of them is missing, it deletes nothing. It refuses the root of a drive, deletes without asking and also removes non-.NET folders named `bin`; point it only at .NET code, and use `-WhatIf` first. All three scripts stop without changes when `-Root` or a given folder does not exist.

`powershell -File tests/Test-PowerShellTools.ps1` checks that the preview modes change nothing, that missing or unsafe targets are rejected, and that `Update-GitRepos.ps1` and `cleanup-objbin.ps1` still make their documented changes. It uses temporary local repositories and a fake `gh`, never GitHub. CI runs it on Windows.
