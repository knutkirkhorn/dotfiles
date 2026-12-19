Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$dotfilesDir = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
$homeDir = $HOME

function Copy-DirectoryContents {
	param(
		[Parameter(Mandatory = $true)]
		[string]$SourceDir,
		[Parameter(Mandatory = $true)]
		[string]$DestinationDir
	)

	if (-not (Test-Path -LiteralPath $SourceDir -PathType Container)) {
		return
	}

	New-Item -ItemType Directory -Path $DestinationDir -Force | Out-Null
	Copy-Item -Path (Join-Path $SourceDir "*") -Destination $DestinationDir -Recurse -Force
}

# Sync repo-managed agent files
Copy-DirectoryContents -SourceDir (Join-Path $dotfilesDir ".agents") -DestinationDir (Join-Path $homeDir ".agents")

# Sync repo-managed Cursor files
Copy-DirectoryContents -SourceDir (Join-Path $dotfilesDir ".cursor\rules") -DestinationDir (Join-Path $homeDir ".cursor\rules")
Copy-DirectoryContents -SourceDir (Join-Path $dotfilesDir ".cursor\skills") -DestinationDir (Join-Path $homeDir ".cursor\skills")

$cursorMcpSource = Join-Path $dotfilesDir ".cursor\mcp.json"
$cursorMcpDestination = Join-Path $homeDir ".cursor\mcp.json"
if (Test-Path -LiteralPath $cursorMcpSource -PathType Leaf) {
	New-Item -ItemType Directory -Path (Join-Path $homeDir ".cursor") -Force | Out-Null
	Copy-Item -Path $cursorMcpSource -Destination $cursorMcpDestination -Force
}

if (Get-Command bun -ErrorAction SilentlyContinue) {
	& bun (Join-Path $dotfilesDir "scripts\generate-agents.ts")
	if ($LASTEXITCODE -ne 0) {
		throw "Failed to generate agent instructions"
	}
} else {
	Write-Warning "Skipping agent instructions: install Bun and run bun run agents:generate"
}

Write-Host "Refreshed Cursor and agent files"
