#!/usr/bin/env python3
"""Minimal VCD checker for the generated simulation waveform.

Verifies that the waveform actually contains the values produced by the
self-checking testbench, including the high-interference zero-power case, the
spectral-efficiency maximum, and the BER maximum. This makes waveform
verification reproducible without a GUI.
"""

from __future__ import annotations

import sys
from pathlib import Path

VCD_PATH = Path(__file__).with_name("waveform.vcd")

SIGNALS = ("tx_power", "spectral_eff", "ber", "interference_load", "div_zero", "valid_out")

EXPECTED_PRESENT = {
    "tx_power": {"239", "100", "0", "175", "299", "1170"},
    "spectral_eff": {"8", "7", "10", "3277", "6553"},
    "ber": {"3", "7", "6", "14417", "13107"},
    "div_zero": {"0", "1"},
}


def convert(raw: str, width: int) -> str:
    raw = raw.lower()
    if any(ch in raw for ch in "xz"):
        return raw
    value = int(raw, 2)
    return str(value)


def parse_vcd(path: Path) -> tuple[dict[str, list[tuple[int, str]]], dict[str, int]]:
    ids: dict[str, str] = {}
    widths: dict[str, int] = {}
    changes: dict[str, list[tuple[int, str]]] = {name: [] for name in SIGNALS}
    scope: list[str] = []
    time = 0
    current_ids: dict[str, int] = {}

    def register(identifier: str, width: int, name: str) -> None:
        full = ".".join(scope + [name])
        ids[identifier] = full
        widths[identifier] = width
        for wanted in SIGNALS:
            if name == wanted and wanted not in current_ids:
                current_ids[wanted] = identifier

    with path.open("r", encoding="utf-8", errors="replace") as handle:
        for line in handle:
            line = line.strip()
            if not line:
                continue
            if line.startswith("$scope"):
                parts = line.split()
                scope.append(parts[2])
            elif line.startswith("$upscope"):
                if scope:
                    scope.pop()
            elif line.startswith("$var"):
                parts = line.split()
                # $var wire 32 ! tx_power [31:0] $end
                width = int(parts[2])
                identifier = parts[3]
                name = parts[4]
                register(identifier, width, name)
            elif line.startswith("#"):
                time = int(line[1:])
            elif line[0] in "bB":
                parts = line.split()
                if len(parts) >= 2:
                    identifier = parts[1]
                    if identifier in ids and ids[identifier].split(".")[-1] in changes:
                        name = ids[identifier].split(".")[-1]
                        changes[name].append((time, convert(parts[0][1:], widths[identifier])))
            elif line[0] in "01xXzZ":
                identifier = line[1:]
                if identifier in ids and ids[identifier].split(".")[-1] in changes:
                    name = ids[identifier].split(".")[-1]
                    changes[name].append((time, line[0].lower()))

    return changes, widths


def main() -> int:
    if not VCD_PATH.exists():
        print(f"ERROR: {VCD_PATH} not found; run the simulation first.")
        return 1

    changes, _ = parse_vcd(VCD_PATH)
    failed = False

    print(f"VCD file : {VCD_PATH} ({VCD_PATH.stat().st_size} bytes)")
    print(f"Signals  : {', '.join(SIGNALS)}")
    print()

    for name in SIGNALS:
        values = [value for _, value in changes[name]]
        unique = list(dict.fromkeys(values))
        print(f"{name:<18} transitions={len(values):<5} values={unique[:14]}{'...' if len(unique) > 14 else ''}")

    print()
    for name, expected in EXPECTED_PRESENT.items():
        observed = {value for _, value in changes[name]}
        missing = expected - observed
        if missing:
            print(f"[FAIL] {name}: missing waveform values {sorted(missing)}")
            failed = True
        else:
            print(f"[PASS] {name}: all expected values observed")

    unknown = {name: [v for _, v in changes[name] if "x" in v or "z" in v] for name in SIGNALS}
    if any(unknown.values()):
        print(f"[FAIL] X/Z values found in waveform: {unknown}")
        failed = True
    else:
        print("[PASS] no X/Z values observed in any monitored signal")

    if changes["valid_out"]:
        print(f"[PASS] valid_out toggled {len(changes['valid_out'])} times, confirming pipeline handshake")
    else:
        print("[FAIL] valid_out never changed")
        failed = True

    print()
    if failed:
        print("WAVEFORM CHECK: FAIL")
        return 1
    print("WAVEFORM CHECK: PASS")
    return 0


if __name__ == "__main__":
    sys.exit(main())
