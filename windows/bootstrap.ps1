param([switch]$Check)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$scriptPath = Join-Path $PSScriptRoot "..\scripts\sync-agents.ts"
$options = @()
if ($Check) { $options += "--check" }
& bun --no-env-file $scriptPath @options
if ($LASTEXITCODE -ne 0) {
	throw "Cursor and agent configuration needs attention."
}
if (-not $Check) {
	Write-Host "Refreshed Cursor and agent files"
}
