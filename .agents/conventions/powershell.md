# PowerShell Conventions

**Document role**: Managed coding-agent reference
**Sync destination**: `.agents/conventions/powershell.md`
**Local editing**: Do not customize this synced copy

Apply repository rules first and use this with
`.agents/conventions/scripts.md`. Configured PSScriptAnalyzer settings and
nearby scripts take precedence.

## Compatibility

- Target the declared editions/versions: Windows PowerShell 5.1, PowerShell 7+,
  or both. Do not use 7+ syntax in code that still supports 5.1.
- For cross-platform scripts, do not assume Windows-only cmdlets, path
  separators, or case-insensitive filesystems.
- Specify file encodings where compatibility matters; Windows PowerShell 5.1
  and PowerShell 7+ have different defaults.

## Command and Pipeline Semantics

- Use approved `Verb-Noun` names for reusable functions and full cmdlet/
  parameter names in scripts rather than aliases.
- Emit objects from reusable functions, not formatted text. Keep diagnostics
  separate from data output.
- Treat non-terminating errors deliberately with `-ErrorAction Stop` or the
  surrounding project's error policy.
- Check `$LASTEXITCODE` after native commands when their failure matters; they
  do not become PowerShell exceptions automatically.

## Paths and Safety

- Use `Join-Path` and `-LiteralPath` where wildcard characters may occur.
- Do not execute constructed strings with `Invoke-Expression`; pass arguments
  directly or use splatting.
- Use `SupportsShouldProcess`/`$PSCmdlet.ShouldProcess` for reusable commands
  whose state changes should support `-WhatIf` or confirmation.
- Accept credentials as `[PSCredential]`; do not take or log plain-text
  passwords.

## Validation

Run PSScriptAnalyzer/Pester when the project configures them and exercise each
supported PowerShell edition when compatibility is part of the change.

## References

- [PSScriptAnalyzer](https://learn.microsoft.com/en-us/powershell/utility-modules/psscriptanalyzer/overview)
- [PowerShell differences](https://learn.microsoft.com/en-us/powershell/scripting/whats-new/differences-from-windows-powershell)
- [ShouldProcess](https://learn.microsoft.com/en-us/powershell/scripting/learn/deep-dives/everything-about-shouldprocess)
