<#
.SYNOPSIS
    Exports Octo Battle as a Release Web build into docs/ for GitHub Pages hosting.
.DESCRIPTION
    Refreshes Godot project imports headlessly, builds the HTML5/WebAssembly release
    bundle into docs/index.html, and ensures .gdignore and .nojekyll marker files remain
    present so Godot ignores docs/ during local scans and GitHub Pages serves .wasm/.pck files.
    Pass -Deploy to publish the exported build as a single-commit gh-pages deployment.
.PARAMETER GodotExe
    Path to the Godot 4.7+ console executable used for headless resource refresh and export.
.PARAMETER Deploy
    When specified, deploys docs/ to the orphan gh-pages branch via tools/deploy_pages.ps1.
#>
param(
    [string]$GodotExe = "C:\Users\Ilann\Downloads\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64_console.exe",
    [switch]$Deploy
)

$ErrorActionPreference = "Stop"
$ProjectDir = Split-Path -Parent $PSScriptRoot
$DocsDir = Join-Path $ProjectDir "docs"

# Pre-create .gdignore before editor refresh so docs/ is never scanned as project assets.
New-Item -ItemType Directory -Force -Path $DocsDir | Out-Null
New-Item -ItemType File -Force -Path (Join-Path $DocsDir ".gdignore") | Out-Null
New-Item -ItemType File -Force -Path (Join-Path $DocsDir ".nojekyll") | Out-Null

Write-Host "Refreshing Godot project resources..."
& $GodotExe --path $ProjectDir --headless --editor --quit
if ($LASTEXITCODE -ne 0) { throw "Godot editor resource refresh failed with exit code $LASTEXITCODE" }

Write-Host "Exporting Web Release to docs/index.html..."
& $GodotExe --path $ProjectDir --headless --export-release "Web" "docs/index.html"
if ($LASTEXITCODE -ne 0) { throw "Godot Web export failed with exit code $LASTEXITCODE" }

# Re-ensure markers survive Web export directory cleanup.
New-Item -ItemType File -Force -Path (Join-Path $DocsDir ".gdignore") | Out-Null
New-Item -ItemType File -Force -Path (Join-Path $DocsDir ".nojekyll") | Out-Null

Write-Host "=== Exported files in docs/ ==="
Get-ChildItem $DocsDir -Force | Select-Object Name, @{N='MB';E={[math]::Round($_.Length/1MB, 2)}} | Format-Table -AutoSize

if ($Deploy) {
    & (Join-Path $PSScriptRoot "deploy_pages.ps1")
}
