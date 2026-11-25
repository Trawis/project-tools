<#
.SYNOPSIS
Clones the GitHub repositories of an owner that are missing under a folder.

.DESCRIPTION
Lists the owner's repositories with the GitHub CLI and scans -Root for local
clones. A repository counts as present when any local remote points at
<owner>/<name>, or, for a fork, at its parent repository. Missing repositories
are cloned into <Root>\<name> with 'gh repo clone', which adds an 'upstream'
remote for forks. Archived repositories are skipped unless -IncludeArchived is
given. Existing folders are never overwritten.

Requires git and an authenticated GitHub CLI (gh auth login).

.EXAMPLE
.\Get-MissingGitRepos.ps1 -Root E:\GitHub -DryRun

.EXAMPLE
.\Get-MissingGitRepos.ps1 -Root E:\GitHub -SkipForks -Exclude Repo1,Repo2
#>
param(
    [string]$Root = ".",
    [string]$Owner = "trawis",
    [ValidateSet("all", "public", "private")]
    [string]$Visibility = "all",
    [switch]$SkipForks,
    [switch]$IncludeArchived,
    [string[]]$Exclude = @(),
    [switch]$UseSsh,
    [switch]$DryRun
)

foreach ($tool in @("git", "gh")) {
    if (-not (Get-Command $tool -ErrorAction SilentlyContinue)) {
        Write-Error "'$tool' is not installed or not available in PATH."
        exit 1
    }
}

function Get-RepoKeyFromUrl {
    param([string]$Url)

    $clean = $Url.Trim().TrimEnd("/") -replace "\.git$", ""

    if ($clean -match "[:/]([^/:]+)/([^/:]+)$") {
        return ("{0}/{1}" -f $Matches[1], $Matches[2]).ToLowerInvariant()
    }

    return $null
}

function Get-LocalRepoIndex {
    param([string]$Path)

    $keys = New-Object 'System.Collections.Generic.HashSet[string]'
    $stack = New-Object System.Collections.Stack
    $stack.Push((Get-Item -LiteralPath (Resolve-Path $Path)))

    while ($stack.Count -gt 0) {
        $dir = $stack.Pop()

        if (Test-Path -LiteralPath (Join-Path $dir.FullName ".git")) {
            $urls = & git -C $dir.FullName remote -v 2>$null

            foreach ($line in $urls) {
                $parts = $line.Trim() -split "\s+"

                if ($parts.Count -ge 2) {
                    $key = Get-RepoKeyFromUrl -Url $parts[1]

                    if ($key) {
                        [void]$keys.Add($key)
                    }
                }
            }

            continue
        }

        Get-ChildItem -LiteralPath $dir.FullName -Directory -Force -ErrorAction SilentlyContinue |
            Where-Object { $_.Name -notin @(".git", "node_modules", "bin", "obj") } |
            ForEach-Object { $stack.Push($_) }
    }

    return ,$keys
}

$rootPath = (Resolve-Path $Root).Path

Write-Host "Listing repositories for '$Owner'..."

$ghArgs = @("repo", "list", $Owner, "--limit", "1000", "--json", "name,isFork,isArchived,parent,url,sshUrl,visibility")

if ($Visibility -ne "all") {
    $ghArgs += @("--visibility", $Visibility)
}

$json = & gh @ghArgs

if ($LASTEXITCODE -ne 0 -or -not $json) {
    Write-Error "Could not list repositories for '$Owner'. Is 'gh auth login' done?"
    exit 1
}

# Windows PowerShell 5.1 returns a JSON array as one object; unroll it into separate items.
$remoteRepos = @(($json -join "`n") | ConvertFrom-Json | ForEach-Object { $_ })

Write-Host "Found $($remoteRepos.Count) repositories on GitHub. Scanning '$rootPath' for local clones..."

$localKeys = Get-LocalRepoIndex -Path $rootPath

$cloned = 0
$skipped = 0
$failed = 0
$present = 0

foreach ($repo in ($remoteRepos | Sort-Object name)) {
    $name = $repo.name

    if ($Exclude -contains $name) {
        Write-Host "Excluded:      $name"
        $skipped++
        continue
    }

    if ($repo.isArchived -and -not $IncludeArchived) {
        Write-Host "Archived:      $name (use -IncludeArchived to clone)"
        $skipped++
        continue
    }

    if ($repo.isFork -and $SkipForks) {
        Write-Host "Fork skipped:  $name"
        $skipped++
        continue
    }

    $ownKey = ("{0}/{1}" -f $Owner, $name).ToLowerInvariant()
    $parentKey = $null

    if ($repo.isFork -and $repo.parent) {
        $parentKey = ("{0}/{1}" -f $repo.parent.owner.login, $repo.parent.name).ToLowerInvariant()
    }

    if ($localKeys.Contains($ownKey) -or ($parentKey -and $localKeys.Contains($parentKey))) {
        $present++
        continue
    }

    $target = Join-Path $rootPath $name

    if (Test-Path -LiteralPath $target) {
        Write-Warning "'$target' already exists but is not a clone of $Owner/$name. Skipping."
        $skipped++
        continue
    }

    $url = if ($UseSsh) { $repo.sshUrl } else { $repo.url }

    if ($DryRun) {
        Write-Host "Would clone:   $name -> $target"
        $cloned++
        continue
    }

    Write-Host "Cloning:       $name -> $target"

    # gh repo clone also adds an 'upstream' remote for forks, which Update-GitRepos.ps1 prefers.
    & gh repo clone $url $target 2>&1 | ForEach-Object { Write-Host "  $_" }

    if ($LASTEXITCODE -eq 0) {
        $cloned++
    } else {
        Write-Warning "Cloning '$name' failed."
        $failed++
    }
}

Write-Host ""
$verb = if ($DryRun) { "To clone" } else { "Cloned" }
Write-Host "$verb`: $cloned | Already present: $present | Skipped: $skipped | Failed: $failed"

if ($failed -gt 0) {
    exit 1
}
