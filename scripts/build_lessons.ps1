# ============================================================================
# Run every lesson's simulation and print a summary.
#
# Usage (from repo root, Windows PowerShell 5.1 or PowerShell 7):
#   powershell -ExecutionPolicy Bypass -File scripts\build_lessons.ps1
#   powershell -ExecutionPolicy Bypass -File scripts\build_lessons.ps1 -Only 01,03
#
# Lesson 07 has no run_sim.tcl (real MIG is not simulation friendly) -> skipped.
# This file is ASCII-only on purpose: PS 5.1 reads non-BOM files as ANSI and
# would garble non-ASCII text.
# ============================================================================
param(
    [string[]]$Only = @(),
    [string]$Vivado = "D:\Xilinx\Vivado\2018.3\bin\vivado.bat"
)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot

$all = Get-ChildItem (Join-Path $root 'lessons') -Directory |
       Where-Object { $_.Name -match '^\d\d_' } |
       Sort-Object Name

$targets = @()
foreach ($l in $all) {
    if ($Only.Count -eq 0) { $targets += $l; continue }
    foreach ($o in $Only) {
        if ($l.Name -like "$o*") { $targets += $l; break }
    }
}

$results = @()
$failed  = $false

foreach ($l in $targets) {
    $simTcl = Join-Path $l.FullName 'run_sim.tcl'
    if (-not (Test-Path $simTcl)) {
        $results += [pscustomobject]@{ Lesson = $l.Name; Verdict = 'SKIP (no run_sim.tcl)' }
        continue
    }

    Write-Host ""
    Write-Host "---------- $($l.Name) ----------"
    Push-Location $l.FullName
    try {
        & $Vivado -mode batch -source run_sim.tcl -log sim.log -journal sim.jou 2>&1 | Out-Null
        $ok = ($LASTEXITCODE -eq 0)
    } catch {
        $ok = $false
    } finally {
        Pop-Location
    }

    # the testbench prints a line like: ==== PASS/FAIL ... ====
    $verdict = '(no summary line)'
    $log = Join-Path $l.FullName 'sim.log'
    if (Test-Path $log) {
        $hit = Select-String -Path $log -Pattern '^\s*#?\s*====' | Select-Object -Last 1
        if ($hit) { $verdict = ($hit.Line -replace '^\s*#\s*', '').Trim() }
    }

    $status = if ($ok) { 'PASS' } else { 'FAIL' }
    if (-not $ok) { $failed = $true }
    $results += [pscustomobject]@{ Lesson = $l.Name; Verdict = "$status : $verdict" }
    Write-Host "  -> $status"
}

Write-Host ""
Write-Host "================= summary ================="
$results | Format-Table -AutoSize

if ($failed) {
    Write-Host "some lessons failed"
    exit 1
}
Write-Host "all lessons passed"
