# Verilog UART

A register-mapped UART transmitter and receiver written in Verilog for a Xilinx Artix-7 FPGA (Digilent Basys 3). Both sides use 8-entry FIFOs and a programmable baud-rate period register, and the receiver oversamples at 16x with framing-error and overrun detection.

Frames are 8N1 (1 start bit, 8 data bits LSB-first, 1 stop bit). Both modules derive a 16x baud tick from the system clock:

```
baud = f_clk / (32 * (PERIOD + 1))
```

For example, `PERIOD = 0x0C` gives roughly 115200 baud from a 50 MHz clock.

## Transmitter (`tx/`)

| Address | Access | Register |
|---|---|---|
| `0x0` | R/W | Baud period |
| `0x1` | W | Transmit data (pushed into the TX FIFO) |
| `0x3` | R | Status: bit 1 = TXDONE, bit 0 = TXFULL. Writing to `0x3` clears TXDONE |

A four-state control FSM (wait for data, load shift register, shift high/low phases) pulls bytes from the FIFO, frames them in a 10-bit shift register, and shifts them out on `txout`. TXDONE is set after each byte's stop bit.

## Receiver (`rx/`)

| Address | Access | Register |
|---|---|---|
| `0x4` | R/W | Baud period |
| `0x5` | R | Receive data (pops the RX FIFO): bit 8 = framing error, bits 7-0 = data |
| `0x7` | W | Control: bit 0 = RXEN. Writing 0 disables the receiver, flushes the FIFO, and clears OVERRUN |
| `0x7` | R | Status: bit 2 = OVERRUN, bit 1 = DATARDY, bit 0 = RXEN |

- Two-flip-flop synchronizer on `rxin` and falling-edge start-bit detection
- Each bit is sampled at the middle of its 16 oversampling ticks
- A framing error is flagged if the start bit is not low or the stop bit is not high at mid-bit, and is stored alongside the byte
- If a byte arrives while the FIFO is full, OVERRUN is set and the receiver holds until it is re-enabled

Register reads are registered, so read data is valid one clock after `rden` and `addr` are applied.

## Files

| File | Description |
|---|---|
| `tx/uart_tx.v` | Transmitter: register interface, baud generator, shift register, control FSM |
| `tx/fifo.v` | 8-bit, 8-entry FIFO |
| `tx/Basys3.xdc` | Board constraints: switches drive the bus, LEDs show `dout`, `txout` goes to the USB-UART bridge (pin A18) |
| `rx/uart_rx.v` | Receiver: synchronizer, baud generator, sampling FSM, status/control registers |
| `rx/fifo.v` | 9-bit, 8-entry FIFO with synchronous clear |
