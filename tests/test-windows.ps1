Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"
$installer = Join-Path $PSScriptRoot "..\windows\windows.ps1"
$packages = Import-Csv -LiteralPath (Join-Path $PSScriptRoot "..\windows\packages.csv")
$calls = [System.Collections.Generic.List[string]]::new()

# Exercise the installer without querying or changing the machine.
function winget {
	$calls.Add($args -join " ")
	$LASTEXITCODE = 0
	if ($args[0] -eq "list") {
		switch ($args[2]) {
			"Git.Git" { $LASTEXITCODE = 1 }
			"GitHub.cli" {}
			default { $LASTEXITCODE = 0x8A150014 }
		}
	} elseif ($args[2] -eq "Spotify.Spotify") {
		$LASTEXITCODE = 2
	}
	Set-Variable -Scope 1 -Name LASTEXITCODE -Value $LASTEXITCODE
}

& $installer -WhatIf
if ($calls.Count) { throw "Preview ran winget" }

$report = @()
try {
	& $installer -WarningAction SilentlyContinue | ForEach-Object { $report += $_ }
	throw "Expected a failure"
} catch {
	if ($_.Exception.Message -ne "Some packages could not be installed.") { throw }
}

if ($report -notcontains "Skipped (1) GitHub.cli" -or
	$report -notcontains "Failed (2) Spotify.Spotify, Git.Git" -or
	$report[0] -notlike "Installed ($($packages.Count - 3)) *Rustlang.Rustup*") {
	throw "Incorrect summary $report"
}
foreach ($package in $packages) {
	$selection = "--id $($package.Id) --exact --source $($package.Source) --disable-interactivity"
	if ($calls -notcontains "list $selection --accept-source-agreements") { throw "Missing lookup $selection" }
	$expected = $package.Id -notin @("Git.Git", "GitHub.cli")
	if (($calls -contains "install $selection --silent --no-upgrade --accept-source-agreements --accept-package-agreements") -ne $expected) {
		throw "Unexpected install behavior for $selection"
	}
}
Write-Output "Windows installer tests passed"
