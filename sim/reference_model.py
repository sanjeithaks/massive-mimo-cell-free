#!/usr/bin/env python3
"""Independent reference model for the Massive MIMO power controller.

This mirrors the documented corrected equations implemented in
rtl/tx_power_calc.sv and is used as a second, language-independent check of the
SystemVerilog testbench vectors. It is not part of the RTL.
"""

from __future__ import annotations

POWER_GAIN = 10
CAP_SCALE = 1000
SE_MAX = 32767
BER_MAX = 65535


def model(pilot: int, interference: int, error: int, margin: int) -> dict:
    """Return the expected output dictionary for one input vector."""
    denom = margin + error
    div_zero = denom == 0
    load = 0 if div_zero else (interference * 100) // denom

    if div_zero:
        tx = 0
    else:
        headroom = max(0, POWER_GAIN * (pilot + margin - interference - error))
        cap = (pilot * CAP_SCALE) // (load + 1)
        tx = min(headroom, cap)

    se = (pilot // 10) - (error // 20)
    se = max(0, min(SE_MAX, se))

    ber = (error // 5) + (interference // 50)
    ber = min(BER_MAX, ber)

    return {
        "tx_power": tx,
        "spectral_eff": se,
        "ber": ber,
        "interference_load": load,
        "div_zero": int(div_zero),
    }


VECTORS = [
    # (name, pilot, interference, error, margin)
    ("normal", 80, 50, 10, 5),
    ("high-est-error", 80, 50, 30, 10),
    ("high-interference", 80, 200, 10, 5),
    ("reduced-margin", 80, 50, 10, 1),
    ("increased-pilot", 100, 50, 10, 5),
    ("all-minimum", 0, 0, 0, 0),
    ("all-maximum", 0xFFFF, 0xFFFF, 0xFFFF, 0xFFFF),
    ("zero-denominator", 10, 0, 0, 0),
    ("zero-pilot", 0, 0, 10, 0),
    ("negative-SE-clamp", 10, 1000, 500, 0),
    ("pre-reset", 80, 50, 10, 5),
    ("post-reset", 60, 40, 5, 8),
    ("seq-1", 80, 50, 10, 5),
    ("seq-2", 60, 70, 20, 7),
    ("seq-3", 40, 30, 15, 4),
    ("seq-4", 120, 10, 5, 12),
    ("seq-5", 20, 25, 40, 3),
    ("seq-6", 90, 90, 10, 10),
    ("extreme-1", 0xFFFF, 0xFFFF, 0xFFFF, 0),
    ("div-zero-max-pilot", 0xFFFF, 0, 0, 0),
    ("extreme-2", 0, 0xFFFF, 0xFFFF, 0),
    ("extreme-3", 5, 0xFFFF, 0, 0xFFFF),
    ("extreme-4", 5, 0, 0xFFFF, 0xFFFF),
]


def main() -> None:
    header = f"{'name':<22}{'pilot':>7}{'interf':>8}{'err':>6}{'margin':>8}" \
             f"{'tx':>8}{'se':>6}{'ber':>6}{'load':>8}{'dz':>4}"
    print(header)
    print("-" * len(header))
    for name, p, i, e, m in VECTORS:
        r = model(p, i, e, m)
        print(f"{name:<22}{p:>7}{i:>8}{e:>6}{m:>8}"
              f"{r['tx_power']:>8}{r['spectral_eff']:>6}{r['ber']:>6}"
              f"{r['interference_load']:>8}{r['div_zero']:>4}")


if __name__ == "__main__":
    main()
