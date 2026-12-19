[CmdletBinding(SupportsShouldProcess)]
param()

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$packages = Import-Csv -LiteralPath (Join-Path $PSScriptRoot "packages.csv")
$noApplicationsFound = 0x8A150014
$installed = @()
$skipped = @()
$failed = @()

foreach ($package in $packages) {
	$id = $package.Id
	$selection = @("--id", $id, "--exact", "--source", $package.Source, "--disable-interactivity")
	if (-not $PSCmdlet.ShouldProcess("$id ($($package.Source))", "Install if missing")) {
		continue
	}

	try {
		# Use the exit code since WinGet translates its output.
		winget list @selection --accept-source-agreements | Out-Null
		if ($LASTEXITCODE -eq 0) {
			$skipped += $id
			continue
		}
		if ($LASTEXITCODE -ne $noApplicationsFound) {
			throw "winget list failed with exit code $LASTEXITCODE"
		}

		winget install @selection --silent --no-upgrade --accept-source-agreements --accept-package-agreements
		if ($LASTEXITCODE -ne 0) {
			throw "winget install failed with exit code $LASTEXITCODE"
		}
		$installed += $id
	} catch {
		Write-Warning "$id - $_"
		$failed += $id
	}
}

if (-not $WhatIfPreference) {
	Write-Output "Installed ($($installed.Count)) $($installed -join ', ')"
	Write-Output "Skipped ($($skipped.Count)) $($skipped -join ', ')"
	Write-Output "Failed ($($failed.Count)) $($failed -join ', ')"
	if ($failed.Count) {
		throw "Some packages could not be installed."
	}
}
