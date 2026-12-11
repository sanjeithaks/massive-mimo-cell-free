#!/usr/bin/env bash
# Run the self-checking simulation with Icarus Verilog (Linux / macOS / WSL).
#
# Usage:
#   bash sim/run_iverilog.sh
#
# Requires iverilog and vvp on PATH.

set -euo pipefail
cd "$(dirname "$0")"

iverilog -g2012 -Wall -s tb_mimo_power_control -o tb_mimo.vvp \
    ../rtl/*.sv ../tb/tb_mimo_power_control.sv 2>&1 | tee compile.log

vvp tb_mimo.vvp 2>&1 | tee simulation.log

test -f waveform.vcd
echo
echo "PASS: simulation completed, see sim/simulation.log and sim/waveform.vcd"
