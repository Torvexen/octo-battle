<#
.SYNOPSIS
    Deploys the local docs/ Web export to GitHub Pages as a single-commit orphan gh-pages branch.
.DESCRIPTION
    Creates an isolated temporary git repository, copies all compiled Web artifacts from docs/
    (excluding .gdignore while preserving .nojekyll), commits them as a single snapshot, and
    force-pushes HEAD:gh-pages to origin so the main branch and .git/objects never accumulate
    historical binary builds.
.PARAMETER Export
    If specified, runs tools/export_web.ps1 first to refresh docs/ before deploying.
#>
param(
    [switch]$Export
)

$ErrorActionPreference = "Stop"
$ProjectDir = Split-Path -Parent $PSScriptRoot
$DocsDir = Join-Path $ProjectDir "docs"

if ($Export) {
    & (Join-Path $PSScriptRoot "export_web.ps1")
    if ($LASTEXITCODE -ne 0) { throw "Web export failed with exit code $LASTEXITCODE" }
}

foreach ($req in @("index.html", "index.pck", "index.wasm")) {
    $reqPath = Join-Path $DocsDir $req
    if (-not (Test-Path $reqPath)) {
        throw "Missing required export file: $reqPath. Run tools/export_web.ps1 first."
    }
}

$originUrl = (git -C $ProjectDir remote get-url origin).Trim()
if (-not $originUrl) {
    throw "Could not resolve git remote 'origin' URL."
}

$tmpRepo = Join-Path $env:TEMP ("octo-battle-gh-pages-" + [guid]::NewGuid().ToString("N"))
New-Item -ItemType Directory -Force -Path $tmpRepo | Out-Null
try {
    Get-ChildItem $DocsDir -Force | Where-Object { $_.Name -ne ".gdignore" } | ForEach-Object {
        Copy-Item -Path $_.FullName -Destination (Join-Path $tmpRepo $_.Name) -Recurse -Force
    }
    git -C $tmpRepo init -b gh-pages | Out-Null
    git -C $tmpRepo add -A
    git -C $tmpRepo commit -m "Deploy Octo Battle Web build" | Out-Null
    git -C $tmpRepo push --force $originUrl "HEAD:gh-pages"
    if ($LASTEXITCODE -ne 0) { throw "Failed to push gh-pages with exit code $LASTEXITCODE" }
    Write-Host "Successfully deployed single-commit Web build to gh-pages."
} finally {
    if (Test-Path $tmpRepo) { Remove-Item -Recurse -Force $tmpRepo }
}
