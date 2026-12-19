`timescale 1ns / 1ps

// Read-only SoC workload. Only the external memory and a barrier register
// are modeled. All four harts boot through the normal clock gates and CSR.
module tb_cache_accounting;
    reg clk = 0;
    reg rst = 1;
    always #5 clk = ~clk;

    wire [31:0] result [0:3];
    wire [31:0] addr;
    wire req, wr, burst;
    reg valid = 0;
    reg [255:0] line = 0;
    reg [31:0] word_data = 0;
    reg [3:0] readers = 0;
    localparam [31:0] SHARED = 32'h8000, VALUE = 32'h1234_abcd;
    localparam [31:0] NOP = 32'h0000_0013, PARK = 32'h0000_006f;
    localparam [31:0] BARRIER_ADDR = 32'hc000_0000;

    quad_core_soc_ahb #(
        .RESET_ADDR0(32'h1000), .RESET_ADDR1(32'h2000),
        .RESET_ADDR2(32'h3000), .RESET_ADDR3(32'h4000),
        .MEM_BURST_ENABLE(1)
    ) dut (
        .clk(clk), .rst(rst), .Mmu_Flush(1'b0), .Cache_Flush(1'b0),
        .Cache_Flush_Busy(), .Cache_Flush_Done(), .Cache_Flush_Error(),
        .ResultW0(result[0]), .ResultW1(result[1]),
        .ResultW2(result[2]), .ResultW3(result[3]),
        .Fetch_PageFault0(), .Fetch_PageFault1(), .Fetch_PageFault2(), .Fetch_PageFault3(),
        .Data_PageFault0(), .Data_PageFault1(), .Data_PageFault2(), .Data_PageFault3(),
        .mem_req_valid(req), .mem_we(wr), .mem_addr(addr), .mem_req_burst(burst),
        .mem_wdata(), .mem_wstrb(), .mem_wline(), .mem_rline(line),
        .mem_rdata(word_data), .mem_valid(valid), .mem_error(1'b0)
    );

    function [31:0] jump;
        input [20:0] offset;
        begin
            jump = {offset[20], offset[10:1], offset[11], offset[19:12], 5'd0, 7'b1101111};
        end
    endfunction

    // The four conflict fills are instruction fetches. This leaves the
    // private data caches undisturbed until the inclusive L2 replacement.
    function [255:0] read_line;
        input [31:0] base;
        begin
            read_line = {8{NOP}};
            case (base)
                32'h1000: begin
                    read_line[0*32 +: 32] = 32'h7c07_d073; // csrwi 0x7c0, 15
                    read_line[1*32 +: 32] = 32'h0000_80b7; // lui x1, 8
                    read_line[2*32 +: 32] = 32'h0000_a103; // lw x2, 0(x1)
                    read_line[3*32 +: 32] = 32'hc000_01b7; // lui x3, 0xc0000
                    read_line[4*32 +: 32] = 32'h0001_a203; // lw x4, 0(x3)
                    read_line[5*32 +: 32] = NOP;
                    read_line[6*32 +: 32] = 32'hfe02_0ce3; // beq x4, x0, -8
                    read_line[7*32 +: 32] = jump(21'h28000 - 21'h101c);
                end
                32'h2000, 32'h3000, 32'h4000:
                    read_line[95:0] = {PARK, 32'h0000_a103, 32'h0000_80b7};
                SHARED: read_line[31:0] = VALUE;
                32'h28000, 32'h48000, 32'h68000:
                    read_line[31:0] = jump(21'h20000);
                32'h88000: read_line[63:0] = {PARK, 32'h5a50_0293}; // li x5, 0x5a5
            endcase
        end
    endfunction

    always @(posedge clk) begin
        valid <= !rst && req;
        if (!rst && req) begin
            if (wr) $fatal(1, "Unexpected write to %h", addr);
            if (burst)
                line <= read_line(addr);
            else if (addr == BARRIER_ADDR)
                word_data <= {31'd0, &readers};
            else
                $fatal(1, "Unexpected MMIO read at %h", addr);
        end
    end

    integer hart;
    integer observed = 0;
    reg saw_eviction = 0;
    reg checked_reads = 0;
    wire [3:0] probes = {dut.dsnoop_valid[3], dut.dsnoop_valid[2],
                         dut.dsnoop_valid[1], dut.dsnoop_valid[0]};

    // Count each physical request at the L1 interface independently of the
    // controller's directory, FSM and performance counters.
    always @(negedge clk) begin
        if (!rst) begin
            if (dut.cache_protocol_error !== 1'b0 || ^probes === 1'bx)
                $fatal(1, "Invalid coherence traffic");
            for (hart = 0; hart < 4; hart = hart + 1) begin
                if (result[hart] == VALUE) readers[hart] = 1'b1;
                if (probes[hart]) begin
                    if (dut.dsnoop_addr[hart] !== SHARED)
                        $fatal(1, "Unexpected probe address");
                    observed = observed + 1;
                end
            end
            if (&readers && !checked_reads) begin
                if (observed != 6 || dut.cache_perf_snoop_requests !== observed)
                    $fatal(1, "Unexpected reader phase: observed=%0d reported=%0d",
                           observed, dut.cache_perf_snoop_requests);
                checked_reads = 1;
                $display("READERS_OK observed=%0d reported=%0d", observed, dut.cache_perf_snoop_requests);
            end
            if (&probes) saw_eviction = 1;
            if (result[0] == 32'h5a5) begin
                if (!checked_reads || !saw_eviction || observed != 10)
                    $fatal(1, "Required traffic missing: observed=%0d", observed);
                $display("WORKLOAD_OK readers=%b observed=%0d reported=%0d",
                         readers, observed, dut.cache_perf_snoop_requests);
                if (dut.cache_perf_snoop_requests !== observed)
                    $fatal(1, "SNOOP_COUNT_MISMATCH");
                $display("CACHE_ACCOUNTING_PASS");
                $finish;
            end
        end
    end

    initial begin
        repeat (20) @(negedge clk); // Allow UNISIM global reset to expire.
        #1 rst = 0;
        repeat (30000) @(negedge clk);
        $fatal(1, "Timeout: mask=%b readers=%b observed=%0d pc0=%h",
               dut.core_mode_mask, readers, observed, dut.core0.PCF);
    end
endmodule
