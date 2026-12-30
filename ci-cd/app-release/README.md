# App release

One workflow for apps that are installed from a ZIP on ordinary PHP hosting. It checks a commit, builds the ZIP, installs it, upgrades to it and publishes a new version.

## Use

```yaml
name: CI
on:
  push:
    branches: [main]
    tags: ['v*']
  workflow_dispatch:
    inputs:
      publish:
        description: Publish the version in src/VERSION (main only)
        type: boolean
        default: false
concurrency:
  group: ci-${{ github.ref }}
  cancel-in-progress: false
jobs:
  app:
    permissions:
      contents: write
    uses: Trawis/project-tools/.github/workflows/app-release.yml@<full commit SHA>
    with:
      name: mojdoktor
      title: MojDoktor
      publish: ${{ github.event_name == 'push' || inputs.publish }}
```

Pin the full commit SHA. Dependabot proposes newer ones. Only the job that publishes gets write access.

The app provides:

| File | Contents |
|---|---|
| `src/VERSION` | Version, for example `2.3.0` or `2.3.0-rc.1` |
| `docs/releases/v<version>.md` | Release notes |
| `tools/ci/check.sh` | Checks of the source: code style, static analysis, tests |
| `tools/build-release.sh <directory>` | Builds `<name>-v<version>.zip` and its `.sha256` file |
| `tools/ci/package.sh <zip>` | Checks the ZIP, installs it and upgrades to it |

Both scripts find this repository's tools in `$PROJECT_TOOLS`, for example `$PROJECT_TOOLS/ci-cd/disposable-mariadb.sh`.

## What a run does

| Run | Checks | Publishes |
|---|---|---|
| Push to `main` with a version that has no release | Yes | Yes |
| Push to `main` with a released version | Yes, except when only documents changed | No |
| Version tag | Yes | Yes, when the tag matches `src/VERSION` and has no release yet |
| Started by hand | Yes | Only on `main` and with `publish` selected |

An existing release is never changed. A draft, a failed lookup or a tag on another commit stops the run.

Merge changes with a new version one at a time: a newer push replaces a waiting run, so a version in between would not be published.
