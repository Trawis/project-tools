# Changelog

## Unreleased

- Add PowerShell scripts to update all local Git repositories, clone missing GitHub repositories (or delete local clones of archived ones) and delete .NET `bin`/`obj` folders under given paths.
- Consolidate generic ZIP and SHA-256 validation repeated in existing application release checks into a standalone utility.
- Add focused tests and read-only CI on Linux and Windows.
- Ensure malformed ZIP name fixtures behave identically on Windows and Linux, and run native commands in separate CI steps so test failures cannot be masked by a later successful command.
