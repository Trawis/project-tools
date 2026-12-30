# CI/CD Tools

Standalone helpers for build, test and release pipelines that several projects run in the same way.

| Tool | Purpose | Requirements |
|---|---|---|
| [app-release](app-release/) | Decides what a run has to do and publishes a checked ZIP as a GitHub Release. Used by the reusable workflow [`app-release.yml`](../.github/workflows/app-release.yml) | Bash, `git`, `gh`, `sha256sum` |
| `disposable-mariadb.sh` | Starts a throwaway MariaDB server for tests, without a service and with a random password | `mariadbd`, `mariadb`, `mariadb-install-db` |

## Guidelines

- Each tool is independently usable and documents its requirements, inputs, outputs and validation.
- Prefer plain scripts that any CI system can call. Keep them read-only by default, and make publishing or deployment steps explicit and opt-in.
- Never commit secrets, tokens or environment-specific endpoints. Read them from the caller's environment.
- GitHub Actions loads reusable workflows only from a repository's root `.github/workflows/` directory. The logic belongs in scripts here, where it can be tested.
- Add tests to `tests/` for each tool.

Run the tests from the repository root:

```sh
python -m unittest discover -s ci-cd/tests -v
```
