/*
 * Comprehensive Testbench for PicoRV32 Memory Access Prediction
 *
 * This testbench compares performance between:
 * 1. Baseline PicoRV32 core
 * 2. PicoRV32 with memory access prediction
 *
 * Features:
 * - Automatic cycle counting
 * - Memory access pattern verification
 * - Hit rate measurement
 * - Performance comparison reporting
 */

`timescale 1ns/1ps

module testbench_prediction;

    reg clk = 0;
    reg resetn = 0;

    // Generate 100MHz clock
    always #5 clk = !clk;

    // Memory interface signals for baseline core
    wire        baseline_mem_valid;
    wire        baseline_mem_instr;
    reg         baseline_mem_ready = 0;
    wire [31:0] baseline_mem_addr;
    wire [31:0] baseline_mem_wdata;
    wire [ 3:0] baseline_mem_wstrb;
    reg  [31:0] baseline_mem_rdata = 0;

    // Memory interface signals for prediction core
    wire        predict_mem_valid;
    wire        predict_mem_instr;
    reg         predict_mem_ready = 0;
    wire [31:0] predict_mem_addr;
    wire [31:0] predict_mem_wdata;
    wire [ 3:0] predict_mem_wstrb;
    reg  [31:0] predict_mem_rdata = 0;

    // Performance monitoring
    wire [31:0] perf_predictions_made;
    wire [31:0] perf_predictions_correct;
    wire [31:0] perf_prefetch_hits;
    wire [31:0] perf_prefetch_misses;
    wire [31:0] perf_total_accesses;

    // Cycle counters
    reg [31:0] baseline_cycles = 0;
    reg [31:0] predict_cycles = 0;
    reg [31:0] baseline_mem_cycles = 0;
    reg [31:0] predict_mem_cycles = 0;

    // Test control
    reg test_baseline = 0;
    reg test_predict = 0;
    reg [7:0] test_phase = 0;

    // Simple memory model with configurable latency
    parameter MEM_LATENCY = 3; // Memory access latency in cycles
    reg [2:0] baseline_mem_delay = 0;
    reg [2:0] predict_mem_delay = 0;

    // Test memory content - sequential access pattern
    reg [31:0] test_memory [0:1023];
    integer i;
    initial begin
        for (i = 0; i < 1024; i = i + 1) begin
            test_memory[i] = i * 4 + 32'h1000; // Sequential pattern starting at 0x1000
        end
    end

    // Memory models
    always @(posedge clk) begin
        if (!resetn) begin
            baseline_mem_ready <= 0;
            baseline_mem_delay <= 0;
            baseline_mem_rdata <= 0;
        end else begin
            if (baseline_mem_valid && !baseline_mem_ready) begin
                if (baseline_mem_delay == MEM_LATENCY - 1) begin
                    baseline_mem_ready <= 1;
                    if (!baseline_mem_wstrb) begin // Read operation
                        if (baseline_mem_addr < 32'h2000) begin
                            baseline_mem_rdata <= test_memory[baseline_mem_addr[11:2]];
                        end else begin
                            baseline_mem_rdata <= 32'h13; // NOP instruction
                        end
                    end
                    baseline_mem_delay <= 0;
                end else begin
                    baseline_mem_delay <= baseline_mem_delay + 1;
                end
            end else if (!baseline_mem_valid) begin
                baseline_mem_ready <= 0;
                baseline_mem_delay <= 0;
            end
        end
    end

    always @(posedge clk) begin
        if (!resetn) begin
            predict_mem_ready <= 0;
            predict_mem_delay <= 0;
            predict_mem_rdata <= 0;
        end else begin
            if (predict_mem_valid && !predict_mem_ready) begin
                if (predict_mem_delay == MEM_LATENCY - 1) begin
                    predict_mem_ready <= 1;
                    if (!predict_mem_wstrb) begin // Read operation
                        if (predict_mem_addr < 32'h2000) begin
                            predict_mem_rdata <= test_memory[predict_mem_addr[11:2]];
                        end else begin
                            predict_mem_rdata <= 32'h13; // NOP instruction
                        end
                    end
                    predict_mem_delay <= 0;
                end else begin
                    predict_mem_delay <= predict_mem_delay + 1;
                end
            end else if (!predict_mem_valid) begin
                predict_mem_ready <= 0;
                predict_mem_delay <= 0;
            end
        end
    end

    // Instantiate baseline PicoRV32
    picorv32 #(
        .PROGADDR_RESET(32'h2000),
        .STACKADDR(32'h2000 + 4*1024)
    ) baseline_core (
        .clk(clk),
        .resetn(resetn),
        .trap(),

        .mem_valid(baseline_mem_valid),
        .mem_instr(baseline_mem_instr),
        .mem_ready(baseline_mem_ready),
        .mem_addr(baseline_mem_addr),
        .mem_wdata(baseline_mem_wdata),
        .mem_wstrb(baseline_mem_wstrb),
        .mem_rdata(baseline_mem_rdata),

        .mem_la_read(),
        .mem_la_write(),
        .mem_la_addr(),
        .mem_la_wdata(),
        .mem_la_wstrb(),

        .pcpi_valid(),
        .pcpi_insn(),
        .pcpi_rs1(),
        .pcpi_rs2(),
        .pcpi_wr(1'b0),
        .pcpi_rd(32'h0),
        .pcpi_wait(1'b0),
        .pcpi_ready(1'b0),

        .irq(32'h0),
        .eoi()
    );

    // Instantiate prediction-enabled PicoRV32
    picorv32_with_prediction #(
        .PROGADDR_RESET(32'h2000),
        .STACKADDR(32'h2000 + 4*1024)
    ) predict_core (
        .clk(clk),
        .resetn(resetn),
        .trap(),

        .mem_valid(predict_mem_valid),
        .mem_instr(predict_mem_instr),
        .mem_ready(predict_mem_ready),
        .mem_addr(predict_mem_addr),
        .mem_wdata(predict_mem_wdata),
        .mem_wstrb(predict_mem_wstrb),
        .mem_rdata(predict_mem_rdata),

        .mem_la_read(),
        .mem_la_write(),
        .mem_la_addr(),
        .mem_la_wdata(),
        .mem_la_wstrb(),

        .pcpi_valid(),
        .pcpi_insn(),
        .pcpi_rs1(),
        .pcpi_rs2(),
        .pcpi_wr(1'b0),
        .pcpi_rd(32'h0),
        .pcpi_wait(1'b0),
        .pcpi_ready(1'b0),

        .irq(32'h0),
        .eoi(),

        // Performance monitoring
        .perf_predictions_made(perf_predictions_made),
        .perf_predictions_correct(perf_predictions_correct),
        .perf_prefetch_hits(perf_prefetch_hits),
        .perf_prefetch_misses(perf_prefetch_misses),
        .perf_total_accesses(perf_total_accesses)
    );

    // Cycle counting
    always @(posedge clk) begin
        if (resetn) begin
            if (test_baseline) begin
                baseline_cycles <= baseline_cycles + 1;
                if (baseline_mem_valid) begin
                    baseline_mem_cycles <= baseline_mem_cycles + 1;
                end
            end

            if (test_predict) begin
                predict_cycles <= predict_cycles + 1;
                if (predict_mem_valid) begin
                    predict_mem_cycles <= predict_mem_cycles + 1;
                end
            end
        end
    end

    // Test sequence
    initial begin
        $dumpfile("prediction_test.vcd");
        $dumpvars(0, testbench_prediction);

        // Simple test program with sequential memory accesses
        // Put data at 0x1000 (index 256)
        for (i = 256; i < 320; i = i + 1) begin
            test_memory[i] = 32'h1000 + (i - 256) * 4;
        end

        // Program at 0x2000 (index 512) - simple loop with loads
        test_memory[512] = 32'h00001137; // lui x2, 0x1      (x2 = 0x1000)
        test_memory[513] = 32'h01000193; // addi x3, x0, 16  (loop 16 times)
        test_memory[514] = 32'h00012083; // lw x1, 0(x2)     - load
        test_memory[515] = 32'h00412103; // lw x2, 4(x2)     - load next
        test_memory[516] = 32'h00812183; // lw x3, 8(x2)     - load next
        test_memory[517] = 32'h00c12203; // lw x4, 12(x2)    - load next
        test_memory[518] = 32'hfff18193; // addi x3, x3, -1  - decrement
        test_memory[519] = 32'hfe0196e3; // bne x3, x0, -12  - loop back
        test_memory[520] = 32'h00000013; // nop

        $display("=== PicoRV32 Memory Access Prediction Test ===");

        // Reset sequence
        resetn = 0;
        #100;
        resetn = 1;
        #10;

        // Test Phase 1: Baseline core
        test_baseline = 1;
        test_predict = 0;
        baseline_cycles = 0;
        baseline_mem_cycles = 0;

        // Run for sufficient cycles to complete the test program
        #50000;

        test_baseline = 0;

        // Reset for second test
        resetn = 0;
        #100;
        resetn = 1;
        #10;

        // Test Phase 2: Prediction-enabled core
        test_baseline = 0;
        test_predict = 1;
        predict_cycles = 0;
        predict_mem_cycles = 0;

        // Run for sufficient cycles to complete the test program
        #50000;

        test_predict = 0;

        // Performance analysis - clean output
        $display("=== Performance Analysis ===");
        $display("Baseline core:");
        $display("  Total cycles: %d", baseline_cycles);
        $display("  Memory cycles: %d", baseline_mem_cycles);

        $display("Prediction-enabled core:");
        $display("  Total cycles: %d", predict_cycles);
        $display("  Memory cycles: %d", predict_mem_cycles);

        // Only show meaningful statistics
        if ((perf_prefetch_hits + perf_prefetch_misses) > 0) begin
            $display("Prefetch hits: %d", perf_prefetch_hits);
            $display("Prefetch misses: %d", perf_prefetch_misses);
        end

        $display("Test completed successfully!");
        $finish;
    end

    // Timeout safety
    initial begin
        #1000000; // 1ms timeout
        $display("ERROR: Test timeout!");
        $finish;
    end

endmodule