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

With -DeleteArchived, local clones of archived repositories are deleted
instead. A clone is kept when it has uncommitted or untracked files, commits
not pushed to any remote, or stashes, when it also belongs to a repository that
is not archived, or when the current location is inside it. Combine it with
-DryRun to list what would be deleted.

Requires git and an authenticated GitHub CLI (gh auth login).

.EXAMPLE
.\Get-MissingGitRepos.ps1 -Root C:\src -DryRun

.EXAMPLE
.\Get-MissingGitRepos.ps1 -Root C:\src -SkipForks -Exclude Repo1,Repo2

.EXAMPLE
.\Get-MissingGitRepos.ps1 -Root C:\src -DeleteArchived -DryRun
#>
param(
    [string]$Root = ".",
    [string]$Owner = "trawis",
    [ValidateSet("all", "public", "private")]
    [string]$Visibility = "all",
    [switch]$SkipForks,
    [switch]$IncludeArchived,
    [switch]$DeleteArchived,
    [string[]]$Exclude = @(),
    [switch]$UseSsh,
    [switch]$DryRun
)

if ($IncludeArchived -and $DeleteArchived) {
    Write-Error "-IncludeArchived and -DeleteArchived cannot be used together."
    exit 1
}

if (-not (Test-Path -LiteralPath $Root -PathType Container)) {
    Write-Error "Folder not found: '$Root'. Nothing was changed."
    exit 1
}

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

# Maps "owner/name" (lowercase) to the local clone folders that have a remote pointing at it.
function Get-LocalRepoIndex {
    param([string]$Path)

    $index = New-Object 'System.Collections.Generic.Dictionary[string,System.Collections.Generic.List[string]]'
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
                        if (-not $index.ContainsKey($key)) {
                            $index[$key] = New-Object 'System.Collections.Generic.List[string]'
                        }

                        if (-not $index[$key].Contains($dir.FullName)) {
                            $index[$key].Add($dir.FullName)
                        }
                    }
                }
            }

            continue
        }

        Get-ChildItem -LiteralPath $dir.FullName -Directory -Force -ErrorAction SilentlyContinue |
            Where-Object { $_.Name -notin @(".git", "node_modules", "bin", "obj") } |
            ForEach-Object { $stack.Push($_) }
    }

    return ,$index
}

function Get-RepoKeys {
    param($Repo)

    $keys = @(("{0}/{1}" -f $Owner, $Repo.name).ToLowerInvariant())

    if ($Repo.isFork -and $Repo.parent) {
        $keys += ("{0}/{1}" -f $Repo.parent.owner.login, $Repo.parent.name).ToLowerInvariant()
    }

    return $keys
}

function Get-LocalClonePaths {
    param($Repo)

    $paths = @()

    foreach ($key in (Get-RepoKeys -Repo $Repo)) {
        if ($localIndex.ContainsKey($key)) {
            $paths += $localIndex[$key]
        }
    }

    return @($paths | Sort-Object -Unique)
}

# Returns why a clone must not be deleted, or $null when it holds nothing that exists only locally.
function Get-UnsavedWorkReason {
    param([string]$Path)

    $status = & git -C $Path status --porcelain 2>$null
    if ($LASTEXITCODE -ne 0) { return "its Git state could not be read" }
    if ($status) { return "it has uncommitted or untracked files" }

    $unpushed = & git -C $Path log --branches --not --remotes --format=%h 2>$null
    if ($LASTEXITCODE -ne 0) { return "its commits could not be compared with the remotes" }
    if ($unpushed) { return "it has commits that are not pushed to any remote" }

    $stashes = & git -C $Path stash list 2>$null
    if ($LASTEXITCODE -ne 0) { return "its stashes could not be read" }
    if ($stashes) { return "it has stashed changes" }

    return $null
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

$localIndex = Get-LocalRepoIndex -Path $rootPath

# Clones that also belong to a repository that is not archived are never deleted.
$activePaths = @(
    $remoteRepos |
        Where-Object { -not $_.isArchived } |
        ForEach-Object { Get-LocalClonePaths -Repo $_ }
)

$currentPath = (Get-Location).Path.TrimEnd("\") + "\"

$cloned = 0
$deleted = 0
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

    if ($repo.isArchived -and $DeleteArchived) {
        $clonePaths = Get-LocalClonePaths -Repo $repo

        if (-not $clonePaths) {
            Write-Host "Archived:      $name (no local clone)"
            $skipped++
            continue
        }

        foreach ($path in $clonePaths) {
            $reason = $null

            if ($activePaths -contains $path) {
                $reason = "it is also a clone of a repository that is not archived"
            } elseif ($currentPath.StartsWith($path.TrimEnd("\") + "\", [System.StringComparison]::OrdinalIgnoreCase)) {
                $reason = "the current location is inside it"
            } else {
                $reason = Get-UnsavedWorkReason -Path $path
            }

            if ($reason) {
                Write-Warning "Keeping '$path' (archived $Owner/$name) because $reason."
                $skipped++
                continue
            }

            if ($DryRun) {
                Write-Host "Would delete:  $name -> $path"
                $deleted++
                continue
            }

            Write-Host "Deleting:      $name -> $path"

            try {
                Remove-Item -LiteralPath $path -Recurse -Force -ErrorAction Stop
                $deleted++
            } catch {
                Write-Warning "Deleting '$path' failed: $($_.Exception.Message)"
                $failed++
            }
        }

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

    if (Get-LocalClonePaths -Repo $repo) {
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

if ($DryRun) {
    $summary = "To clone: $cloned"
    if ($DeleteArchived) { $summary += " | To delete: $deleted" }
} else {
    $summary = "Cloned: $cloned"
    if ($DeleteArchived) { $summary += " | Deleted: $deleted" }
}

Write-Host "$summary | Already present: $present | Skipped: $skipped | Failed: $failed"

if ($failed -gt 0) {
    exit 1
}
