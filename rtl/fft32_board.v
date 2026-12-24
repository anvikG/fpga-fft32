// =============================================================
// fft32_board.v  -  board top level with VIO and ILA
//
// Generate two IPs in Vivado (IP Catalog) before synthesis:
//   vio_0 : 0 probe_in, 3 probe_out  widths 5, 5, 1
//           (initial values: 3, 7, 1)
//   ila_0 : 9 probes  widths 1,5,16, 1,5,16,16,16, 1
//           depth 1024, capture control ON (advanced trigger optional)
// =============================================================
module fft32_board (
    input  wire clk100,
    input  wire rst_btn
);
    wire [4:0] tone_a, tone_b;
    wire       run;

    wire        in_valid, out_valid;
    wire [4:0]  in_idx, out_bin;
    wire [15:0] in_sample, out_re, out_im, out_mag;

    reg [1:0] rs = 2'b11;                       // reset synchroniser
    always @(posedge clk100) rs <= {rs[0], rst_btn};

    vio_0 u_vio (
        .clk        (clk100),
        .probe_out0 (tone_a),
        .probe_out1 (tone_b),
        .probe_out2 (run)
    );

    fft32_top u_fft (
        .clk(clk100), .rst(rs[1]),
        .tone_a(tone_a), .tone_b(tone_b), .run(run),
        .in_valid(in_valid), .in_idx(in_idx), .in_sample(in_sample),
        .out_valid(out_valid), .out_bin(out_bin),
        .out_re(out_re), .out_im(out_im), .out_mag(out_mag)
    );

    ila_0 u_ila (
        .clk    (clk100),
        .probe0 (in_valid),  .probe1 (in_idx),  .probe2 (in_sample),
        .probe3 (out_valid), .probe4 (out_bin), .probe5 (out_re),
        .probe6 (out_im),    .probe7 (out_mag), .probe8 (run)
    );
endmodule
