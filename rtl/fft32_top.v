// =============================================================
// fft32_top.v  -  test-signal generator + FFT core + magnitude
//
//   VIO  --> tone_a, tone_b, run
//              |
//   signal generator: x[n] = (sin(2*pi*a*n/32) + sin(2*pi*b*n/32)) / 2
//              |  (32 samples, watch in_* on the ILA)
//          fft32_core  (32-point radix-2, 96 cycles)
//              |  (32 bins, watch out_* on the ILA)
//   ILA  <--  out_bin, out_re, out_im, out_mag
//
// With run = 1 the frame repeats forever: load 32 samples, run the
// FFT, read out 32 bins, repeat (about 200 clock cycles per frame).
// =============================================================
module fft32_top #(
    parameter TW_FILE  = "twiddle.mem",
    parameter SIN_FILE = "sin32.mem"
)(
    input  wire        clk,
    input  wire        rst,
    // ---------- from VIO ----------
    input  wire [4:0]  tone_a,        // bin of the first tone  (0..31)
    input  wire [4:0]  tone_b,        // bin of the second tone (0..31)
    input  wire        run,           // 1 = keep transforming
    // ---------- to ILA: input signal ----------
    output reg         in_valid,
    output reg  [4:0]  in_idx,        // n
    output reg  signed [15:0] in_sample,   // x[n]
    // ---------- to ILA: FFT output ----------
    output reg         out_valid,
    output reg  [4:0]  out_bin,       // k
    output reg  signed [15:0] out_re,      // Re X[k] / 32
    output reg  signed [15:0] out_im,      // Im X[k] / 32
    output reg  [15:0] out_mag        // |X[k]| estimate
);
    // ---------- one-cycle sine table: sin(2*pi*i/32), Q1.15 ----------
    reg signed [15:0] sin32 [0:31];
    initial $readmemh(SIN_FILE, sin32);

    // ---------- control FSM ----------
    localparam S_IDLE = 0, S_LOAD = 1, S_RUN = 2, S_READ = 3;
    reg [1:0] state;
    reg [5:0] cnt;
    reg       start;
    wire      busy, done;

    // signal generator: (a*n) mod 32 indexes the table; two tones, each halved
    wire [4:0] ia = tone_a * cnt[4:0];
    wire [4:0] ib = tone_b * cnt[4:0];
    wire signed [15:0] x = (sin32[ia] >>> 1) + (sin32[ib] >>> 1);

    wire        ld_en   = (state == S_LOAD);
    wire [4:0]  rd_addr = cnt[4:0];
    wire signed [15:0] rd_re, rd_im;

    fft32_core #(.TW_FILE(TW_FILE)) u_fft (
        .clk(clk), .rst(rst),
        .ld_en(ld_en), .ld_addr(cnt[4:0]), .ld_re(x), .ld_im(16'sd0),
        .start(start), .busy(busy), .done(done),
        .rd_addr(rd_addr), .rd_re(rd_re), .rd_im(rd_im));

    // |X| ~ max(|re|,|im|) + min(|re|,|im|)/2  (no multipliers)
    wire [15:0] ar = rd_re[15] ? -rd_re : rd_re;
    wire [15:0] ai = rd_im[15] ? -rd_im : rd_im;
    wire [15:0] mag = (ar > ai) ? ar + (ai >> 1) : ai + (ar >> 1);

    reg rd_pending;            // RAM read data arrives one cycle later
    reg [4:0] rd_bin;

    always @(posedge clk) begin
        if (rst) begin
            state <= S_IDLE; cnt <= 0; start <= 0;
            in_valid <= 0; in_idx <= 0; in_sample <= 0;
            out_valid <= 0; out_bin <= 0; out_re <= 0; out_im <= 0; out_mag <= 0;
            rd_pending <= 0; rd_bin <= 0;
        end else begin
            start     <= 0;
            in_valid  <= 0;
            out_valid <= 0;

            // RAM output -> ILA registers
            if (rd_pending) begin
                out_valid <= 1;
                out_bin   <= rd_bin;
                out_re    <= rd_re;
                out_im    <= rd_im;
                out_mag   <= mag;
            end
            rd_pending <= 0;

            case (state)
            S_IDLE: if (run) begin state <= S_LOAD; cnt <= 0; end

            S_LOAD: begin                       // 32 samples into the FFT
                in_valid  <= 1;
                in_idx    <= cnt[4:0];
                in_sample <= x;
                if (cnt == 31) begin state <= S_RUN; start <= 1; cnt <= 0; end
                else cnt <= cnt + 1'b1;
            end

            S_RUN: if (done) begin state <= S_READ; cnt <= 0; end

            S_READ: begin                       // 32 bins out
                rd_pending <= 1;
                rd_bin     <= cnt[4:0];
                if (cnt == 31) begin state <= S_IDLE; cnt <= 0; end
                else cnt <= cnt + 1'b1;
            end
            endcase
        end
    end
endmodule
