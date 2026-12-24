// tb_fft32_core.v - loads tb/vec_in.mem (32 x {re,im}), runs the FFT,
// writes tb/vec_out.txt; scripts/check_fft.py compares with numpy.
`timescale 1ns/1ps
module tb_fft32_core;
    reg clk = 0, rst = 1; always #5 clk = ~clk;
    reg ld_en = 0; reg [4:0] ld_addr = 0; reg [15:0] ld_re = 0, ld_im = 0;
    reg start = 0; wire busy, done;
    reg [4:0] rd_addr = 0; wire [15:0] rd_re, rd_im;
    fft32_core #(.TW_FILE("mem/twiddle.mem")) dut(.clk(clk), .rst(rst),
        .ld_en(ld_en), .ld_addr(ld_addr), .ld_re(ld_re), .ld_im(ld_im),
        .start(start), .busy(busy), .done(done),
        .rd_addr(rd_addr), .rd_re(rd_re), .rd_im(rd_im));
    reg [31:0] vin [0:31];
    integer i, f, cycles;
    initial begin
        $readmemh("tb/vec_in.mem", vin);
        repeat (3) @(posedge clk); rst <= 0;
        for (i = 0; i < 32; i = i + 1) begin
            @(posedge clk); ld_en <= 1; ld_addr <= i; {ld_re, ld_im} <= vin[i];
        end
        @(posedge clk); ld_en <= 0; start <= 1;
        @(posedge clk); start <= 0; cycles = 0;
        while (!done) begin @(posedge clk); cycles = cycles + 1; end
        $display("FFT done in %0d cycles", cycles);
        f = $fopen("tb/vec_out.txt", "w");
        for (i = 0; i < 32; i = i + 1) begin
            rd_addr <= i; @(posedge clk); #1;
            $fdisplay(f, "%0d %0d", $signed(rd_re), $signed(rd_im));
        end
        $fclose(f); $finish;
    end
endmodule
