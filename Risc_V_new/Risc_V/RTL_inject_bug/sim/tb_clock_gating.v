`timescale 1ns / 1ps

// Structural clock test. Forcing the mask exercises the clock network without
// needing a boot image; software/CSR mode selection needs a separate boot test.
module tb_clock_gating;
    reg clk = 1'b0;
    reg rst = 1'b1;
    always #5 clk = ~clk;

    integer edge_count [0:3];
    integer base [0:3];
    integer i;

    quad_core_soc_ahb dut (
        .clk(clk), .rst(rst),
        .Mmu_Flush(1'b0), .Cache_Flush(1'b0),
        .mem_rdata(32'b0), .mem_rline(256'b0),
        .mem_valid(1'b0), .mem_error(1'b0)
    );

    always @(posedge dut.core_gated_clk[0]) edge_count[0] = edge_count[0] + 1;
    always @(posedge dut.core_gated_clk[1]) edge_count[1] = edge_count[1] + 1;
    always @(posedge dut.core_gated_clk[2]) edge_count[2] = edge_count[2] + 1;
    always @(posedge dut.core_gated_clk[3]) edge_count[3] = edge_count[3] + 1;

    initial begin
        for (i = 0; i < 4; i = i + 1) edge_count[i] = 0;
        // UNISIM glbl holds GSR for the first 100 ns.
        repeat (16) @(negedge clk);
        for (i = 0; i < 4; i = i + 1)
            if (edge_count[i] == 0) $fatal(1, "hart %0d had no reset clock", i);

        rst = 1'b0;
        repeat (4) @(negedge clk);
        for (i = 0; i < 4; i = i + 1) base[i] = edge_count[i];
        repeat (5) @(negedge clk);
        if (edge_count[0] <= base[0]) $fatal(1, "hart 0 should run after reset");
        for (i = 1; i < 4; i = i + 1)
            if (edge_count[i] != base[i]) $fatal(1, "inactive hart %0d clock toggled", i);

        force dut.core_mode_mask = 4'b0110;
        repeat (4) @(negedge clk);
        for (i = 0; i < 4; i = i + 1) base[i] = edge_count[i];
        repeat (5) @(negedge clk);
        if (edge_count[0] != base[0]) $fatal(1, "parked hart 0 pipeline clock toggled");
        if (edge_count[1] <= base[1] || edge_count[2] <= base[2])
            $fatal(1, "selected hart clock did not toggle");
        if (edge_count[3] != base[3]) $fatal(1, "inactive hart 3 clock toggled");
        if (dut.core0.clk !== clk) $fatal(1, "hart 0 cache clock stopped");
        $display("PASS: reset clocks, single-core default, selected harts, parked hart 0");
        $finish;
    end
endmodule
