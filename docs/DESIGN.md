# Design Notes

## 1. Reference model from the paper

The project reference defines four input parameters and three performance outputs.
The arithmetic relationships shown in the paper are:

```
temp         = (interference_thr * 100) / (power_margin + est_error)
spectral_eff = (pilot_power / 10) - (est_error / 20)
ber          = (est_error / 5) + (interference_thr / 50)
```

The EDA Playground listing embedded in the paper implements the transmit power as
`tx_power = temp[15:0]` using 16-bit ports and 32-bit temporary arithmetic.

## 2. Equation reconciliation

The reference listing and the paper's prose are not fully consistent:

| Statement in the paper | Literal `tx = temp` | Required behaviour (Phase 2) |
|---|---|---|
| "A rise in interference => reduced transmit power" | Transmit power **rises** with `interference_thr` | Must fall |
| "Higher estimation error ... reduce transmit power" | Transmit power falls (denominator rises) | Reliability must fall / BER rise |
| "Inverse relationship between power margin and transmit power" | Transmit power falls as margin rises | Reduced margin must remain safe |

Because `interference_thr` appears in the numerator of `temp` and `est_error` in
the denominator, no monotonic function of `temp` alone can make transmit power
fall when **both** interference and estimation error rise. The design therefore
keeps `temp` as the reference **interference-load metric**, and derives the
allocated power from two explicit limits:

```
headroom = POWER_GAIN * (pilot_power + power_margin - interference_thr - est_error)
load_cap = (pilot_power * CAP_SCALE) / (temp + 1)
tx_power = min(max(headroom, 0), load_cap)
```

with `POWER_GAIN = 10` and `CAP_SCALE = 1000`.

Consequences:

* higher interference reduces both headroom and the load cap;
* higher estimation error reduces headroom;
* lower power margin reduces headroom (safe, conservative allocation);
* higher pilot power raises both the headroom and the load cap, and raises
  spectral efficiency through the reference equation;
* a zero denominator (`power_margin + est_error == 0`) is an invalid
  configuration and forces `tx_power = 0` while raising `div_zero`.

The reference `temp`, `spectral_eff` and `ber` equations remain visible in the
RTL and are reported as `interference_load`, `spectral_eff` and `ber`.

## 3. Numerical corrections

| Issue in the reference | Correction in this design |
|---|---|
| `interference_thr * 100` evaluated in 16 bits (overflows above 655) | Evaluated in 32 bits (`6,553,500` maximum) |
| `temp[15:0]` truncates power above 65,535 | `tx_power` is 32 bits and saturates at `0xFFFF_FFFF` |
| Division by zero when `power_margin + est_error == 0` | Denominator guard + fail-safe `tx_power = 0` + `div_zero` flag |
| `spectral_eff` unsigned underflow (e.g. `10/10 - 1000/20`) | Signed intermediate, clamped to `0 .. 32767` |
| BER sum could silently wrap if the model is widened | 32-bit sum, saturating at `65535` |
| Unregistered combinational output | Two-stage clocked pipeline with `valid_in` / `valid_out` |
| Single monolithic module | Divider, SE, BER, TX law and top-level integration split into modules |

## 4. Module hierarchy

```
mimo_power_control                 (top, clocked, 2-stage pipeline)
├── power_control_core             (combinational datapath)
│   ├── safe_div                   (temp / load metric)
│   ├── tx_power_calc              (dual-limit power law, uses safe_div)
│   ├── spectral_eff_calc          (reference SE equation, clamped)
│   └── ber_calc                   (reference BER equation)
```

## 5. Interface

| Signal | Direction | Width | Description |
|---|---|---|---|
| `clk` | input | 1 | System clock, rising-edge |
| `rst_n` | input | 1 | Asynchronous active-low reset |
| `valid_in` | input | 1 | Input vector valid |
| `pilot_power` | input | 16 | Pilot / training-signal power |
| `interference_thr` | input | 16 | Interference threshold (measured level) |
| `est_error` | input | 16 | Channel estimation error |
| `power_margin` | input | 16 | Safety power margin |
| `tx_power` | output | 32 | Allocated transmit power |
| `spectral_eff` | output | 16 signed | Spectral efficiency, clamped ≥ 0 |
| `ber` | output | 16 | Bit-error-rate metric |
| `interference_load` | output | 32 | Reference `temp` metric |
| `div_zero` | output | 1 | Invalid zero denominator flag |
| `valid_out` | output | 1 | Outputs valid, two cycles after `valid_in` |

## 6. Pipeline timing

```
cycle n     : inputs sampled with valid_in = 1
cycle n + 1 : stage-1 input registers hold the vector
cycle n + 2 : tx_power / spectral_eff / ber / load captured, valid_out = 1
```

The testbench applies a vector on the falling edge, waits for two rising edges,
and checks the outputs one time unit later.
