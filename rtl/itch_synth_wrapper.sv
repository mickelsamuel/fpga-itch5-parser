//============================================================================
// ITCH Parser Synthesis Wrapper for Digilent Arty A7-100T
//============================================================================
// PURPOSE
//   This module exists ONLY to give Vivado a synthesizable top whose physical
//   ports map 1:1 onto real Arty A7-100T board pins (clock, reset button,
//   4 slide switches, 4 push buttons, 4 LEDs). The core itch_parser exposes an
//   8-bit AXI-Stream input and ~900 bits of packed-struct outputs, which cannot
//   be pinned directly to the board's limited I/O. This wrapper:
//
//     * Registers the narrow board inputs (sw/btn) and drives the parser's
//       byte-stream input from them, so the parser's INPUT path is bounded by
//       real flip-flops at the device boundary.
//     * Registers a wide XOR/OR reduction of EVERY parser output bit down onto
//       the 4 LEDs, so the parser's OUTPUT path is real AND the synthesizer
//       cannot prune the parser logic as dead code (the LEDs functionally
//       depend on all parser outputs).
//
//   It does NOT alter itch_parser behavior in any way — itch_parser is
//   instantiated verbatim. The Verilator regression continues to target
//   itch_parser directly (unchanged), so simulation behavior is unaffected.
//
//   This wrapper is a SYNTHESIS HARNESS, not a functional design. It is not a
//   wire-to-book pipeline and makes no claim to be one. Its only job is to let
//   the Arty's place-and-route close timing on the parser core at 100 MHz with
//   realistic I/O registration, so the reported WNS/utilization reflect the
//   parser logic rather than a pile of phantom top-level I/O buffers.
//
// SINGLE CLOCK DOMAIN
//   Everything here runs on the single 100 MHz board clock (clk). The active-
//   high board reset button (ck_rst on the Arty is active-low CPU reset; we
//   invert once at the boundary to produce the parser's active-low rst_n) is
//   synchronized to clk before use. No second clock, no derived clock.
//============================================================================

module itch_synth_wrapper
    import itch_pkg::*;
(
    input  logic        clk,        // 100 MHz board clock (Arty pin E3)
    input  logic        ck_rst_n,   // Arty board reset button (ck_rst, pin C2) — ACTIVE-LOW
    input  logic [3:0]  sw,         // 4 slide switches
    input  logic [3:0]  btn,        // 4 push buttons
    output logic [3:0]  led         // 4 green LEDs
);

    //------------------------------------------------------------------------
    // Reset synchronizer -> parser active-low reset (rst_n)
    //   The Arty ck_rst button is already active-low, matching the parser's
    //   active-low rst_n. We pass it through a 2-FF synchronizer so reset
    //   de-assertion is synchronous to clk (async-assert / sync-deassert).
    //------------------------------------------------------------------------
    logic [1:0] rst_sync_n;
    logic       rst_n;

    // The reset synchronizer is intentionally async-reset AND self-feeding
    // synchronously — the canonical async-assert/sync-deassert pattern. This is
    // the one correct place to mix the two, so the SYNCASYNCNET lint is a known
    // false positive here and is locally suppressed (scoped to this block only).
    /* verilator lint_off SYNCASYNCNET */
    always_ff @(posedge clk or negedge ck_rst_n) begin
        if (!ck_rst_n) rst_sync_n <= 2'b00;       // async assert reset (low)
        else           rst_sync_n <= {rst_sync_n[0], 1'b1}; // sync release
    end
    /* verilator lint_on SYNCASYNCNET */
    assign rst_n = rst_sync_n[1];

    //------------------------------------------------------------------------
    // Registered byte-stream stimulus driven from board inputs.
    //   tdata  : built from the 8 user inputs (4 switches + 4 buttons) so the
    //            parser's data path is exercised from real device pins.
    //   tvalid : gated by btn[0] so the host can pulse bytes in.
    // This is harness stimulus only; it does not implement a real ITCH feed.
    //------------------------------------------------------------------------
    logic [7:0] s_axis_tdata_q;
    logic       s_axis_tvalid_q;
    logic       s_axis_tready;

    // Async-reset to match the parser core's reset style (single consistent
    // reset convention across the whole design — avoids sync/async mixing).
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            s_axis_tdata_q  <= 8'd0;
            s_axis_tvalid_q <= 1'b0;
        end else begin
            s_axis_tdata_q  <= {btn, sw};   // 8-bit input from board pins
            s_axis_tvalid_q <= btn[0];      // valid pulse under host control
        end
    end

    //------------------------------------------------------------------------
    // Parser instantiation (verbatim core — no behavioral change)
    //------------------------------------------------------------------------
    add_order_t      add_order_data;
    logic            add_order_valid;
    order_executed_t order_exec_data;
    logic            order_exec_valid;
    order_delete_t   order_delete_data;
    logic            order_delete_valid;
    logic [31:0]     msg_count;
    logic [31:0]     add_order_count;
    logic [31:0]     error_count;
    logic            parsing_active;

    itch_parser u_itch_parser (
        .clk                (clk),
        .rst_n              (rst_n),
        .s_axis_tdata       (s_axis_tdata_q),
        .s_axis_tvalid      (s_axis_tvalid_q),
        .s_axis_tready      (s_axis_tready),
        .add_order_data     (add_order_data),
        .add_order_valid    (add_order_valid),
        .order_exec_data    (order_exec_data),
        .order_exec_valid   (order_exec_valid),
        .order_delete_data  (order_delete_data),
        .order_delete_valid (order_delete_valid),
        .msg_count          (msg_count),
        .add_order_count    (add_order_count),
        .error_count        (error_count),
        .parsing_active     (parsing_active)
    );

    //------------------------------------------------------------------------
    // Wide output reduction -> 4 LEDs.
    //   Every parser output bit folds into the LED register, so synthesis
    //   cannot eliminate the parser logic, and the timing tool sees a genuine
    //   register-to-register output path from the parser core.
    //------------------------------------------------------------------------
    logic led0_d, led1_d, led2_d, led3_d;

    always_comb begin
        // led0: fold the full Add Order struct + its valid
        led0_d = (^add_order_data) ^ add_order_valid;
        // led1: fold Order Executed + Order Delete structs + their valids
        led1_d = (^order_exec_data) ^ order_exec_valid
               ^ (^order_delete_data) ^ order_delete_valid;
        // led2: fold all status counters
        led2_d = (^msg_count) ^ (^add_order_count) ^ (^error_count);
        // led3: fold control/handshake signals
        led3_d = s_axis_tready ^ parsing_active;
    end

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            led <= 4'd0;
        end else begin
            led <= {led3_d, led2_d, led1_d, led0_d};
        end
    end

endmodule : itch_synth_wrapper
