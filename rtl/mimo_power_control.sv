// =============================================================================
// File        : mimo_power_control.sv
// Project     : Massive MIMO and Cell-Free MIMO Adaptive Power Control
// Description : Top-level, 2-stage registered adaptive power controller for a
//               Massive MIMO / Cell-Free Massive MIMO access point.
//
//               Pipeline:
//                 stage 1 : capture the four 16-bit channel/control inputs
//                 stage 2 : capture the combinational core results and assert
//                           valid_out
//
//               Latency from valid_in to valid_out is exactly two clock cycles.
//               Reset is asynchronous, active-low.
// =============================================================================
`timescale 1ns/1ps
`default_nettype none

module mimo_power_control #(
    parameter int POWER_GAIN = 10,
    parameter int CAP_SCALE  = 1000
) (
    input  logic               clk,
    input  logic               rst_n,
    input  logic               valid_in,

    input  logic [15:0]        pilot_power,
    input  logic [15:0]        interference_thr,
    input  logic [15:0]        est_error,
    input  logic [15:0]        power_margin,

    output logic [31:0]        tx_power,
    output logic signed [15:0] spectral_eff,
    output logic [15:0]        ber,
    output logic [31:0]        interference_load,
    output logic               div_zero,
    output logic               valid_out
);

    // Stage-1 input registers.
    logic [15:0] s1_pilot_power;
    logic [15:0] s1_interference_thr;
    logic [15:0] s1_est_error;
    logic [15:0] s1_power_margin;

    // Combinational core outputs.
    logic [31:0]        core_tx_power;
    logic signed [15:0] core_spectral_eff;
    logic [15:0]        core_ber;
    logic [31:0]        core_interference_load;
    logic               core_div_zero;

    // Valid pipeline: bit 0 = stage 1, bit 1 = stage 2.
    logic [1:0] valid_pipe;

    power_control_core #(
        .POWER_GAIN (POWER_GAIN),
        .CAP_SCALE  (CAP_SCALE)
    ) u_core (
        .pilot_power       (s1_pilot_power),
        .interference_thr  (s1_interference_thr),
        .est_error         (s1_est_error),
        .power_margin      (s1_power_margin),
        .tx_power          (core_tx_power),
        .spectral_eff      (core_spectral_eff),
        .ber               (core_ber),
        .interference_load (core_interference_load),
        .div_zero          (core_div_zero)
    );

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            valid_pipe <= 2'b00;
        end else begin
            valid_pipe <= {valid_pipe[0], valid_in};
        end
    end

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            s1_pilot_power      <= 16'd0;
            s1_interference_thr <= 16'd0;
            s1_est_error        <= 16'd0;
            s1_power_margin     <= 16'd0;

            tx_power          <= 32'd0;
            spectral_eff      <= 16'sd0;
            ber               <= 16'd0;
            interference_load <= 32'd0;
            div_zero          <= 1'b0;
        end else begin
            if (valid_in) begin
                s1_pilot_power      <= pilot_power;
                s1_interference_thr <= interference_thr;
                s1_est_error        <= est_error;
                s1_power_margin     <= power_margin;
            end

            if (valid_pipe[0]) begin
                tx_power          <= core_tx_power;
                spectral_eff      <= core_spectral_eff;
                ber               <= core_ber;
                interference_load <= core_interference_load;
                div_zero          <= core_div_zero;
            end
        end
    end

    assign valid_out = valid_pipe[1];

endmodule

`default_nettype wire
