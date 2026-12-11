// =============================================================================
// File        : safe_div.sv
// Project     : Massive MIMO and Cell-Free MIMO Adaptive Power Control
// Description : Parameterised, combinational, unsigned restoring divider with
//               an explicit divide-by-zero guard. The guard returns zero rather
//               than propagating X, so an invalid configuration can never
//               corrupt downstream control logic.
// =============================================================================
`timescale 1ns/1ps
`default_nettype none

module safe_div #(
    parameter int WIDTH = 32
) (
    input  logic [WIDTH-1:0] numerator,
    input  logic [WIDTH-1:0] denominator,
    output logic [WIDTH-1:0] quotient
);

    // Restoring shift/subtract division. This is synthesizable RTL and avoids
    // relying on a tool-specific variable-division operator.
    function automatic [WIDTH-1:0] udiv (
        input [WIDTH-1:0] n,
        input [WIDTH-1:0] d
    );
        logic [WIDTH:0]   remainder;
        logic [WIDTH-1:0] result;
        integer           i;
        begin
            remainder = '0;
            result    = '0;
            if (d == '0) begin
                // Guard: an undefined quotient is reported as zero.
                result = '0;
            end else begin
                for (i = WIDTH-1; i >= 0; i = i - 1) begin
                    remainder = {remainder[WIDTH-1:0], n[i]};
                    if (remainder >= {1'b0, d}) begin
                        remainder = remainder - {1'b0, d};
                        result[i] = 1'b1;
                    end
                end
            end
            udiv = result;
        end
    endfunction

    assign quotient = udiv(numerator, denominator);

endmodule

`default_nettype wire
