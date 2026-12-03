module fifo #(parameter ADDR_WIDTH = 3)(
    input clk,
    input reset,
    input sclr,
    input wren,
    input rden,
    input  [8:0] din,
    output       full,
    output       empty,
    output [8:0] dout
);

    reg [8:0] mem[(2**ADDR_WIDTH)-1:0];
    reg [ADDR_WIDTH-1:0] wptr;
    reg [ADDR_WIDTH-1:0] rptr;
    reg [ADDR_WIDTH:0] count;

    assign full  = (count == (2**ADDR_WIDTH));
    assign empty = (count == 0);

    assign dout = mem[rptr];

    always @(posedge clk or posedge reset) begin
        if (reset) begin
            wptr  <= 0;
            rptr  <= 0;
            count <= 0;
        end else if (sclr) begin
            wptr  <= 0;
            rptr  <= 0;
            count <= 0;
        end else begin
            if (wren && !full) begin
                mem[wptr] <= din;
                wptr <= wptr + 1;
                if (!rden)
                    count <= count + 1;
            end
            if (rden && !empty) begin
                rptr <= rptr + 1;
                if (!wren)
                    count <= count - 1;
            end
        end
    end

endmodule
