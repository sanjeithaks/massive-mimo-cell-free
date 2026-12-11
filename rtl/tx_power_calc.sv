// =============================================================================
// File        : tx_power_calc.sv
// Project     : Massive MIMO and Cell-Free MIMO Adaptive Power Control
// Description : Corrected adaptive transmit-power law.
//
// Reference relation (kept as the interference-load metric):
//     temp = (interference_thr * 100) / (power_margin + est_error)
//
// The reference RTL assigned tx_power = temp, which makes transmit power rise
// with interference. That contradicts the specified system behaviour and the
// paper's own prose ("a rise in interference => reduced transmit power").
//
// This module therefore allocates power from two independent limits:
//
//   power headroom = POWER_GAIN * (pilot_power + power_margin
//                                  - interference_thr - est_error)
//   load cap       = (pilot_power * CAP_SCALE) / (temp + 1)
//   tx_power       = min(max(headroom, 0), load_cap)
//
// Behaviour:
//   * interference_thr increases  -> headroom decreases, load increases -> tx down
//   * est_error increases         -> headroom decreases                   -> tx down
//   * power_margin decreases      -> headroom decreases                   -> tx down (safe)
//   * pilot_power increases       -> headroom and load cap increase        -> tx up
//   * divide-by-zero configuration-> tx_power forced to 0 (fail-safe)
// =============================================================================
`timescale 1ns/1ps
`default_nettype none

module tx_power_calc #(
    parameter int POWER_GAIN = 10,     // 16-bit input units -> power units
    parameter int CAP_SCALE  = 1000    // inverse-load cap scaling
) (
    input  logic [15:0] pilot_power,
    input  logic [15:0] interference_thr,
    input  logic [15:0] est_error,
    input  logic [15:0] power_margin,
    input  logic [31:0] load_metric,   // 'temp' from the reference equation
    input  logic        div_zero,      // power_margin + est_error == 0
    output logic [31:0] tx_power
);

    logic signed [63:0] headroom_raw;
    logic        [63:0] headroom;
    logic        [63:0] cap_numerator;
    logic        [31:0] cap_denominator;
    logic        [31:0] load_cap;
    logic        [63:0] tx_limited;

    // Widened signed link budget; no overflow for any 16-bit input combination.
    assign headroom_raw = $signed({48'd0, pilot_power})
                        + $signed({48'd0, power_margin})
                        - $signed({48'd0, interference_thr})
                        - $signed({48'd0, est_error});

    always_comb begin
        if (headroom_raw > 0)
            headroom = $unsigned(headroom_raw) * POWER_GAIN;
        else
            headroom = 64'd0;
    end

    // Inverse-load cap: small load (low interference / larger margin + error)
    // permits more power; large load reduces the cap.
    assign cap_numerator   = {48'd0, pilot_power} * CAP_SCALE;
    assign cap_denominator = load_metric + 32'd1;

    safe_div #(.WIDTH(32)) u_cap_div (
        .numerator   (cap_numerator[31:0]),
        .denominator (cap_denominator),
        .quotient    (load_cap)
    );

    always_comb begin
        if (headroom < {32'd0, load_cap})
            tx_limited = headroom;
        else
            tx_limited = {32'd0, load_cap};
    end

    always_comb begin
        if (div_zero)
            tx_power = 32'd0;                 // fail-safe on invalid denominator
        else if (tx_limited > 64'd4294967295)
            tx_power = 32'hFFFF_FFFF;         // saturate at 32-bit interface limit
        else
            tx_power = tx_limited;
    end

endmodule

`default_nettype wire
