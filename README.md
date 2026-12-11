# Massive MIMO and Cell-Free MIMO for Digital Transmission

**Adaptive Power Control — SystemVerilog RTL, self-checking verification, and waveform analysis**

[![Language](https://img.shields.io/badge/language-SystemVerilog-blue)](https://en.wikipedia.org/wiki/SystemVerilog)
[![Simulator](https://img.shields.io/badge/simulator-Icarus%20Verilog%2012-green)](http://iverilog.icarus.com/)
[![Tests](https://img.shields.io/badge/tests-10%2F10%20PASS-brightgreen)](docs/simulation_output.txt)

This repository contains a complete, verified digital implementation of an
adaptive power controller for Massive MIMO and Cell-Free Massive MIMO access
points. It is based on the project reference *“Massive MIMO and Cell-Free MIMO
for Digital Transmission”* and its three core relationships for transmit power,
spectral efficiency, and bit error rate.

---

## 1. Introduction

Massive MIMO uses a large number of antennas at a base station to serve many
users simultaneously in the same time-frequency resource. Cell-Free Massive
MIMO removes the cell boundary entirely: many distributed access points (APs)
cooperate through a central processing unit and jointly serve every user.

The performance of such a network depends heavily on **power control**. Each AP
must transmit enough power for reliable reception, but not so much that it
creates interference for neighbouring users. The controller must also react to
imperfect channel state information (CSI), pilot-signal strength, and the
available power margin.

This project implements that controller as synthesizable-style SystemVerilog,
then verifies it with a self-checking testbench and a VCD waveform.

---

## 2. Problem statement

Design a digital module that accepts:

* pilot power,
* interference threshold,
* channel estimation error,
* power margin,

and produces:

* transmit power,
* spectral efficiency,
* bit error rate,

while guaranteeing defined behaviour at zero, minimum, maximum, and invalid
input combinations. The module must avoid divide-by-zero, arithmetic overflow,
unsigned underflow, and unknown (`X`/`Z`) outputs.

The reference paper supplies the following equations:

```
temp         = (interference_thr * 100) / (power_margin + est_error)
spectral_eff = (pilot_power / 10) - (est_error / 20)
ber          = (est_error / 5) + (interference_thr / 50)
```

The paper's EDA Playground listing assigns `tx_power = temp`. That literal
assignment makes transmit power **increase** with interference, which conflicts
with the paper's stated requirement that *“a rise in interference ⇒ reduced
transmit power.”* The inconsistency and the implemented correction are
documented in Section 8 and in [`docs/DESIGN.md`](docs/DESIGN.md).

---

## 3. Objectives

1. Implement the reference equations in modular SystemVerilog RTL.
2. Correct overflow, signedness, and divide-by-zero hazards explicitly.
3. Enforce the required physical behaviour:
   * more interference → lower transmit power;
   * more estimation error → higher BER and lower reliability;
   * more pilot power → higher spectral efficiency;
   * reduced power margin → conservative, safe power allocation;
   * all outputs remain within defined hardware limits.
4. Build a self-checking testbench covering ten required scenarios.
5. Run a real simulator, generate a VCD, and verify the waveform numerically.
6. Document the design, verification evidence, and reproduction commands.

---

## 4. Massive MIMO and Cell-Free MIMO concepts

| Aspect | Massive MIMO | Cell-Free Massive MIMO |
|---|---|---|
| Antenna placement | Co-located array at one base station | Many distributed APs |
| Cell boundaries | Present | Removed / softened |
| User experience | Rate drops near cell edge | More uniform coverage |
| Interference | Inter-cell and intra-cell | Managed across distributed APs |
| Backhaul / fronthaul | Centralised at the base station | Requires a cooperation network |
| Power control | Per-cell optimisation | Network-wide, user-centric optimisation |

The controller in this repository models one user's adaptive power decision. In
a full cell-free network, many instances of this controller would cooperate
through a central or distributed power-allocation entity.

---

## 5. Proposed architecture

The design is a two-stage registered pipeline. The combinational datapath is
split into small, independently testable modules.

```mermaid
flowchart LR
    subgraph IN[Inputs]
        P[pilot_power 16]
        I[interference_thr 16]
        E[est_error 16]
        M[power_margin 16]
        V[valid_in]
        CLK[clk / rst_n]
    end

    subgraph S1[Stage 1: input registers]
        R[16-bit input pipeline registers]
    end

    subgraph CORE[Combinational core]
        DIV[safe_div<br/>temp = I*100 / M+E]
        TX[tx_power_calc<br/>dual-limit power law]
        SE[spectral_eff_calc<br/>pilot/10 - error/20]
        BER[ber_calc<br/>error/5 + interf/50]
    end

    subgraph S2[Stage 2: output registers]
        O[tx_power 32, spectral_eff 16, ber 16<br/>interference_load 32, div_zero]
    end

    P --> R
    I --> R
    E --> R
    M --> R
    V --> R
    CLK --> R
    R --> DIV
    R --> SE
    R --> BER
    DIV --> TX
    R --> TX
    TX --> O
    SE --> O
    BER --> O
    DIV --> O
    O --> VOUT[valid_out]
```

**ASCII block diagram**

```
 pilot_power[15:0] ─────┐
 interference_thr[15:0] ┤
 est_error[15:0] ───────┤   ┌───────────────┐   ┌──────────────────┐
 power_margin[15:0] ────┼──▶│ Stage-1 input │──▶│  Arithmetic core │
 valid_in ──────────────┤   │   registers   │   │  div / SE / BER  │
 clk, rst_n ────────────┘   └───────────────┘   │  / power law     │
                                                └────────┬─────────┘
                                                         │
                                              ┌──────────▼─────────┐
                                              │  Stage-2 registers │
                                              └──────────┬─────────┘
                                                         │
              tx_power[31:0] ◀───────────────────────────┤
              spectral_eff[15:0] ◀───────────────────────┤
              ber[15:0] ◀────────────────────────────────┤
              interference_load[31:0] ◀──────────────────┤
              div_zero ◀─────────────────────────────────┤
              valid_out ◀────────────────────────────────┘
```

The complete module hierarchy is:

```
mimo_power_control              top level, clocked, 2-stage pipeline
└── power_control_core          combinational datapath
    ├── safe_div                guarded restoring divider
    ├── tx_power_calc           dual-limit transmit-power law
    │   └── safe_div            load-cap divider
    ├── spectral_eff_calc       reference SE equation, clamped
    └── ber_calc                reference BER equation
```

---

## 6. Inputs and outputs

| Signal | Dir. | Width | Meaning | Valid range |
|---|---|---|---|---|
| `clk` | in | 1 | System clock | rising edge |
| `rst_n` | in | 1 | Asynchronous active-low reset | 0 / 1 |
| `valid_in` | in | 1 | Input vector valid | 0 / 1 |
| `pilot_power` | in | 16 | Uplink pilot / training power | 0 … 65535 |
| `interference_thr` | in | 16 | Measured interference level / threshold | 0 … 65535 |
| `est_error` | in | 16 | Channel estimation error | 0 … 65535 |
| `power_margin` | in | 16 | Safety power margin | 0 … 65535 |
| `tx_power` | out | 32 | Allocated transmit power | 0 … 2³²−1 |
| `spectral_eff` | out | 16 signed | Spectral efficiency, clamped | 0 … 32767 |
| `ber` | out | 16 | BER metric | 0 … 65535 |
| `interference_load` | out | 32 | Reference `temp` metric | 0 … 6 553 500 |
| `div_zero` | out | 1 | `power_margin + est_error == 0` | 0 / 1 |
| `valid_out` | out | 1 | Outputs valid (2-cycle latency) | 0 / 1 |

All inputs are unsigned. Arithmetic is widened internally; only the final
outputs are clipped to their interface ranges.

---

## 7. Mathematical model

### 7.1 Reference equations (implemented as reported)

```
interference_load = (interference_thr * 100) / max(power_margin + est_error, 1)
spectral_eff      = clamp((pilot_power / 10) - (est_error / 20), 0, 32767)
ber               = min((est_error / 5) + (interference_thr / 50), 65535)
```

All divisions are integer divisions, matching the reference. `interference_load`
is the paper's `temp` and is exported for observability.

### 7.2 Corrected transmit-power law

```
headroom = 10 * (pilot_power + power_margin - interference_thr - est_error)
load_cap = (pilot_power * 1000) / (interference_load + 1)
tx_power = min(max(headroom, 0), load_cap)
```

If `power_margin + est_error == 0`, the configuration is invalid and
`tx_power` is forced to `0` (fail-safe), with `div_zero = 1`.

**Why this correction is necessary**

The literal reference `tx_power = temp` increases with interference, contrary to
the required system behaviour. The dual-limit law keeps the reference load
metric but makes the allocated power fall when interference, estimation error,
or both increase. It also reduces power when the safety margin is removed.
Increasing pilot power raises both limits and therefore raises allocated power,
while separately improving spectral efficiency through the reference equation.

### 7.3 Worked normal-condition example

Inputs: `pilot=80`, `interference=50`, `error=10`, `margin=5`.

```
interference_load = (50*100)/15     = 333
spectral_eff      = 80/10 - 10/20   = 8
ber               = 10/5 + 50/50    = 3
headroom          = 10*(80+5-50-10) = 250
load_cap          = (80*1000)/(333+1) = 239
tx_power          = min(250, 239)   = 239
```

The simulation reports exactly these values.

---

## 8. Corrections and assumptions

1. **Interference polarity.** The reference listing increases power with
   interference. The corrected law implements the required inverse relationship.
   See Section 7.2 and [`docs/DESIGN.md`](docs/DESIGN.md).
2. **Divide-by-zero.** `power_margin + est_error == 0` is invalid. The design
   returns zero power and asserts `div_zero`; it never evaluates `x/0`.
3. **Overflow.** `interference_thr * 100` is computed in 32 bits, not 16.
4. **Truncation.** The reference stores `temp[15:0]`; this design keeps a 32-bit
   power result and saturates at the 32-bit interface limit.
5. **Signed spectral efficiency.** A large estimation error can make the
   expression negative. The signed intermediate is clamped to `0`, preventing
   unsigned wrap-around to a huge positive value.
6. **Integer model.** The equations are behavioural abstractions from the
   project reference, not a calibrated RF link-level model. Values are integer
   metrics, not physical dBm or bits/s/Hz measurements.
7. **Pipeline latency.** Outputs are valid two clock cycles after `valid_in`.
   The testbench accounts for this latency.

---

## 9. Module descriptions

| File | Module | Description |
|---|---|---|
| `rtl/mimo_power_control.sv` | `mimo_power_control` | Top level; input/output registers, valid pipeline, async reset |
| `rtl/power_control_core.sv` | `power_control_core` | Combines load metric, power law, SE, and BER |
| `rtl/tx_power_calc.sv` | `tx_power_calc` | Dual-limit corrected transmit-power calculation |
| `rtl/safe_div.sv` | `safe_div` | Parameterised restoring divider with zero guard |
| `rtl/spectral_eff_calc.sv` | `spectral_eff_calc` | Reference spectral-efficiency equation, signed clamp |
| `rtl/ber_calc.sv` | `ber_calc` | Reference BER equation, saturating add |

---

## 10. Simulation methodology

* **Simulator:** Icarus Verilog 12.0 (`iverilog -g2012`), executed on Windows.
* **Testbench:** `tb/tb_mimo_power_control.sv`.
* **Reference model:** an independent behavioural model inside the testbench,
  plus a second Python model in `sim/reference_model.py`.
* **Stimulus:** vectors are applied on the falling clock edge; the testbench
  waits two rising edges for the pipeline and samples one time unit later.
* **Checks:** all six outputs are compared on every vector. A reduction-XOR test
  detects any `X`/`Z` bit. Failed checks print `[FAIL]` and cause a non-zero
  `$fatal` exit.
* **Waveform:** `$dumpfile("waveform.vcd")` / `$dumpvars` produce a VCD in
  `sim/`.

---

## 11. Test scenarios and actual results

All simulations below were executed; the full transcript is in
[`docs/simulation_output.txt`](docs/simulation_output.txt).

| Test | Scenario | Key result | Status |
|---|---|---|---|
| 1 | Normal conditions | tx=239, SE=8, BER=3 | **PASS** |
| 2 | Increased estimation error | tx 239→100, SE 8→7, BER 3→7 | **PASS** |
| 3 | High interference | tx 239→0, BER 3→6 | **PASS** |
| 4 | Reduced power margin | tx 239→175, safe allocation | **PASS** |
| 5 | Increased pilot power | SE 8→10, tx 239→299 | **PASS** |
| 6 | Minimum / maximum inputs | all-zero and all-0xFFFF handled | **PASS** |
| 7 | Zero / boundary conditions | zero denominator, zero pilot, SE clamp | **PASS** |
| 8 | Reset functionality | all outputs cleared while reset low | **PASS** |
| 9 | Multiple changing inputs | six consecutive vectors checked | **PASS** |
| 10 | Invalid / extreme combinations | 0xFFFF combinations, fail-safe power | **PASS** |

**Summary**

```
Tests run     : 10
Tests passed  : 10
Tests failed  : 0
Checks run    : 144
Checks failed : 0
OVERALL RESULT: PASS
```

Representative waveform values (from `sim/waveform.vcd`):

| Input condition | `tx_power` | `spectral_eff` | `ber` | `interference_load` |
|---|---:|---:|---:|---:|
| Normal | 239 | 8 | 3 | 333 |
| High estimation error | 100 | 7 | 7 | 125 |
| High interference | 0 | 8 | 6 | 1333 |
| Reduced margin | 175 | 8 | 3 | 454 |
| Increased pilot | 299 | 10 | 3 | 333 |
| All maximum | 0 | 3277 | 14417 | 50 |
| Divide-by-zero max pilot | 0 | 6553 | 0 | 0 |

---

## 12. Waveform explanation

`sim/waveform.vcd` contains the full testbench hierarchy. The most useful
signals are:

* `valid_in` / `valid_out` — a two-cycle handshake; `valid_out` is high exactly
  when the registered results correspond to the vector applied two cycles ago.
* `tx_power` — steps down to `0` when interference rises to 200, and up to
  `299` when pilot power rises to 100.
* `spectral_eff` — rises from `8` to `10` with increased pilot power and
  saturates at `3277` for the all-`0xFFFF` vector.
* `ber` — rises from `3` to `7` with estimation error, and to `6` with
  interference; it reaches `14417` at the maximum input combination.
* `interference_load` — follows the reference `temp` equation (`333`, `125`,
  `1333`, `454`, …).
* `div_zero` — pulses high for the zero-denominator configurations and forces
  `tx_power = 0`.

A GUI such as GTKWave can display the file directly. A headless, repeatable
check is provided by `sim/check_waveform.py`; its actual output is stored in
[`docs/waveform_check.txt`](docs/waveform_check.txt) and reports
`WAVEFORM CHECK: PASS` with no `X`/`Z` values.

---

## 13. Installing the required tools

### Windows

1. Install **Icarus Verilog** from <https://bleyer.org/icarus/> (the Windows
   installer includes `iverilog` and `vvp`).
2. Add the installation `bin` directory (for example `C:\iverilog\bin`) to
   `PATH`.
3. Optional: install **GTKWave** to inspect `waveform.vcd`.
4. Verify:

```powershell
iverilog -V
vvp -V
```

### Ubuntu / Debian

```bash
sudo apt update
sudo apt install iverilog gtkwave
```

### macOS (Homebrew)

```bash
brew install icarus-verilog gtkwave
```

### Python (optional, for the independent model and VCD check)

```bash
python --version    # Python 3.8+
```

No third-party Python package is required.

---

## 14. How to compile and run

From the repository root:

### Windows PowerShell

```powershell
powershell -ExecutionPolicy Bypass -File sim\run_iverilog.ps1
```

### Linux / macOS / WSL

```bash
bash sim/run_iverilog.sh
```

### Manual commands

```bash
mkdir -p sim
iverilog -g2012 -Wall -s tb_mimo_power_control \
    -o sim/tb_mimo.vvp rtl/*.sv tb/tb_mimo_power_control.sv

cd sim
vvp tb_mimo.vvp
```

The run produces:

* `sim/tb_mimo.vvp` — compiled simulation,
* `sim/waveform.vcd` — waveform,
* `sim/compile.log` — compiler output,
* `sim/simulation.log` — full test transcript.

### Independent checks

```bash
python sim/reference_model.py
python sim/check_waveform.py
```

### Viewing the waveform

```bash
gtkwave sim/waveform.vcd
```

Add `clk`, `valid_in`, `valid_out`, `pilot_power`, `interference_thr`,
`est_error`, `power_margin`, `tx_power`, `spectral_eff`, `ber`,
`interference_load`, and `div_zero`. Use the testbench `$display` transcript to
align each time window with its test vector.

---

## 15. Verified environment

| Item | Value |
|---|---|
| OS | Windows 10/11 (x64) |
| Simulator | Icarus Verilog 12.0 (devel) |
| Compiler flags | `-g2012 -Wall -s tb_mimo_power_control` |
| Compilation warnings | none |
| Tests | 10 / 10 passed |
| Checks | 144 / 144 passed |
| VCD | generated and parsed successfully |
| X/Z outputs | none |

---

## 16. Future scope

* Map the design to a pipelined FPGA implementation and report timing, LUT, and
  DSP utilisation.
* Replace the integer equations with a calibrated link-level model (path loss,
  shadowing, Rician fading, pilot contamination).
* Add multi-user arbitration so several instances share a global interference
  budget.
* Add max–min or weighted max–min power allocation across distributed APs.
* Add runtime-programmable `POWER_GAIN` and `CAP_SCALE` registers.
* Add SVA concurrent assertions and functional coverage for constrained-random
  regression.
* Explore ML-assisted power control using the RTL interface as a hardware
  accelerator.
* Extend to 6G research directions such as RIS-aided cell-free networks and
  terahertz links.

---

## 17. Repository layout

```
.
├── rtl/
│   ├── mimo_power_control.sv
│   ├── power_control_core.sv
│   ├── tx_power_calc.sv
│   ├── safe_div.sv
│   ├── spectral_eff_calc.sv
│   └── ber_calc.sv
├── tb/
│   └── tb_mimo_power_control.sv
├── sim/
│   ├── run_iverilog.ps1
│   ├── run_iverilog.sh
│   ├── reference_model.py
│   └── check_waveform.py
├── docs/
│   ├── DESIGN.md
│   ├── VERIFICATION.md
│   ├── simulation_output.txt
│   ├── waveform_check.txt
│   ├── reference_model_output.txt
│   └── reference/
│       └── MIMO_finalwn_260827_114705.pdf
├── .gitignore
└── README.md
```

---

## 18. Reference

Project reference document:

> Yashaswini S, Sanjeitha K S, Pooja N M, Chaithra S, O L Sireesha,
> *“Massive MIMO and Cell-Free MIMO for Digital Transmission,”* Department of
> ECE, CIT, Bengaluru, India.

The PDF is included in [`docs/reference/`](docs/reference/) for traceability.
The equations are used as the starting reference; the corrections above are
explicitly documented rather than silently changing the model.
