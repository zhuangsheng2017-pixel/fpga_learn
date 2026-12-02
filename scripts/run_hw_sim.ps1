# ============================================================================
# 跑主工程 hw/sim 下自包含的 testbench（DVP_Capture_tb）
# 用法（仓库根目录）：powershell -ExecutionPolicy Bypass -File scripts\run_hw_sim.ps1
# ============================================================================
param([string]$Vivado = "D:\Xilinx\Vivado\2018.3\bin\vivado.bat")

$root = Split-Path -Parent $PSScriptRoot
Push-Location $root
try {
    & $Vivado -mode batch -source scripts/run_hw_sim.tcl -log hw_sim.log -journal hw_sim.jou 2>&1 | Out-Null
    $ok = ($LASTEXITCODE -eq 0)
} finally { Pop-Location }

if (Test-Path (Join-Path $root 'hw_sim.log')) {
    Write-Host "--- hw_sim.log tail ---"
    Get-Content (Join-Path $root 'hw_sim.log') -Tail 8
}
if ($ok) { Write-Host "PASS" } else { Write-Host "FAIL"; exit 1 }