// =============================================================================
// File        : spectral_eff_calc.sv
// Project     : Massive MIMO and Cell-Free MIMO Adaptive Power Control
// Description : Implements the reference spectral-efficiency relationship
//
//                   spectral_eff = (pilot_power / 10) - (est_error / 20)
//
//               in integer arithmetic. The mathematical result can be negative
//               (large estimation error relative to pilot power); the physical
//               output is saturated to the non-negative range 0 .. 32767 so
//               that the signed 16-bit result never wraps around.
// =============================================================================
`timescale 1ns/1ps
`default_nettype none

module spectral_eff_calc (
    input  logic [15:0]        pilot_power,
    input  logic [15:0]        est_error,
    output logic signed [15:0] spectral_eff
);

    logic [31:0]       pilot_term;
    logic [31:0]       error_term;
    logic signed [32:0] difference;

    assign pilot_term = {16'd0, pilot_power} / 32'd10;
    assign error_term = {16'd0, est_error}   / 32'd20;

    assign difference = $signed({1'b0, pilot_term}) - $signed({1'b0, error_term});

    always_comb begin
        if (difference <= 0)
            spectral_eff = 16'sd0;
        else if (difference > 33'sd32767)
            spectral_eff = 16'sd32767;
        else
            spectral_eff = difference;
    end

endmodule

`default_nettype wire
