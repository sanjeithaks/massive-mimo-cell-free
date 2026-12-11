# Run the self-checking simulation with Icarus Verilog (Windows PowerShell).
#
# Usage:
#   powershell -ExecutionPolicy Bypass -File sim\run_iverilog.ps1
#
# Requires iverilog and vvp on PATH (e.g. C:\iverilog\bin).

$ErrorActionPreference = 'Stop'

Push-Location $PSScriptRoot
try {
    $iverilog = (Get-Command iverilog -ErrorAction Stop).Source
    $vvp      = (Get-Command vvp      -ErrorAction Stop).Source

    $rtl = Get-ChildItem -Path ..\rtl\*.sv | ForEach-Object { $_.FullName }
    $tb  = (Resolve-Path ..\tb\tb_mimo_power_control.sv).Path

    Write-Host "Compiling with $iverilog"
    $compileArgs = @('-g2012', '-Wall', '-s', 'tb_mimo_power_control', '-o', 'tb_mimo.vvp') + $rtl + @($tb)
    & $iverilog @compileArgs 2>&1 | Tee-Object -FilePath compile.log
    if ($LASTEXITCODE -ne 0) {
        throw "Compilation failed (exit code $LASTEXITCODE). See sim\compile.log."
    }

    Write-Host "Running simulation with $vvp"
    & $vvp tb_mimo.vvp 2>&1 | Tee-Object -FilePath simulation.log
    if ($LASTEXITCODE -ne 0) {
        throw "Simulation failed (exit code $LASTEXITCODE). See sim\simulation.log."
    }

    if (-not (Test-Path waveform.vcd)) {
        throw 'waveform.vcd was not generated.'
    }

    Write-Host ""
    Write-Host "PASS: simulation completed, see sim\simulation.log and sim\waveform.vcd"
}
finally {
    Pop-Location
}
