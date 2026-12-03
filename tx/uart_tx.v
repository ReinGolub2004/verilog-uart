`timescale 1ns / 1ps
module uart_tx(
    input clk,
    input reset,
    input wren,
    input rden,
    input [7:0] din,
    input [2:0] addr,
    output reg [7:0] dout,
    output txout
);

    parameter PERIOD = 8'h1A;

    reg [7:0] period_reg;
    reg txdone;
    reg set_txdone_r;

    wire fifo_full;
    wire fifo_empty;
    wire [7:0] fifo_dout;
    wire fifo_wren;
    reg fifo_rden;

    assign fifo_wren = wren && (addr == 3'b001);

    reg [3:0] tx_count;

    always @(posedge clk or posedge reset)
        if (reset) tx_count <= 0;
        else if (fifo_wren && tx_count < 8) tx_count <= tx_count + 1;

    wire txfull_bit = (tx_count >= 8);

    wire [7:0] status_reg = {6'b000000, txdone, txfull_bit};

    fifo #(.ADDR_WIDTH(3)) u_tx_fifo (
        .clk(clk),
        .reset(reset),
        .sclr(1'b0),
        .wren(fifo_wren),
        .rden(fifo_rden),
        .din(din),
        .full(fifo_full),
        .empty(fifo_empty),
        .dout(fifo_dout)
    );

    reg [7:0] timer;
    reg baudclk16x;
    wire timer_match = (timer == period_reg);

    reg timer_en_r;
    reg timer_sclr_r;

    always @(posedge clk or posedge reset) begin
        if (reset) begin
            timer <= 0;
            baudclk16x <= 0;
        end else if (timer_sclr_r) begin
            timer <= 0;
            baudclk16x <= 0;
        end else if (timer_en_r) begin
            if (timer_match) begin
                timer <= 0;
                baudclk16x <= ~baudclk16x;
            end else timer <= timer + 1;
        end
    end

    reg [3:0] bittimer;
    reg [3:0] bitcnt;
    reg bittimer_en_r;
    reg bittimer_sclr_r;
    reg bitcnt_en_r;
    reg bitcnt_sclr_r;

    always @(posedge clk or posedge reset) begin
        if (reset) begin
            bittimer <= 0;
            bitcnt <= 0;
        end else begin
            if (bittimer_sclr_r) bittimer <= 0;
            else if (bittimer_en_r) bittimer <= bittimer + 1;

            if (bitcnt_sclr_r) bitcnt <= 0;
            else if (bitcnt_en_r) bitcnt <= bitcnt + 1;
        end
    end

    reg [9:0] sreg;
    reg sreg_ld_r;
    reg sreg_en_r;

    assign txout = sreg[0];

    always @(posedge clk or posedge reset)
        if (reset) sreg <= 10'b1111111111;
        else if (sreg_ld_r) sreg <= {1'b1, fifo_dout, 1'b0};
        else if (sreg_en_r) sreg <= {1'b1, sreg[9:1]};

    always @(posedge clk or posedge reset)
        if (reset) period_reg <= PERIOD;
        else if (wren && addr == 3'b000) period_reg <= din;

    always @(posedge clk or posedge reset) begin
        if (reset) txdone <= 0;
        else begin
            if (set_txdone_r) txdone <= 1;
            if (wren && addr == 3'b011) txdone <= 0;
        end
    end

    reg [2:0] addr_r;
    reg rden_r;
    reg [7:0] dout_r;

    always @(posedge clk or posedge reset) begin
        if (reset) begin
            addr_r <= 0;
            rden_r <= 0;
        end else begin
            addr_r <= addr;
            rden_r <= rden;
        end
    end

    always @* begin
        dout_r = 8'h00;
        if (rden_r) begin
            case (addr_r)
                3'b000: dout_r = period_reg;
                3'b011: dout_r = status_reg;
                default: dout_r = 8'h00;
            endcase
        end
    end

    always @(posedge clk or posedge reset)
        if (reset) dout <= 8'h00;
        else dout <= dout_r;

    localparam S_INPUT_WAIT = 0;
    localparam S_LDSHIFT = 1;
    localparam S_SHIFT1 = 2;
    localparam S_SHIFT2 = 3;

    reg [1:0] state, next_state;

    always @(posedge clk or posedge reset)
        if (reset) state <= S_INPUT_WAIT;
        else state <= next_state;

    always @* begin
        timer_en_r = 0;
        timer_sclr_r = 0;
        bittimer_en_r = 0;
        bittimer_sclr_r = 0;
        bitcnt_en_r = 0;
        bitcnt_sclr_r = 0;
        sreg_ld_r = 0;
        sreg_en_r = 0;
        fifo_rden = 0;
        set_txdone_r = 0;
        next_state = state;

        case (state)
            S_INPUT_WAIT: begin
                timer_sclr_r = 1;
                bittimer_sclr_r = 1;
                bitcnt_sclr_r = 1;
                if (!fifo_empty) next_state = S_LDSHIFT;
            end

            S_LDSHIFT: begin
                fifo_rden = 1;
                sreg_ld_r = 1;
                next_state = S_SHIFT1;
            end

            S_SHIFT1: begin
                timer_en_r = 1;
                if (bitcnt == 10) begin
                    set_txdone_r = 1;
                    next_state = S_INPUT_WAIT;
                end else if (baudclk16x) begin
                    bittimer_en_r = 1;
                    next_state = S_SHIFT2;
                end
            end

            S_SHIFT2: begin
                timer_en_r = 1;
                if (!baudclk16x) begin
                    if (bittimer == 0) begin
                        bitcnt_en_r = 1;
                        sreg_en_r = 1;
                    end
                    next_state = S_SHIFT1;
                end
            end
        endcase
    end

endmodule
