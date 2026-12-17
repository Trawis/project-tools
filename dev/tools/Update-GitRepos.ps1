<#
.SYNOPSIS
Fetches and fast-forwards every Git repository under a folder.

.DESCRIPTION
Finds each repository under -Root, fetches all remotes with --prune, checks out
the first remote branch found from develop, dev, main, master, and pulls it with
--ff-only. Local-only branches are ignored.

By default it never pushes. With -MigrateBranches, for repositories with a push
remote owned by -Owner, it also migrates branches on that remote: it creates main
from master and develop from dev (or from main) when they are missing. This
pushes to the remote and suits GitFlow repositories only; do not use it for
GitHub Flow repositories, which have no develop branch. With
-DeleteOldRemoteBranches it then deletes master and dev on that remote once main
and develop exist.

Use -WhatIf to preview: remotes are still fetched, but nothing is pushed,
deleted, checked out or pulled. -Confirm asks before each of those changes.

.EXAMPLE
.\Update-GitRepos.ps1 -Root C:\src -WhatIf

.EXAMPLE
.\Update-GitRepos.ps1 -Root C:\src

.EXAMPLE
.\Update-GitRepos.ps1 -Root C:\src -Owner someone -MigrateBranches -WhatIf

.EXAMPLE
.\Update-GitRepos.ps1 -Root C:\src -Owner someone -MigrateBranches -DeleteOldRemoteBranches
#>
[CmdletBinding(SupportsShouldProcess)]
param(
    [string]$Root = ".",
    [string]$Owner = "trawis",
    [switch]$MigrateBranches,
    [switch]$DeleteOldRemoteBranches
)

if ($DeleteOldRemoteBranches -and -not $MigrateBranches) {
    Write-Error "-DeleteOldRemoteBranches requires -MigrateBranches. Nothing was changed."
    exit 1
}

if (-not (Get-Command git -ErrorAction SilentlyContinue)) {
    Write-Error "Git is not installed or not available in PATH."
    exit 1
}

if (-not (Test-Path -LiteralPath $Root -PathType Container)) {
    Write-Error "Folder not found: '$Root'. Nothing was changed."
    exit 1
}

$script:Caller = $PSCmdlet

function Invoke-Git {
    param(
        [string]$Repo,
        [string[]]$GitArgs
    )

    $outputLines = & git -C $Repo @GitArgs 2>&1 | ForEach-Object { $_.ToString() }
    $exitCode = $LASTEXITCODE

    return [PSCustomObject]@{
        Success  = ($exitCode -eq 0)
        ExitCode = $exitCode
        Output   = ($outputLines -join "`n")
        Command  = "git -C `"$Repo`" " + ($GitArgs -join " ")
    }
}

function Warn-GitFailure {
    param(
        [string]$Step,
        [string]$Repo,
        $Result
    )

    Write-Warning "$Step failed in '$Repo'"
    Write-Warning "Command: $($Result.Command)"

    if ($Result.Output) {
        Write-Warning "Reason: $($Result.Output)"
    } else {
        Write-Warning "Reason: Git exited with code $($Result.ExitCode), but produced no output."
    }
}

function Get-GitRepos {
    param([string]$Path)

    $repos = New-Object System.Collections.Generic.List[string]
    $stack = New-Object System.Collections.Stack

    $rootItem = Get-Item -LiteralPath (Resolve-Path $Path)
    $stack.Push($rootItem)

    while ($stack.Count -gt 0) {
        $dir = $stack.Pop()
        $gitPath = Join-Path $dir.FullName ".git"

        if (Test-Path -LiteralPath $gitPath) {
            $result = Invoke-Git -Repo $dir.FullName -GitArgs @("rev-parse", "--show-toplevel")

            if ($result.Success -and $result.Output) {
                $repos.Add(($result.Output -split "`n" | Select-Object -First 1))
            } else {
                Warn-GitFailure -Step "Detecting repo root" -Repo $dir.FullName -Result $result
            }

            continue
        }

        Get-ChildItem -LiteralPath $dir.FullName -Directory -Force -ErrorAction SilentlyContinue |
            Where-Object { $_.Name -ne ".git" } |
            ForEach-Object { $stack.Push($_) }
    }

    $repos | Sort-Object -Unique
}

function Get-OwnerFromRemoteUrl {
    param([string]$Url)

    $clean = $Url.Trim().TrimEnd("/")
    $clean = $clean -replace "\.git$", ""

    if ($clean -match "github\.com[:/]([^/]+)/[^/]+$") {
        return $Matches[1]
    }

    if ($clean -match "bitbucket\.org[:/]([^/]+)/[^/]+$") {
        return $Matches[1]
    }

    if ($clean -match "gitlab\.com[:/]([^/]+)/[^/]+$") {
        return $Matches[1]
    }

    if ($clean -match "[:/]([^/:]+)/[^/]+$") {
        return $Matches[1]
    }

    return $null
}

function Get-OwnedPushRemote {
    param(
        [string]$Repo,
        [string]$Owner
    )

    $result = Invoke-Git -Repo $Repo -GitArgs @("remote", "-v")

    if (-not $result.Success) {
        Warn-GitFailure -Step "Reading remotes" -Repo $Repo -Result $result
        return $null
    }

    $remotes = @()

    foreach ($line in ($result.Output -split "`n")) {
        if ($line -notmatch "\s+\(push\)$") {
            continue
        }

        $parts = $line.Trim() -split "\s+"

        if ($parts.Count -lt 2) {
            continue
        }

        $name = $parts[0]
        $url = $parts[1]
        $remoteOwner = Get-OwnerFromRemoteUrl -Url $url

        if ($remoteOwner -and [string]::Equals($remoteOwner, $Owner, [System.StringComparison]::OrdinalIgnoreCase)) {
            $remotes += [PSCustomObject]@{
                Name = $name
                Url  = $url
            }
        }
    }

    if (-not $remotes) {
        return $null
    }

    $preferred = $remotes | Where-Object { $_.Name -eq "origin" } | Select-Object -First 1

    if (-not $preferred) {
        $preferred = $remotes | Where-Object { $_.Name -eq "upstream" } | Select-Object -First 1
    }

    if (-not $preferred) {
        $preferred = $remotes | Select-Object -First 1
    }

    return $preferred
}

function Get-RemoteNames {
    param([string]$Repo)

    $result = Invoke-Git -Repo $Repo -GitArgs @("remote")

    if (-not $result.Success) {
        Warn-GitFailure -Step "Listing remotes" -Repo $Repo -Result $result
        return @()
    }

    return @(
        $result.Output -split "`n" |
            ForEach-Object { $_.Trim() } |
            Where-Object { $_ }
    )
}

function Fetch-RemotesBestEffort {
    param([string]$Repo)

    $remotes = Get-RemoteNames -Repo $Repo

    if (-not $remotes) {
        Write-Warning "No remotes found in '$Repo'."
        return $false
    }

    $successCount = 0

    foreach ($remote in $remotes) {
        $fetch = Invoke-Git -Repo $Repo -GitArgs @("fetch", $remote, "--prune")

        if ($fetch.Success) {
            $successCount++
        } else {
            Warn-GitFailure -Step "Fetch remote '$remote'" -Repo $Repo -Result $fetch
        }
    }

    if ($successCount -eq 0) {
        Write-Warning "All remotes failed in '$Repo'. Skipping this repository."
        return $false
    }

    return $true
}

function Test-LocalBranch {
    param(
        [string]$Repo,
        [string]$Branch
    )

    $result = Invoke-Git -Repo $Repo -GitArgs @("show-ref", "--verify", "--quiet", "refs/heads/$Branch")
    return $result.Success
}

function Test-RemoteBranch {
    param(
        [string]$Repo,
        [string]$Remote,
        [string]$Branch
    )

    $result = Invoke-Git -Repo $Repo -GitArgs @("show-ref", "--verify", "--quiet", "refs/remotes/$Remote/$Branch")
    return $result.Success
}

function Get-PreferredRemoteBranch {
    param(
        [string]$Repo,
        [string]$Branch
    )

    $result = Invoke-Git -Repo $Repo -GitArgs @("branch", "-r", "--list", "*/$Branch")

    if (-not $result.Success) {
        Warn-GitFailure -Step "Listing remote branch '$Branch'" -Repo $Repo -Result $result
        return $null
    }

    $remoteBranches = @(
        $result.Output -split "`n" |
            ForEach-Object { $_.Trim() } |
            Where-Object { $_ -and $_ -notmatch "->" }
    )

    if (-not $remoteBranches) {
        return $null
    }

    if ($remoteBranches -contains "upstream/$Branch") {
        return "upstream/$Branch"
    }

    if ($remoteBranches -contains "origin/$Branch") {
        return "origin/$Branch"
    }

    return $remoteBranches | Select-Object -First 1
}

function Get-RemoteBranchSourceRef {
    param(
        [string]$Repo,
        [string]$PreferredRemote,
        [string]$Branch
    )

    if ($PreferredRemote -and (Test-RemoteBranch -Repo $Repo -Remote $PreferredRemote -Branch $Branch)) {
        return "refs/remotes/$PreferredRemote/$Branch"
    }

    $remoteBranch = Get-PreferredRemoteBranch -Repo $Repo -Branch $Branch

    if ($remoteBranch) {
        return "refs/remotes/$remoteBranch"
    }

    return $null
}

function Push-SourceRefAsRemoteBranch {
    param(
        [string]$Repo,
        [string]$Remote,
        [string]$SourceRef,
        [string]$TargetBranch
    )

    $refSpec = "${SourceRef}:refs/heads/$TargetBranch"

    if (-not $script:Caller.ShouldProcess("$Remote in '$Repo'", "Push '$SourceRef' as '$TargetBranch'")) {
        return $false
    }

    $push = Invoke-Git -Repo $Repo -GitArgs @("push", $Remote, $refSpec)

    if (-not $push.Success) {
        Warn-GitFailure -Step "Pushing '$TargetBranch' to '$Remote' from '$SourceRef'" -Repo $Repo -Result $push
        return $false
    }

    $fetch = Invoke-Git -Repo $Repo -GitArgs @("fetch", $Remote, "--prune")

    if (-not $fetch.Success) {
        Warn-GitFailure -Step "Refreshing '$Remote' after push" -Repo $Repo -Result $fetch
    }

    return $true
}

function Remove-RemoteBranch {
    param(
        [string]$Repo,
        [string]$Remote,
        [string]$Branch
    )

    if (-not $script:Caller.ShouldProcess("$Remote in '$Repo'", "Delete remote branch '$Branch'")) {
        return $false
    }

    $result = Invoke-Git -Repo $Repo -GitArgs @("push", $Remote, "--delete", $Branch)

    if (-not $result.Success) {
        Warn-GitFailure -Step "Deleting remote branch '$Remote/$Branch'" -Repo $Repo -Result $result
        return $false
    }

    return $true
}

function Migrate-OwnedBranchesRemoteFirst {
    param(
        [string]$Repo,
        [string]$Owner
    )

    $ownedRemote = Get-OwnedPushRemote -Repo $Repo -Owner $Owner

    if (-not $ownedRemote) {
        Write-Warning "No push remote owned by '$Owner' found. Branch migration skipped."
        return
    }

    $remote = $ownedRemote.Name

    Write-Host "Owned push remote detected: $remote -> $($ownedRemote.Url)"

    # master -> main, remote-first
    if (Test-RemoteBranch -Repo $Repo -Remote $remote -Branch "main") {
        Write-Host "$remote/main already exists. master -> main migration skipped."
    } else {
        $masterSource = Get-RemoteBranchSourceRef -Repo $Repo -PreferredRemote $remote -Branch "master"

        if ($masterSource) {
            Write-Host "Migrating master -> main using remote source '$masterSource'..."
            Push-SourceRefAsRemoteBranch -Repo $Repo -Remote $remote -SourceRef $masterSource -TargetBranch "main" | Out-Null
        } else {
            Write-Host "No remote master branch found. master -> main migration skipped."
        }
    }

    if ($DeleteOldRemoteBranches -and
        (Test-RemoteBranch -Repo $Repo -Remote $remote -Branch "main") -and
        (Test-RemoteBranch -Repo $Repo -Remote $remote -Branch "master")) {
        Remove-RemoteBranch -Repo $Repo -Remote $remote -Branch "master" | Out-Null
    }

    # develop handling, remote-first
    if (Test-RemoteBranch -Repo $Repo -Remote $remote -Branch "develop") {
        Write-Host "$remote/develop already exists. develop migration skipped."
    } else {
        $source = Get-RemoteBranchSourceRef -Repo $Repo -PreferredRemote $remote -Branch "develop"

        if ($source) {
            Write-Host "Copying existing remote develop to $remote/develop using '$source'..."
            Push-SourceRefAsRemoteBranch -Repo $Repo -Remote $remote -SourceRef $source -TargetBranch "develop" | Out-Null
        } else {
            $source = Get-RemoteBranchSourceRef -Repo $Repo -PreferredRemote $remote -Branch "dev"

            if ($source) {
                Write-Host "Migrating dev -> develop using remote source '$source'..."
                Push-SourceRefAsRemoteBranch -Repo $Repo -Remote $remote -SourceRef $source -TargetBranch "develop" | Out-Null
            } else {
                $source = Get-RemoteBranchSourceRef -Repo $Repo -PreferredRemote $remote -Branch "main"

                if ($source) {
                    Write-Host "No remote dev/develop found. Creating develop from remote main '$source'..."
                    Push-SourceRefAsRemoteBranch -Repo $Repo -Remote $remote -SourceRef $source -TargetBranch "develop" | Out-Null
                } else {
                    Write-Warning "Could not create develop because no remote main branch exists."
                }
            }
        }
    }

    if ($DeleteOldRemoteBranches -and
        (Test-RemoteBranch -Repo $Repo -Remote $remote -Branch "develop") -and
        (Test-RemoteBranch -Repo $Repo -Remote $remote -Branch "dev")) {
        Remove-RemoteBranch -Repo $Repo -Remote $remote -Branch "dev" | Out-Null
    }
}

function Find-CheckoutTarget {
    param(
        [string]$Repo,
        [string[]]$BranchNames
    )

    foreach ($branch in $BranchNames) {
        $remoteBranch = Get-PreferredRemoteBranch -Repo $Repo -Branch $branch

        if ($remoteBranch) {
            return [PSCustomObject]@{
                LocalBranch  = $branch
                RemoteBranch = $remoteBranch
            }
        }

        if (Test-LocalBranch -Repo $Repo -Branch $branch) {
            Write-Warning "Ignoring local-only branch '$branch' in '$Repo' because no matching remote branch exists."
        }
    }

    return $null
}

function CheckoutAndPull {
    param(
        [string]$Repo,
        [string]$LocalBranch,
        [string]$RemoteBranch
    )

    $parts = $RemoteBranch -split "/", 2

    if ($parts.Count -ne 2) {
        Write-Warning "Could not parse remote branch '$RemoteBranch'. Skipping '$Repo'."
        return $false
    }

    $remoteName = $parts[0]
    $remoteBranchName = $parts[1]

    if (-not $script:Caller.ShouldProcess($Repo, "Check out '$LocalBranch' and fast-forward it to '$RemoteBranch'")) {
        return $false
    }

    if (Test-LocalBranch -Repo $Repo -Branch $LocalBranch) {
        $checkout = Invoke-Git -Repo $Repo -GitArgs @("checkout", $LocalBranch)

        if (-not $checkout.Success) {
            Warn-GitFailure -Step "Checking out local branch '$LocalBranch'" -Repo $Repo -Result $checkout
            return $false
        }

        $setUpstream = Invoke-Git -Repo $Repo -GitArgs @("branch", "--set-upstream-to=$RemoteBranch", $LocalBranch)

        if (-not $setUpstream.Success) {
            Warn-GitFailure -Step "Setting upstream for '$LocalBranch' to '$RemoteBranch'" -Repo $Repo -Result $setUpstream
            Write-Warning "Will still try explicit pull from '$remoteName $remoteBranchName'."
        }
    } else {
        $checkout = Invoke-Git -Repo $Repo -GitArgs @("checkout", "-b", $LocalBranch, "--track", $RemoteBranch)

        if (-not $checkout.Success) {
            Warn-GitFailure -Step "Creating local branch '$LocalBranch' tracking '$RemoteBranch'" -Repo $Repo -Result $checkout
            return $false
        }
    }

    $pull = Invoke-Git -Repo $Repo -GitArgs @("pull", "--ff-only", $remoteName, $remoteBranchName)

    if (-not $pull.Success) {
        Warn-GitFailure -Step "Pulling '$RemoteBranch'" -Repo $Repo -Result $pull
        return $false
    }

    return $true
}

$targetBranches = @("develop", "dev", "main", "master")
$repos = Get-GitRepos -Path $Root

foreach ($repo in $repos) {
    Write-Host ""
    Write-Host "=================================================="
    Write-Host "Repository: $repo"
    Write-Host "=================================================="

    $fetched = Fetch-RemotesBestEffort -Repo $repo

    if (-not $fetched) {
        continue
    }

    if ($MigrateBranches) {
        Migrate-OwnedBranchesRemoteFirst -Repo $repo -Owner $Owner
    }

    $branchInfo = Find-CheckoutTarget -Repo $repo -BranchNames $targetBranches

    if (-not $branchInfo) {
        Write-Warning "No usable remote branch found. Tried: develop, dev, main, master."
        continue
    }

    Write-Host "Selected remote branch: $($branchInfo.RemoteBranch)"

    $ok = CheckoutAndPull `
        -Repo $repo `
        -LocalBranch $branchInfo.LocalBranch `
        -RemoteBranch $branchInfo.RemoteBranch

    if ($ok) {
        Write-Host "Done: $repo"
    } elseif ($WhatIfPreference) {
        continue
    } else {
        Write-Warning "Repository skipped after checkout/pull failure."
    }
}