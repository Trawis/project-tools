# Tools

Standalone development and infrastructure utilities. Each tool is independently usable, owns its requirements, configuration, version and validation, and is justified by an actual repeated task.

## Repository rules

- No shared runtime, mandatory installation framework or common library between tools.
- Do not add secrets, live host configuration or production-specific settings.
- This repository is public. Files, commits, issues and pull requests never name or describe private repositories that use it. Examples use made-up names.
- No release, tag, deployment or publishing workflow without separate owner approval.
- Documentation is English. GitHub Flow: feature branches from `main`, focused pull requests.

## `dev/`

- `tools/verify_zip.py` checks trusted, locally built ZIP archives and their SHA-256 sidecars without extracting them. It is not an untrusted-upload scanner or a safe extraction mechanism.
- Python 3.11+, standard library only.
- `tools/Update-GitRepos.ps1`, `tools/Get-MissingGitRepos.ps1` and `tools/cleanup-objbin.ps1` are standalone PowerShell scripts for local repository maintenance. They have comment-based help; `tests/Test-PowerShellTools.ps1` tests them on Windows in CI.
- Validate from `dev/`: `python tools/verify_zip.py --help`, `python -m unittest discover -s tests -v`, `python -m py_compile tools/verify_zip.py tests/test_verify_zip.py`. CI covers Python 3.11 and 3.14 on Linux and Windows.
- Application-specific release checks stay in their applications, and Repo Seed tooling stays in repo-seed. Adopting a tool in an application is a separate change to that application.

## `infra/`

See `infra/AGENTS.md` before changing or running anything there.

## `ci-cd/`

- `app-release/` holds the scripts of the reusable workflow `.github/workflows/app-release.yml`, which the apps call at a pinned commit. A change there reaches every app: keep the contract in `ci-cd/app-release/README.md`.
- `disposable-mariadb.sh` starts a throwaway database for tests.
- Validate: `python -m unittest discover -s ci-cd/tests -v` and ShellCheck. Follow `ci-cd/README.md`.

GitHub only loads reusable workflows from the root `.github/workflows/`, never from `ci-cd/`.
