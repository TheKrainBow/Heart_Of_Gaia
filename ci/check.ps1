# Command-line checks: import, script check, format, lint, tests.
# Usage (from the project root): powershell -ExecutionPolicy Bypass -File ci/check.ps1
# Godot executable: $env:GODOT if set, otherwise godot_console on PATH.

$ErrorActionPreference = 'Continue'
$root = Split-Path -Parent $PSScriptRoot
Set-Location $root

$godot = if ($env:GODOT) { $env:GODOT } else { 'godot_console' }
$script:failed = $false

function Invoke-Step {
    param(
        [string]$Name,
        [string[]]$Command,
        [switch]$GodotLog
    )
    Write-Host ""
    Write-Host "== $Name" -ForegroundColor Cyan
    $exe = $Command[0]
    $rest = $Command[1..($Command.Count - 1)]
    $output = & $exe @rest 2>&1 | ForEach-Object { "$_" }
    $code = $LASTEXITCODE
    $output | Where-Object { $_ -notmatch '\[\s*\d+%|\[ DONE \]|Started' } | ForEach-Object { Write-Host $_ }

    # Godot can exit 0 while logging errors: treat any ERROR or WARNING line as a failure.
    $logProblems = $GodotLog -and ($output | Where-Object { $_ -match '(^|\s)(WARNING|ERROR):' })
    if ($code -ne 0 -or $logProblems) {
        Write-Host "FAILED: $Name (exit $code)" -ForegroundColor Red
        $script:failed = $true
    } else {
        Write-Host "OK: $Name" -ForegroundColor Green
    }
}

Invoke-Step -Name 'Godot import' -GodotLog -Command @($godot, '--headless', '--path', '.', '--import')
Invoke-Step -Name 'Script check (conductor)' -GodotLog -Command @($godot, '--headless', '--path', '.', '--check-only', '--script', 'res://scripts/core/conductor.gd')
Invoke-Step -Name 'gdformat --check' -Command @('gdformat', '--check', 'scripts', 'tests')
Invoke-Step -Name 'gdlint' -Command @('gdlint', 'scripts', 'tests')
Invoke-Step -Name 'Tests (headless)' -GodotLog -Command @($godot, '--headless', '--path', '.', '-s', 'res://tests/run_tests.gd')

Write-Host ""
if ($script:failed) {
    Write-Host "CHECK FAILED" -ForegroundColor Red
    exit 1
}
Write-Host "CHECK PASSED" -ForegroundColor Green
exit 0
