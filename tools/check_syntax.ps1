# Syntax-check every Luau source file with the official Luau compiler.
# Usage: powershell -ExecutionPolicy Bypass -File tools/check_syntax.ps1
$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot
$compiler = Join-Path $env:TEMP "opencode\luau\luau-compile.exe"

if (-not (Test-Path $compiler)) {
    Write-Error "luau-compile.exe not found at $compiler. Download it from https://github.com/luau-lang/luau/releases (luau-windows.zip) into $env:TEMP\opencode\luau."
}

$files = Get-ChildItem -Path $root -Recurse -Filter *.luau | Sort-Object FullName
$failed = 0
foreach ($file in $files) {
    & $compiler --only-parse $file.FullName *> $null
    if ($LASTEXITCODE -eq 0) {
        Write-Host ("OK   " + $file.FullName.Substring($root.Length + 1))
    } else {
        $failed++
        Write-Host ("FAIL " + $file.FullName.Substring($root.Length + 1))
        & $compiler --only-parse $file.FullName
    }
}
Write-Host ""
Write-Host ("{0} file(s) checked, {1} failure(s)" -f $files.Count, $failed)
if ($failed -gt 0) { exit 1 }
