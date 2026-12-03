`timescale 1ns / 1ps

module uart_rx (
    input        clk,
    input        reset,
    input        wren,
    input        rden,
    input  [7:0] din,
    input  [2:0] addr,
    output reg [8:0] dout,
    input        rxin
);

parameter PERIOD = 8'h1A;

/* ================= Baud Rate Period Register ================= */
reg [7:0] period_reg;

always @(posedge clk or posedge reset) begin
    if (reset)
        period_reg <= PERIOD;
    else if (wren && addr == 3'b100)
        period_reg <= din;
end

/* ================= Status and Control ================= */
reg rxen;
reg overrun;
reg overrun_set;

wire fifo_empty;
wire datardy = rxen && !fifo_empty;

always @(posedge clk or posedge reset) begin
    if (reset) begin
        rxen    <= 1'b0;
        overrun <= 1'b0;
    end else begin
        if (overrun_set)
            overrun <= 1'b1;

        if (wren && addr == 3'b111) begin
            rxen <= din[0];
            if (din[0] == 1'b0)
                overrun <= 1'b0;
        end
    end
end

/* ================= RX FIFO ================= */
wire fifo_full;
reg  fifo_wren;
reg  fifo_rden;
reg  [8:0] fifo_din;
wire [8:0] fifo_dout;

fifo #(.ADDR_WIDTH(3)) rx_fifo (
    .clk(clk),
    .reset(reset),
    .sclr(~rxen),
    .wren(fifo_wren),
    .rden(fifo_rden),
    .din(fifo_din),
    .full(fifo_full),
    .empty(fifo_empty),
    .dout(fifo_dout)
);

/* ================= RX Input Synchronizer ================= */
reg rx_ff1, rx_ff2;

always @(posedge clk or posedge reset) begin
    if (reset) begin
        rx_ff1 <= 1'b1;
        rx_ff2 <= 1'b1;
    end else begin
        rx_ff1 <= rxin;
        rx_ff2 <= rx_ff1;
    end
end

wire rx_sync = rx_ff2;

reg rx_prev;
always @(posedge clk or posedge reset) begin
    if (reset)
        rx_prev <= 1'b1;
    else
        rx_prev <= rx_sync;
end

wire start_edge = rx_prev && !rx_sync;

/* ================= Baud Rate Generator ================= */
reg [8:0] timer;
wire baud16_tick = (timer == {period_reg, 1'b1});

always @(posedge clk or posedge reset) begin
    if (reset || !rxen)
        timer <= 9'd0;
    else
        timer <= baud16_tick ? 9'd0 : timer + 9'd1;
end

/* ================= RX State Machine ================= */
localparam IDLE  = 3'd0,
           WAIT  = 3'd1,
           START = 3'd2,
           DATA  = 3'd3,
           STOP  = 3'd4,
           OVR   = 3'd5;

reg [2:0] state;
reg [3:0] sample_cnt;
reg [2:0] bit_cnt;
reg [7:0] data_reg;
reg framing_err;

always @(posedge clk or posedge reset) begin
    if (reset) begin
        state       <= IDLE;
        sample_cnt  <= 4'd0;
        bit_cnt     <= 3'd0;
        data_reg    <= 8'd0;
        framing_err <= 1'b0;
        fifo_wren   <= 1'b0;
        overrun_set <= 1'b0;
        fifo_din    <= 9'd0;
    end else begin
        fifo_wren   <= 1'b0;
        overrun_set <= 1'b0;
        fifo_din    <= {framing_err, data_reg};

        case (state)
            IDLE:
                if (rxen)
                    state <= WAIT;

            WAIT:
                if (!rxen)
                    state <= IDLE;
                else if (start_edge) begin
                    sample_cnt  <= 4'd0;
                    framing_err <= 1'b0;
                    state       <= START;
                end

            START:
                if (baud16_tick) begin
                    sample_cnt <= sample_cnt + 4'd1;
                    if (sample_cnt == 4'd7 && rx_sync)
                        framing_err <= 1'b1;
                    if (sample_cnt == 4'd15) begin
                        sample_cnt <= 4'd0;
                        bit_cnt    <= 3'd0;
                        state      <= DATA;
                    end
                end

            DATA:
                if (baud16_tick) begin
                    sample_cnt <= sample_cnt + 4'd1;
                    if (sample_cnt == 4'd7)
                        data_reg <= {rx_sync, data_reg[7:1]};
                    if (sample_cnt == 4'd15) begin
                        sample_cnt <= 4'd0;
                        bit_cnt    <= bit_cnt + 3'd1;
                        if (bit_cnt == 3'd7)
                            state <= STOP;
                    end
                end

            STOP:
                if (baud16_tick) begin
                    sample_cnt <= sample_cnt + 4'd1;
                    if (sample_cnt == 4'd7 && !rx_sync)
                        framing_err <= 1'b1;
                    if (sample_cnt == 4'd15) begin
                        sample_cnt <= 4'd0;
                        if (fifo_full) begin
                            overrun_set <= 1'b1;
                            state <= OVR;
                        end else begin
                            fifo_wren <= 1'b1;
                            framing_err <= 1'b0;
                            state <= WAIT;
                        end
                    end
                end

            OVR:
                if (!rxen)
                    state <= IDLE;
        endcase
    end
end

/* ================= Register Readback ================= */
reg [2:0] addr_r;
reg rden_r;

always @(posedge clk or posedge reset) begin
    if (reset) begin
        addr_r <= 3'd0;
        rden_r <= 1'b0;
    end else begin
        addr_r <= addr;
        rden_r <= rden;
    end
end

always @* begin
    dout = 9'd0;
    fifo_rden = 1'b0;

    if (rden_r) begin
        case (addr_r)
            3'b100: dout = {1'b0, period_reg};
            3'b101: begin
                dout = fifo_dout;
                fifo_rden = 1'b1;
            end
            3'b111: dout = {6'b0, overrun, datardy, rxen};
        endcase
    end
end

endmodule
