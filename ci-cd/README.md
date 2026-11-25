# CI/CD Tools

Standalone helpers for build, test and release pipelines that several projects run in the same way, for example scripts called from a CI job.

This directory is currently empty. Add a tool here only when an actual, repeated pipeline task needs it.

## Guidelines

- Each tool is independently usable and documents its requirements, inputs, outputs and validation in its own README.
- Prefer plain scripts that any CI system can call. Keep them read-only by default, and make publishing or deployment steps explicit and opt-in.
- Never commit secrets, tokens or environment-specific endpoints. Read them from the caller's environment.
- GitHub Actions only loads reusable workflows from a repository's root `.github/workflows/` directory. Workflow files placed here are reference copies that projects copy into their own repositories; GitHub cannot call them.
- Add tests and a CI job in `.github/workflows/` for each tool, following `dev/` and `infra/`.
