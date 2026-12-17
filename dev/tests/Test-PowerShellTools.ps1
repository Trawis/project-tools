
$tools = Join-Path (Split-Path -Parent $PSScriptRoot) "tools"
$work = Join-Path ([System.IO.Path]::GetTempPath()) ("pstools-" + [guid]::NewGuid().ToString("N"))
New-Item -ItemType Directory -Path $work | Out-Null
$failures = 0

function Assert-True {
    param([bool]$Condition, [string]$Message)

    if ($Condition) {
        Write-Host "PASS  $Message"
    } else {
        Write-Host "FAIL  $Message"
        $script:failures++
    }
}

function ConvertTo-Literal {
    param([string]$Value)

    return "'" + $Value.Replace("'", "''") + "'"
}

# Runs a tool in a separate process; $Arguments is PowerShell argument text, quote values with ConvertTo-Literal.
function Invoke-Tool {
    param([string]$Name, [string]$Arguments)

    $script = ConvertTo-Literal (Join-Path $tools $Name)
    & powershell.exe -NoProfile -ExecutionPolicy Bypass -Command "& $script $Arguments; exit `$LASTEXITCODE" *> $null
    return $LASTEXITCODE
}

function Invoke-QuietGit {
    $ErrorActionPreference = "Continue"
    & git @args *> $null

    if ($LASTEXITCODE -ne 0) {
        throw "git $($args -join ' ') failed"
    }
}

function Get-GitOutput {
    $ErrorActionPreference = "Continue"
    return (& git @args 2>$null) -join "`n"
}

try {
    # cleanup-objbin.ps1
    $tree = Join-Path $work "dotnet"
    foreach ($dir in @("App\bin\Debug", "App\obj", "Lib\bin")) {
        New-Item -ItemType Directory -Path (Join-Path $tree $dir) -Force | Out-Null
    }
    $kept = @("App\bin", "App\obj", "Lib\bin") | ForEach-Object { Join-Path $tree $_ }

    $code = Invoke-Tool "cleanup-objbin.ps1" "$(ConvertTo-Literal $tree) -WhatIf"
    Assert-True ($code -eq 0 -and -not ($kept | Where-Object { -not (Test-Path $_) })) "cleanup-objbin -WhatIf deletes nothing"

    $code = Invoke-Tool "cleanup-objbin.ps1" "$(ConvertTo-Literal $tree), $(ConvertTo-Literal (Join-Path $work 'missing'))"
    Assert-True ($code -ne 0 -and -not ($kept | Where-Object { -not (Test-Path $_) })) "cleanup-objbin rejects a missing folder and deletes nothing"

    $driveRoot = [System.IO.Path]::GetPathRoot($work)
    $code = Invoke-Tool "cleanup-objbin.ps1" "$(ConvertTo-Literal $driveRoot) -WhatIf"
    Assert-True ($code -ne 0) "cleanup-objbin rejects the root of a drive"

    $code = Invoke-Tool "cleanup-objbin.ps1" (ConvertTo-Literal $tree)
    Assert-True ($code -eq 0 -and -not ($kept | Where-Object { Test-Path $_ }) -and (Test-Path (Join-Path $tree "App"))) "cleanup-objbin removes bin and obj only"

    # Update-GitRepos.ps1
    $remote = (Join-Path $work "remotes\someone\project.git") -replace "\\", "/"
    $seed = Join-Path $work "seed"
    $root = Join-Path $work "clones"
    $clone = Join-Path $root "project"

    Invoke-QuietGit init --bare --initial-branch=master $remote
    Invoke-QuietGit init --initial-branch=master $seed
    Invoke-QuietGit -C $seed -c user.name=Test -c user.email=test@example.invalid commit --allow-empty -m "Initial commit"
    Invoke-QuietGit -C $seed push $remote master
    Invoke-QuietGit clone $remote $clone
    Invoke-QuietGit -C $clone checkout -b feature

    $code = Invoke-Tool "Update-GitRepos.ps1" "-Root $(ConvertTo-Literal $root) -Owner someone -MigrateBranches -DeleteOldRemoteBranches -WhatIf"
    $remoteBranches = Get-GitOutput -C $remote for-each-ref '--format=%(refname:short)' refs/heads
    Assert-True ($code -eq 0 -and $remoteBranches -eq "master") "Update-GitRepos -WhatIf pushes and deletes nothing"
    Assert-True ((Get-GitOutput -C $clone branch --show-current) -eq "feature") "Update-GitRepos -WhatIf leaves the checkout alone"

    $code = Invoke-Tool "Update-GitRepos.ps1" "-Root $(ConvertTo-Literal (Join-Path $work "missing"))"
    Assert-True ($code -ne 0) "Update-GitRepos rejects a missing root"

    $code = Invoke-Tool "Update-GitRepos.ps1" "-Root $(ConvertTo-Literal $root) -Owner someone -DeleteOldRemoteBranches"
    $remoteBranches = Get-GitOutput -C $remote for-each-ref '--format=%(refname:short)' refs/heads
    Assert-True ($code -ne 0 -and $remoteBranches -eq "master" -and (Get-GitOutput -C $clone branch --show-current) -eq "feature") "Update-GitRepos rejects -DeleteOldRemoteBranches without -MigrateBranches and changes nothing"

    $code = Invoke-Tool "Update-GitRepos.ps1" "-Root $(ConvertTo-Literal $root) -Owner someone"
    $remoteBranches = Get-GitOutput -C $remote for-each-ref '--format=%(refname:short)' refs/heads
    Assert-True ($code -eq 0 -and $remoteBranches -eq "master") "Update-GitRepos pushes nothing without -MigrateBranches"
    Assert-True ((Get-GitOutput -C $clone branch --show-current) -eq "master") "Update-GitRepos checks out the existing remote branch"

    $code = Invoke-Tool "Update-GitRepos.ps1" "-Root $(ConvertTo-Literal $root) -Owner someone -MigrateBranches"
    $remoteBranches = @((Get-GitOutput -C $remote for-each-ref '--format=%(refname:short)' refs/heads) -split "`n" | Sort-Object)
    Assert-True ($code -eq 0 -and ($remoteBranches -join ",") -eq "develop,main,master") "Update-GitRepos -MigrateBranches creates main and develop and keeps master without -DeleteOldRemoteBranches"
    Assert-True ((Get-GitOutput -C $clone branch --show-current) -eq "develop") "Update-GitRepos checks out develop after migration"

    # Get-MissingGitRepos.ps1
    $code = Invoke-Tool "Get-MissingGitRepos.ps1" "-Root $(ConvertTo-Literal (Join-Path $work "missing")) -DryRun"
    Assert-True ($code -ne 0) "Get-MissingGitRepos rejects a missing root"

    $fakeBin = Join-Path $work "bin"
    New-Item -ItemType Directory -Path $fakeBin | Out-Null
    Set-Content -LiteralPath (Join-Path $fakeBin "repos.json") -Encoding Ascii -Value '[{"name":"old","isFork":false,"isArchived":true,"parent":null,"url":"https://github.com/someone/old","sshUrl":"git@github.com:someone/old.git","visibility":"PUBLIC"},{"name":"new","isFork":false,"isArchived":false,"parent":null,"url":"https://github.com/someone/new","sshUrl":"git@github.com:someone/new.git","visibility":"PUBLIC"}]'
    Set-Content -LiteralPath (Join-Path $fakeBin "gh.cmd") -Encoding Ascii -Value '@type "%~dp0repos.json"'

    $archivedRoot = Join-Path $work "archived"
    $archived = Join-Path $archivedRoot "old"
    Invoke-QuietGit init $archived
    Invoke-QuietGit -C $archived remote add origin https://github.com/someone/old.git

    $savedPath = $env:PATH
    $env:PATH = "$fakeBin;$savedPath"
    try {
        $code = Invoke-Tool "Get-MissingGitRepos.ps1" "-Root $(ConvertTo-Literal $archivedRoot) -Owner someone -DeleteArchived -DryRun"
    } finally {
        $env:PATH = $savedPath
    }
    Assert-True ($code -eq 0 -and (Test-Path $archived) -and -not (Test-Path (Join-Path $archivedRoot "new"))) "Get-MissingGitRepos -DryRun neither deletes nor clones"
} catch {
    Write-Host "FAIL  unexpected error: $_"
    $failures++
} finally {
    Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue
}

if ($failures -gt 0) {
    Write-Host "$failures check(s) failed."
    exit 1
}

Write-Host "All checks passed."
