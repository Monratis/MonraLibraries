<#
.SYNOPSIS
    Checks the addon and copies the latest code into the game. (CurseForge packages come from publish.yml.)
.DESCRIPTION
    Copies the .toc, every file it lists and the icon into <AddOnsDir>\MonraLibraries. The repository's
    Data\AHData.lua is empty (the publishing workflow fills it), so prices already in the game are kept.
    -NoDeploy only runs the checks.
#>
param(
    [switch]$NoDeploy,
    [string]$AddOnsDir = "G:\World of Warcraft\_forever_\Interface\AddOns"
)
$ErrorActionPreference = "Stop"
$root = $PSScriptRoot
$files = @("MonraLibraries.toc", "Bindings.xml", "icon.tga") +
    @(Get-ChildItem (Join-Path $root "Media") -Filter *.tga | ForEach-Object { "Media\" + $_.Name }) +
    @(Get-Content (Join-Path $root "MonraLibraries.toc") | ForEach-Object { $_.Trim() } | Where-Object { $_ -match '\.lua$' })

Push-Location $root
try {
    foreach ($f in $files | Where-Object { $_ -match '\.lua$' }) {
        luac -p $f
        if ($LASTEXITCODE -ne 0) { throw "Syntax error in $f" }
    }
    lua tests/test.lua
    if ($LASTEXITCODE -ne 0) { throw "Tests failed" }
    lua tests/test_scale.lua
    if ($LASTEXITCODE -ne 0) { throw "Scale tests failed" }
    lua tests/test_gamepad.lua
    if ($LASTEXITCODE -ne 0) { throw "Gamepad tests failed" }
    lua tests/test_glow.lua
    if ($LASTEXITCODE -ne 0) { throw "Glow tests failed" }
    lua tests/test_keyboard.lua
    if ($LASTEXITCODE -ne 0) { throw "Keyboard tests failed" }
    lua tests/test_popup.lua
    if ($LASTEXITCODE -ne 0) { throw "Popup tests failed" }
    lua tests/test_perf.lua
    if ($LASTEXITCODE -ne 0) { throw "Perf tests failed" }
    lua tests/test_robust.lua
    if ($LASTEXITCODE -ne 0) { throw "Robust tests failed" }
} finally {
    Pop-Location
}
if ($NoDeploy) { return }

if (-not (Test-Path $AddOnsDir)) { throw "AddOns folder not found: $AddOnsDir" }
$target = Join-Path $AddOnsDir "MonraLibraries"
foreach ($f in $files) {
    $source = Join-Path $root $f
    $dest = Join-Path $target $f
    # an empty data file (under 1 KB) never replaces one with prices
    if ($f -eq "Data\AHData.lua" -and (Get-Item $source).Length -lt 1KB -and (Test-Path $dest) -and
        (Get-Item $dest).Length -ge 1KB) {
        Write-Host "  = $f (kept the prices already in the game)" -ForegroundColor Gray
        continue
    }
    New-Item -ItemType Directory -Force -Path (Split-Path $dest) | Out-Null
    Copy-Item -Path $source -Destination $dest -Force
    Write-Host "  + $f" -ForegroundColor Gray
}
Write-Host "Deployed to $target. In game: /reload (a new file needs a game restart)." -ForegroundColor Green
