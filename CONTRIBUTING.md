# Contributing

1. Start from an updated `main` and use a `feature/<short-kebab-description>` branch with a focused pull request back to `main`.
2. Read [.agents/project.md](.agents/project.md) and the scoped `infra/AGENTS.md` when working there, then the affected component's README and `CONTRIBUTING.md`.
3. Keep components independent. Change one component's code, version and changelog together, and do not introduce a repository-wide version.
4. Run that component's validation (listed in `.agents/project.md`) and report anything not run, such as checks that need an SDK, editor or privileged host.
5. Do not add publishing, release or deployment automation without explicit owner approval.

Agent guidance comes from [Repo Seed](https://github.com/Trawis/repo-seed) and is managed by `scripts/sync-docs.py`. Do not hand-edit managed files or `.repo-seed-state.json`; change project facts in `.agents/project.md` or a scoped `AGENTS.md`.
