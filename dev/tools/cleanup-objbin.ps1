<#
.SYNOPSIS
Deletes every bin and obj folder under one or more folders.

.DESCRIPTION
Recursively removes all folders named bin or obj below each -Path, without
asking. -Path defaults to the current folder and also accepts folders from the
pipeline. Run it on .NET code only: any other folder named bin is deleted too.
Use -WhatIf to list what would be removed.

If any -Path does not exist, is not a folder, or is the root of a drive,
nothing is deleted.

.EXAMPLE
.\cleanup-objbin.ps1 -WhatIf

.EXAMPLE
.\cleanup-objbin.ps1 C:\src\RepoA, C:\src\RepoB

.EXAMPLE
Get-ChildItem C:\src -Directory | .\cleanup-objbin.ps1 -WhatIf
#>
[CmdletBinding(SupportsShouldProcess)]
param(
    [Parameter(Position = 0, ValueFromPipeline, ValueFromPipelineByPropertyName)]
    [Alias("FullName")]
    [string[]]$Path = @(".")
)

begin {
    $roots = New-Object System.Collections.Generic.List[string]
}

process {
    foreach ($item in $Path) {
        $roots.Add($item)
    }
}

end {
    $resolved = @()

    foreach ($item in $roots) {
        if (-not (Test-Path -LiteralPath $item -PathType Container)) {
            Write-Error "Folder not found: '$item'. Nothing was deleted."
            exit 1
        }

        $full = (Resolve-Path -LiteralPath $item).Path

        if ($full.TrimEnd("\", "/") -eq ([System.IO.Path]::GetPathRoot($full)).TrimEnd("\", "/")) {
            Write-Error "Refusing to clean the root of a drive: '$full'. Nothing was deleted."
            exit 1
        }

        $resolved += $full
    }

    foreach ($root in ($resolved | Sort-Object -Unique)) {
        # Sorted by length so a bin or obj inside another one is reached after its parent is gone.
        Get-ChildItem -LiteralPath $root -Directory -Recurse -ErrorAction SilentlyContinue |
            Where-Object { $_.Name -in @("bin", "obj") } |
            Sort-Object { $_.FullName.Length } |
            ForEach-Object {
                if (Test-Path -LiteralPath $_.FullName) {
                    Remove-Item -LiteralPath $_.FullName -Force -Recurse
                }
            }
    }
}
