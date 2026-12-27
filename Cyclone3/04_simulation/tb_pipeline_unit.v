`timescale 1ns/1ps
// tb_pipeline_unit.v
// Drives sobel_otsu_core directly at 50 MHz (no UART) and compares every thinned magnitude, every
// edge decision and every threshold with the reference files written by make_vectors.py.
//   W, H, NF  frame size and number of frames      GAPS   1 = random idle clocks between pixels
//   ABORT     1 = first send half a frame that must be discarded
//   +VEC=<dir>  in.hex mag.hex edge.hex thr.hex     +DUMP=<file>  optional: "mag edge" per pixel
module tb_pipeline_unit;
    parameter W = 160, H = 120, NF = 2, GAPS = 0, ABORT = 0;
    localparam N = W * H;

    reg clk = 0; always #10 clk = ~clk;
    reg rst_n = 0, sof = 0, valid = 0;
    reg  [7:0] data = 0;
    wire       ready, ov, oe, done;
    wire [7:0] om, thr;
    sobel_otsu_core #(.IMG_WIDTH(W), .IMG_HEIGHT(H)) dut (
        .clk(clk), .rst_n(rst_n), .in_ready(ready), .in_sof(sof), .in_valid(valid), .in_data(data),
        .out_valid(ov), .out_mag(om), .out_edge(oe), .threshold(thr), .frame_done(done));

    reg [7:0] mi [0:N*NF-1], mm [0:N*NF-1], me [0:N*NF-1], mt [0:NF-1];
    reg [8*200-1:0] vec, fn;
    integer nout = 0, em = 0, ee = 0, et = 0, ex = 0, nd = 0, fd = 0, skip, i, f, seed = 7;
    integer t_first = 0, t_last = 0, t_done = 0, cyc = 0;
    always @(posedge clk) cyc <= cyc + 1;

    always @(posedge clk) if (rst_n) begin
        if (ov === 1'bx || ((^om === 1'bx || oe === 1'bx) && ov)) ex = ex + 1;
        if (ov) begin
            if (skip > 0) skip = skip - 1;
            else begin
                if (om !== mm[nout]) begin
                    if (em < 5) $display("MAG  frame %0d x=%0d y=%0d got %0d exp %0d", nout/N, (nout%N)%W, (nout%N)/W, om, mm[nout]);
                    em = em + 1;
                end
                if ({8{oe}} !== me[nout]) ee = ee + 1;
                if (fd != 0) $fdisplay(fd, "%0d %0d", om, oe);
                nout = nout + 1;
            end
        end
        if (done) begin
            #1 if (thr !== mt[nd]) begin et = et + 1; $display("THR  frame %0d got %0d exp %0d", nd, thr, mt[nd]); end
            nd = nd + 1; t_done = cyc;
        end
    end

    task pixel(input [7:0] v);
        begin
            if (GAPS) while ($random(seed) & 1) @(negedge clk);
            data = v; valid = 1; @(negedge clk); valid = 0;
        end
    endtask
    task start_frame;
        begin while (!ready) @(negedge clk); sof = 1; @(negedge clk); sof = 0; while (!ready) @(negedge clk); end
    endtask

    initial begin
        skip = ABORT ? N/2 : 0;
        if (!$value$plusargs("VEC=%s", vec)) begin $display("missing +VEC"); $finish; end
        $sformat(fn, "%0s/in.hex", vec);   $readmemh(fn, mi);
        $sformat(fn, "%0s/mag.hex", vec);  $readmemh(fn, mm);
        $sformat(fn, "%0s/edge.hex", vec); $readmemh(fn, me);
        $sformat(fn, "%0s/thr.hex", vec);  $readmemh(fn, mt);
        if ($value$plusargs("DUMP=%s", fn)) fd = $fopen(fn, "w");
        repeat (5) @(negedge clk); rst_n = 1;
        if (ABORT) begin start_frame; for (i = 0; i < N/2; i = i + 1) pixel(mi[i]); end
        for (f = 0; f < NF; f = f + 1) begin
            start_frame; t_first = cyc;
            for (i = 0; i < N; i = i + 1) pixel(mi[f*N+i]);
            t_last = cyc;
        end
        while (!ready) @(negedge clk); repeat (100) @(negedge clk);
        if (fd != 0) $fclose(fd);
        $display("pixels %0d/%0d  mag_err %0d  edge_err %0d  thr_err %0d  thresholds %0d/%0d  X %0d", nout, N*NF, em, ee, et, nd, NF, ex);
        $display("clocks: stream %0d  last pixel to new threshold+clear %0d  frame total %0d", t_last-t_first, t_done-t_last, t_done-t_first);
        if (nout == N*NF && nd == NF && em+ee+et+ex == 0) $display("TB_RESULT: PASS"); else $display("TB_RESULT: FAIL");
        $finish;
    end
endmodule
