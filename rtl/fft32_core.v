// =============================================================
// fft32_core.v
// 32-point radix-2 decimation-in-time FFT, iterative, in place.
//
//  * ONE butterfly, reused 5 stages x 16 butterflies = 80 times
//  * Two dual-port RAM banks used ping-pong:
//      stage 0: bank0 -> bank1   stage 1: bank1 -> bank0  ...
//      stage 4: bank0 -> bank1   (result ends in bank1)
//  * Input written in bit-reversed order, output in natural order
//  * Fixed point: 16-bit signed (Q1.15), every stage divides by 2,
//    so the output is X[k] / 32 and can never overflow
//  * Butterfly pipeline: issue -> RAM/ROM read -> multiply -> write
// =============================================================
module fft32_core #(
    parameter TW_FILE = "twiddle.mem"
)(
    input  wire        clk,
    input  wire        rst,
    // load port (natural-order index; bit reversal done here)
    input  wire        ld_en,
    input  wire [4:0]  ld_addr,
    input  wire [15:0] ld_re,
    input  wire [15:0] ld_im,
    // control
    input  wire        start,
    output reg         busy,
    output reg         done,        // 1-cycle pulse
    // read port (natural order, 1-cycle latency)
    input  wire [4:0]  rd_addr,
    output wire [15:0] rd_re,
    output wire [15:0] rd_im
);
    localparam LAT = 2;              // issue -> write latency

    // ---------------- twiddle ROM (registered) ----------------
    reg [31:0] tw_rom [0:15];
    initial $readmemh(TW_FILE, tw_rom);
    reg [31:0] tw_q;

    // ---------------- sequencer ----------------
    reg [2:0] stage;                 // 0..4
    reg [4:0] cnt;                   // 0..(16+LAT) inside a stage
    wire issue = busy && (cnt < 16);
    wire [3:0] k = cnt[3:0];         // butterfly number in stage

    // DIT addressing:  half = 2^stage
    //   i0 = (k >> s) * 2*half + (k mod half),  i1 = i0 + half
    //   twiddle index = (k mod half) * (16 / half)
    reg [4:0] i0, i1;
    reg [3:0] tw_idx;
    always @(*) begin
        case (stage)
            3'd0: begin i0 = {k[3:0], 1'b0};             tw_idx = 4'd0;              end
            3'd1: begin i0 = {k[3:1], 1'b0, k[0]};       tw_idx = {k[0], 3'b000};    end
            3'd2: begin i0 = {k[3:2], 1'b0, k[1:0]};     tw_idx = {k[1:0], 2'b00};   end
            3'd3: begin i0 = {k[3],   1'b0, k[2:0]};     tw_idx = {k[2:0], 1'b0};    end
            default: begin i0 = {1'b0, k[3:0]};          tw_idx = k[3:0];            end
        endcase
        i1 = i0 | (5'd1 << stage);
    end

    // delayed write addresses / valid
    reg [4:0] i0_d1, i1_d1, i0_d2, i1_d2;
    reg       v_d1, v_d2;

    // ---------------- RAM banks ----------------
    wire src_is_bank0 = ~stage[0];   // even stages read bank0
    reg         we0_a, we0_b, we1_a, we1_b;
    reg  [4:0]  a0_a, a0_b, a1_a, a1_b;
    reg  [31:0] d0_a, d0_b, d1_a, d1_b;
    wire [31:0] q0_a, q0_b, q1_a, q1_b;

    tdp_ram #(.DATA_W(32), .DEPTH(32)) bank0 (
        .clk(clk), .we_a(we0_a), .addr_a(a0_a), .din_a(d0_a), .dout_a(q0_a),
                   .we_b(we0_b), .addr_b(a0_b), .din_b(d0_b), .dout_b(q0_b));
    tdp_ram #(.DATA_W(32), .DEPTH(32)) bank1 (
        .clk(clk), .we_a(we1_a), .addr_a(a1_a), .din_a(d1_a), .dout_a(q1_a),
                   .we_b(we1_b), .addr_b(a1_b), .din_b(d1_b), .dout_b(q1_b));

    // ---------------- butterfly datapath ----------------
    // cycle 1: operands from RAM/ROM
    reg  src0_d1;
    wire [31:0] opA = src0_d1 ? q0_a : q1_a;
    wire [31:0] opB = src0_d1 ? q0_b : q1_b;
    wire signed [15:0] a_re = opA[31:16], a_im = opA[15:0];
    wire signed [15:0] b_re = opB[31:16], b_im = opB[15:0];
    wire signed [15:0] w_re = tw_q[31:16], w_im = tw_q[15:0];

    // cycle 1 -> 2: four real multiplies (each maps to one DSP48)
    reg signed [31:0] p_rr, p_ii, p_ri, p_ir;
    reg signed [15:0] a_re_d, a_im_d;
    always @(posedge clk) begin
        p_rr <= b_re * w_re;
        p_ii <= b_im * w_im;
        p_ri <= b_re * w_im;
        p_ir <= b_im * w_re;
        a_re_d <= a_re;
        a_im_d <= a_im;
    end

    // cycle 2: t = b * W ;  A' = (a + t)/2 ;  B' = (a - t)/2
    wire signed [32:0] t_re_full = p_rr - p_ii;
    wire signed [32:0] t_im_full = p_ri + p_ir;
    wire signed [16:0] t_re = t_re_full >>> 15;   // back to Q1.15
    wire signed [16:0] t_im = t_im_full >>> 15;
    wire signed [17:0] s_re = a_re_d + t_re, d_re = a_re_d - t_re;
    wire signed [17:0] s_im = a_im_d + t_im, d_im = a_im_d - t_im;
    wire [31:0] outA = {s_re[16:1], s_im[16:1]};   // divide by 2
    wire [31:0] outB = {d_re[16:1], d_im[16:1]};

    // bit reversal for loading
    wire [4:0] ld_rev = {ld_addr[0], ld_addr[1], ld_addr[2], ld_addr[3], ld_addr[4]};

    // destination bank of the write in flight (one stage behind issue)
    reg dst0_d2;

    // ---------------- RAM port muxing ----------------
    always @(*) begin
        we0_a = 0; we0_b = 0; we1_a = 0; we1_b = 0;
        a0_a = 0; a0_b = 0; a1_a = 0; a1_b = 0;
        d0_a = 0; d0_b = 0; d1_a = 0; d1_b = 0;
        if (!busy) begin
            // idle: load into bank0, read result from bank1
            we0_a = ld_en;  a0_a = ld_rev;  d0_a = {ld_re, ld_im};
            a1_a  = rd_addr;
        end else begin
            // read side (issue)
            if (src_is_bank0) begin a0_a = i0; a0_b = i1; end
            else              begin a1_a = i0; a1_b = i1; end
            // write side (2 cycles later, other bank)
            if (v_d2) begin
                if (dst0_d2) begin we0_a = 1; a0_a = i0_d2; d0_a = outA;
                                   we0_b = 1; a0_b = i1_d2; d0_b = outB; end
                else         begin we1_a = 1; a1_a = i0_d2; d1_a = outA;
                                   we1_b = 1; a1_b = i1_d2; d1_b = outB; end
            end
        end
    end
    assign rd_re = q1_a[31:16];
    assign rd_im = q1_a[15:0];

    // ---------------- control ----------------
    always @(posedge clk) begin
        if (rst) begin
            busy <= 0; done <= 0; stage <= 0; cnt <= 0;
            v_d1 <= 0; v_d2 <= 0; src0_d1 <= 0; dst0_d2 <= 0;
        end else begin
            done <= 0;
            tw_q <= tw_rom[tw_idx];
            // pipeline bookkeeping
            v_d1 <= issue;       v_d2 <= v_d1;
            i0_d1 <= i0;         i1_d1 <= i1;
            i0_d2 <= i0_d1;      i1_d2 <= i1_d1;
            src0_d1 <= src_is_bank0;
            dst0_d2 <= ~src0_d1;           // write to the other bank

            if (!busy) begin
                if (start) begin busy <= 1; stage <= 0; cnt <= 0; end
            end else if (cnt == 16 + LAT) begin   // stage drained
                cnt <= 0;
                if (stage == 4) begin busy <= 0; done <= 1; end
                else stage <= stage + 1'b1;
            end else
                cnt <= cnt + 1'b1;
        end
    end
endmodule
