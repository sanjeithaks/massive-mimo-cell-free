// =============================================================================
// File        : power_control_core.sv
// Project     : Massive MIMO and Cell-Free MIMO Adaptive Power Control
// Description : Combinational arithmetic core of the adaptive power controller.
//
//               It computes:
//                 * the reference interference-load metric 'temp'
//                 * the corrected transmit power (dual-limit law)
//                 * spectral efficiency (reference equation, clamped)
//                 * BER (reference equation, clamped)
// =============================================================================
`timescale 1ns/1ps
`default_nettype none

module power_control_core #(
    parameter int POWER_GAIN = 10,
    parameter int CAP_SCALE  = 1000
) (
    input  logic [15:0]        pilot_power,
    input  logic [15:0]        interference_thr,
    input  logic [15:0]        est_error,
    input  logic [15:0]        power_margin,

    output logic [31:0]        tx_power,
    output logic signed [15:0] spectral_eff,
    output logic [15:0]        ber,
    output logic [31:0]        interference_load,
    output logic               div_zero
);

    // -------------------------------------------------------------------------
    // Reference interference-load metric:
    //     temp = (interference_thr * 100) / (power_margin + est_error)
    // -------------------------------------------------------------------------
    logic [31:0] denominator_sum;
    logic [31:0] denominator_guard;
    logic [31:0] load_numerator;
    logic [31:0] load_quotient;

    assign denominator_sum   = {16'd0, power_margin} + {16'd0, est_error};
    assign div_zero          = (denominator_sum == 32'd0);
    assign denominator_guard = div_zero ? 32'd1 : denominator_sum;
    assign load_numerator    = {16'd0, interference_thr} * 32'd100;

    safe_div #(.WIDTH(32)) u_load_div (
        .numerator   (load_numerator),
        .denominator (denominator_guard),
        .quotient    (load_quotient)
    );

    assign interference_load = div_zero ? 32'd0 : load_quotient;

    // -------------------------------------------------------------------------
    // Corrected adaptive transmit power.
    // -------------------------------------------------------------------------
    tx_power_calc #(
        .POWER_GAIN (POWER_GAIN),
        .CAP_SCALE  (CAP_SCALE)
    ) u_tx_power (
        .pilot_power      (pilot_power),
        .interference_thr (interference_thr),
        .est_error        (est_error),
        .power_margin     (power_margin),
        .load_metric      (interference_load),
        .div_zero         (div_zero),
        .tx_power         (tx_power)
    );

    // -------------------------------------------------------------------------
    // Reference spectral-efficiency equation (clamped to physical range).
    // -------------------------------------------------------------------------
    spectral_eff_calc u_spectral_eff (
        .pilot_power  (pilot_power),
        .est_error    (est_error),
        .spectral_eff (spectral_eff)
    );

    // -------------------------------------------------------------------------
    // Reference BER equation.
    // -------------------------------------------------------------------------
    ber_calc u_ber (
        .est_error        (est_error),
        .interference_thr (interference_thr),
        .ber              (ber)
    );

endmodule

`default_nettype wire
