// top_cyclone3_sobel_otsu.v
// Cyclone III development board (EP3C120F780C7) wrapper:  UART -> FIFO -> core -> FIFO -> UART.
//
// Host protocol (8N1): 0xFF = start of frame, then IMG_WIDTH*IMG_HEIGHT pixels 0x00..0xFE in raster
// order. One byte is returned per pixel: sw_mode = 1 -> 0xFF/0x00 edges, sw_mode = 0 -> thinned
// magnitude. The edges of a frame use the threshold of the previous frame, so a still image is
// sent twice. The LEDs show the threshold that is currently applied.
module top_cyclone3_sobel_otsu #(
    parameter CLK_FREQ       = 50000000,
    parameter BAUD_RATE      = 115200,     // exact dividers: 115200 (0.01 %), 1000000, 2000000
    parameter IMG_WIDTH      = 160,
    parameter IMG_HEIGHT     = 120,
    parameter LED_ACTIVE_LOW = 0
)(
    input  wire       clk_50m,
    input  wire       rst_n,
    input  wire       sw_mode,
    input  wire       uart_rx,
    output wire       uart_tx,
    output wire [7:0] led
);
    // reset: asynchronous assertion, synchronous release
    reg [1:0] rst_ff;
    always @(posedge clk_50m or negedge rst_n)
        if (!rst_n) rst_ff <= 2'b00; else rst_ff <= {rst_ff[0], 1'b1};
    wire rstn = rst_ff[1];

    reg [1:0] mode_ff;
    always @(posedge clk_50m or negedge rstn)
        if (!rstn) mode_ff <= 2'b00; else mode_ff <= {mode_ff[0], sw_mode};

    // ---------------- UART RX and input FIFO ----------------
    wire       rx_valid, rx_frame_err;
    wire [7:0] rx_byte;
    uart_rx_ctrl #(.CLK_FREQ(CLK_FREQ), .BAUD_RATE(BAUD_RATE)) u_uart_rx (
        .clk(clk_50m), .rst_n(rstn), .rx_pin(uart_rx),
        .rx_valid(rx_valid), .rx_data(rx_byte), .rx_frame_err(rx_frame_err));

    wire       in_empty, in_ovf, in_valid, core_ready;
    wire [8:0] in_dout;
    reg        in_flight;                       // one word popped but not yet consumed
    wire       in_pop = core_ready && !in_empty && !in_valid && !in_flight;
    always @(posedge clk_50m or negedge rstn)
        if (!rstn) in_flight <= 1'b0; else in_flight <= in_valid;   // lets in_ready react to the word

    sync_fifo #(.WIDTH(9), .AW(10)) u_in_fifo (
        .clk(clk_50m), .rst_n(rstn), .wr_en(rx_valid), .din({rx_byte == 8'hFF, rx_byte}),
        .rd_en(in_pop), .dout(in_dout), .dout_valid(in_valid), .empty(in_empty), .full(), .overflow(in_ovf));

    // output mode is frozen for a whole frame
    reg mode_lat;
    always @(posedge clk_50m or negedge rstn)
        if (!rstn) mode_lat <= 1'b0; else if (in_valid && in_dout[8]) mode_lat <= mode_ff[1];

    // ---------------- core ----------------
    wire       core_valid, core_edge;
    wire [7:0] core_mag, threshold;
    sobel_otsu_core #(.IMG_WIDTH(IMG_WIDTH), .IMG_HEIGHT(IMG_HEIGHT)) u_core (
        .clk(clk_50m), .rst_n(rstn), .in_ready(core_ready),
        .in_sof(in_valid && in_dout[8]), .in_valid(in_valid && !in_dout[8]), .in_data(in_dout[7:0]),
        .out_valid(core_valid), .out_mag(core_mag), .out_edge(core_edge),
        .threshold(threshold), .frame_done());

    // ---------------- output FIFO and UART TX ----------------
    wire       out_empty, out_ovf, out_valid, tx_busy;
    wire [7:0] out_dout;
    sync_fifo #(.WIDTH(8), .AW(10)) u_out_fifo (
        .clk(clk_50m), .rst_n(rstn), .wr_en(core_valid), .din(mode_lat ? {8{core_edge}} : core_mag),
        .rd_en(!out_empty && !tx_busy && !out_valid), .dout(out_dout), .dout_valid(out_valid),
        .empty(out_empty), .full(), .overflow(out_ovf));
    uart_tx_ctrl #(.CLK_FREQ(CLK_FREQ), .BAUD_RATE(BAUD_RATE)) u_uart_tx (
        .clk(clk_50m), .rst_n(rstn), .tx_start(out_valid), .tx_data(out_dout),
        .tx_pin(uart_tx), .tx_busy(tx_busy));

    // sticky diagnostics for simulation / SignalTap: {RX framing, output overflow, input overflow}
    reg [2:0] err_flags;
    always @(posedge clk_50m or negedge rstn)
        if (!rstn) err_flags <= 3'b000; else err_flags <= err_flags | {rx_frame_err, out_ovf, in_ovf};

    assign led = LED_ACTIVE_LOW ? ~threshold : threshold;
endmodule
