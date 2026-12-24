// tb_fft32_top.v - system test: VIO-style inputs, ILA-style outputs.
// Tones at bins 3 and 7 -> peaks at 3, 7 and mirrors 25, 29, each |X| ~ 8192.
`timescale 1ns/1ps
module tb_fft32_top;
    reg clk = 0, rst = 1; always #5 clk = ~clk;
    reg [4:0] tone_a = 3, tone_b = 7; reg run = 0;
    wire in_valid, out_valid; wire [4:0] in_idx, out_bin;
    wire signed [15:0] in_sample, out_re, out_im; wire [15:0] out_mag;
    fft32_top #(.TW_FILE("mem/twiddle.mem"), .SIN_FILE("mem/sin32.mem")) dut (
        .clk(clk), .rst(rst), .tone_a(tone_a), .tone_b(tone_b), .run(run),
        .in_valid(in_valid), .in_idx(in_idx), .in_sample(in_sample),
        .out_valid(out_valid), .out_bin(out_bin), .out_re(out_re), .out_im(out_im), .out_mag(out_mag));
    integer errors = 0, frames = 0, nbins = 0; reg [31:0] peaks;
    always @(posedge clk) if (out_valid) begin
        if (out_mag > 4000) peaks[out_bin] = 1;
        nbins = nbins + 1;
        if (out_bin == 31) begin
            $display("frame %0d (tones %0d,%0d): bins above 4000 = %b", frames, tone_a, tone_b, peaks);
            if (peaks !== ((32'd1 << tone_a) | (32'd1 << tone_b) | (32'd1 << (32-tone_a)) | (32'd1 << (32-tone_b))))
                errors = errors + 1;
            peaks = 0; frames = frames + 1;
        end
    end
    initial begin
        peaks = 0;
        repeat (5) @(posedge clk); rst <= 0; run <= 1;
        wait (frames == 2);
        @(negedge clk); tone_a = 5; tone_b = 12;      // change tones, like moving the VIO
        wait (frames == 3);                            // let the in-flight frame finish
        wait (frames == 5);
        if (errors == 0 && nbins == 160) $display("PASS"); else $display("FAIL errors=%0d bins=%0d", errors, nbins);
        $finish;
    end
endmodule
