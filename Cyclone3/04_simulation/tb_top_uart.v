`timescale 1ns/1ps
// tb_top_uart.v
// End-to-end test at the UART pins of top_cyclone3_sobel_otsu. The host waits for the returned
// frame before it sends the next one, as the Python host does.
module tb_top_uart;
    parameter W = 16, H = 12, NF = 2, BAUD = 5000000, MODE = 1, ABORT = 0;
    localparam N = W * H;
    localparam real BIT = 1.0e9 / BAUD;
    reg clk = 0; always #10 clk = ~clk;
    reg rst_n = 0, rx = 1; wire tx; wire [7:0] led;
    top_cyclone3_sobel_otsu #(.BAUD_RATE(BAUD), .IMG_WIDTH(W), .IMG_HEIGHT(H)) dut (
        .clk_50m(clk), .rst_n(rst_n), .sw_mode(MODE[0]), .uart_rx(rx), .uart_tx(tx), .led(led));

    reg [7:0] mi [0:N*NF-1], me [0:N*NF-1], mt [0:NF-1];
    reg [8*200-1:0] vec, fn, dump;
    integer fd = 0;
    integer got = 0, err = 0, terr = 0, skip, i, f, k;
    reg [7:0] b;
    initial forever begin
        @(negedge tx); #(BIT*1.5);
        for (k = 0; k < 8; k = k + 1) begin b[k] = tx; #(BIT); end
        if (tx !== 1'b1) err = err + 1;
        if (skip > 0) skip = skip - 1;
        else begin
            if (b !== me[got]) err = err + 1;
            if (fd) $fwrite(fd, "%02x\n", b);
            got = got + 1;
        end
    end
    task send(input [7:0] v);
        integer j;
        begin rx = 0; #(BIT); for (j = 0; j < 8; j = j + 1) begin rx = v[j]; #(BIT); end rx = 1; #(BIT); end
    endtask
    initial begin
        skip = ABORT ? N/2 : 0;
        if (!$value$plusargs("VEC=%s", vec)) $finish;
        if ($value$plusargs("DUMP=%s", dump)) fd = $fopen(dump, "w");
        $sformat(fn, "%0s/in.hex", vec); $readmemh(fn, mi);
        if (MODE) $sformat(fn, "%0s/edge.hex", vec); else $sformat(fn, "%0s/mag.hex", vec);
        $readmemh(fn, me);
        $sformat(fn, "%0s/thr.hex", vec); $readmemh(fn, mt);
        #200 rst_n = 1; #10000;
        if (ABORT) begin send(8'hFF); for (i = 0; i < N/2; i = i + 1) send(mi[i]); end
        for (f = 0; f < NF; f = f + 1) begin
            send(8'hFF);
            for (i = 0; i < N; i = i + 1) send(mi[f*N+i]);
            wait (got == (f+1)*N); #(BIT*2); #450000;           // sweep of at most 0.447 ms
            if (led !== mt[f]) terr = terr + 1;
        end
        $display("bytes %0d/%0d  errors %0d  led errors %0d  flags %b", got, N*NF, err, terr, dut.err_flags);
        if (fd) $fclose(fd);
        if (got == N*NF && err + terr == 0 && dut.err_flags == 0) $display("TB_RESULT: PASS"); else $display("TB_RESULT: FAIL");
        $finish;
    end
    initial begin #2000000000; $display("timeout"); $finish; end
endmodule
