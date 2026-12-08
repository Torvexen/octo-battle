param(
    [string]$GodotExe = "C:\Users\Ilann\Downloads\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64_console.exe"
)

$ErrorActionPreference = "Stop"
$ProjectDir = Split-Path -Parent $PSScriptRoot
$DocsDir = Join-Path $ProjectDir "docs"

New-Item -ItemType Directory -Force -Path $DocsDir | Out-Null
New-Item -ItemType File -Force -Path (Join-Path $DocsDir ".gdignore") | Out-Null
New-Item -ItemType File -Force -Path (Join-Path $DocsDir ".nojekyll") | Out-Null

Write-Host "Refreshing Godot project resources..."
& $GodotExe --path $ProjectDir --headless --editor --quit
if ($LASTEXITCODE -ne 0) { throw "Godot editor resource refresh failed with exit code $LASTEXITCODE" }

Write-Host "Exporting Web Release to docs/index.html..."
& $GodotExe --path $ProjectDir --headless --export-release "Web" "docs/index.html"
if ($LASTEXITCODE -ne 0) { throw "Godot Web export failed with exit code $LASTEXITCODE" }

New-Item -ItemType File -Force -Path (Join-Path $DocsDir ".gdignore") | Out-Null
New-Item -ItemType File -Force -Path (Join-Path $DocsDir ".nojekyll") | Out-Null

Write-Host "=== Exported files in docs/ ==="
Get-ChildItem $DocsDir -Force | Select-Object Name, @{N='MB';E={[math]::Round($_.Length/1MB, 2)}} | Format-Table -AutoSize
