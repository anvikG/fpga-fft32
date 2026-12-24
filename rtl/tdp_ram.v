// =============================================================
// tdp_ram.v
// True dual-port RAM, synchronous read (1-cycle latency).
// Written in the Xilinx inference template, so Vivado maps it to
// a block RAM (or LUT RAM for small depths - see ram_style).
// =============================================================
module tdp_ram #(
    parameter DATA_W = 32,
    parameter DEPTH  = 32
)(
    input  wire                     clk,
    // port A
    input  wire                     we_a,
    input  wire [$clog2(DEPTH)-1:0] addr_a,
    input  wire [DATA_W-1:0]        din_a,
    output reg  [DATA_W-1:0]        dout_a,
    // port B
    input  wire                     we_b,
    input  wire [$clog2(DEPTH)-1:0] addr_b,
    input  wire [DATA_W-1:0]        din_b,
    output reg  [DATA_W-1:0]        dout_b
);
    (* ram_style = "block" *)
    reg [DATA_W-1:0] mem [0:DEPTH-1];

    always @(posedge clk) begin
        if (we_a) mem[addr_a] <= din_a;
        dout_a <= mem[addr_a];
    end

    always @(posedge clk) begin
        if (we_b) mem[addr_b] <= din_b;
        dout_b <= mem[addr_b];
    end
endmodule
