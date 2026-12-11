// =============================================================================
// File        : ber_calc.sv
// Project     : Massive MIMO and Cell-Free MIMO Adaptive Power Control
// Description : Implements the reference bit-error-rate relationship
//
//                   ber = (est_error / 5) + (interference_thr / 50)
//
//               as an unsigned integer metric. The worst-case mathematical
//               value (65535/5 + 65535/50 = 14417) fits in 16 bits, but the
//               output is nevertheless saturated to protect the interface if
//               the expression is widened in a future revision.
// =============================================================================
`timescale 1ns/1ps
`default_nettype none

module ber_calc (
    input  logic [15:0] est_error,
    input  logic [15:0] interference_thr,
    output logic [15:0] ber
);

    logic [31:0] error_term;
    logic [31:0] interference_term;
    logic [31:0] ber_sum;

    assign error_term        = {16'd0, est_error}        / 32'd5;
    assign interference_term = {16'd0, interference_thr} / 32'd50;
    assign ber_sum           = error_term + interference_term;

    always_comb begin
        if (ber_sum > 32'd65535)
            ber = 16'hFFFF;
        else
            ber = ber_sum;
    end

endmodule

`default_nettype wire
