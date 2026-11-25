<#
.SYNOPSIS
Deletes every bin and obj folder under the current folder.

.DESCRIPTION
Recursively removes all folders named bin or obj below the current location,
without asking. Run it from the root of .NET code only: any other folder named
bin is deleted too. Use -WhatIf to list what would be removed.

.EXAMPLE
.\cleanup-objbin.ps1 -WhatIf
#>
[CmdletBinding(SupportsShouldProcess)]
param()

Get-ChildItem .\ -include bin,obj -Recurse | foreach ($_) { remove-item $_.fullname -Force -Recurse }
