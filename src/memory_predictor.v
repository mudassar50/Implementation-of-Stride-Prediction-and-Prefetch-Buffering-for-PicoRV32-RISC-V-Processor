/*
 * Memory Access Stride Predictor for PicoRV32
 *
 * This module implements a PC-indexed stride predictor with:
 * - 16-entry prediction table
 * - Stride detection on consecutive accesses
 * - 2-bit saturating confidence counters
 * - Prediction of next 1-2 addresses ahead
 */

module memory_predictor (
    input clk,
    input resetn,

    // CPU interface
    input [31:0] pc,
    input [31:0] mem_addr,
    input mem_valid,
    input mem_ready,
    input mem_instr,

    // Prediction outputs
    output reg predict_valid,
    output reg [31:0] predict_addr1,
    output reg [31:0] predict_addr2,

    // Performance counters
    output reg [31:0] predictions_made,
    output reg [31:0] predictions_correct,
    output reg [31:0] total_accesses
);

    // Prediction table entry structure
    // [31:0] last_pc, [31:0] last_addr, [31:0] stride, [1:0] confidence
    reg [31:0] pred_table_pc [0:15];
    reg [31:0] pred_table_addr [0:15];
    reg [31:0] pred_table_stride [0:15];
    reg [1:0]  pred_table_conf [0:15];
    reg        pred_table_valid [0:15];

    // Hash function for PC indexing (simple hash)
    wire [3:0] pc_hash = pc[5:2] ^ pc[9:6];
    wire [3:0] mem_pc_hash = pc[5:2] ^ pc[9:6]; // For memory accesses

    // Current table entry
    wire [31:0] current_pc = pred_table_pc[mem_pc_hash];
    wire [31:0] current_addr = pred_table_addr[mem_pc_hash];
    wire [31:0] current_stride = pred_table_stride[mem_pc_hash];
    wire [1:0]  current_conf = pred_table_conf[mem_pc_hash];
    wire        current_valid = pred_table_valid[mem_pc_hash];

    // Stride calculation
    wire signed [32:0] addr_diff = mem_addr - current_addr;
    wire [31:0] new_stride = addr_diff[31:0];
    wire stride_match = (new_stride == current_stride) && (new_stride != 0) && current_valid;

    // Confidence update logic
    wire [1:0] new_conf = stride_match ?
                         (current_conf == 2'b11 ? 2'b11 : current_conf + 1) :
                         (current_conf == 2'b00 ? 2'b00 : current_conf - 1);

    // Prediction generation
    wire prediction_ready = current_valid && (current_conf >= 2'b10) && (current_stride != 0);

    reg mem_valid_r, mem_ready_r;
    reg [31:0] mem_addr_r, pc_r;

    always @(posedge clk) begin
        mem_valid_r <= mem_valid;
        mem_ready_r <= mem_ready;
        mem_addr_r <= mem_addr;
        pc_r <= pc;
    end

    // Memory access detection (completed transaction)
    wire mem_access_complete = mem_valid && mem_ready && !mem_instr;

    always @(posedge clk) begin
        if (!resetn) begin
            // Reset all prediction table entries
            pred_table_pc[0] <= 0; pred_table_pc[1] <= 0; pred_table_pc[2] <= 0; pred_table_pc[3] <= 0;
            pred_table_pc[4] <= 0; pred_table_pc[5] <= 0; pred_table_pc[6] <= 0; pred_table_pc[7] <= 0;
            pred_table_pc[8] <= 0; pred_table_pc[9] <= 0; pred_table_pc[10] <= 0; pred_table_pc[11] <= 0;
            pred_table_pc[12] <= 0; pred_table_pc[13] <= 0; pred_table_pc[14] <= 0; pred_table_pc[15] <= 0;

            pred_table_addr[0] <= 0; pred_table_addr[1] <= 0; pred_table_addr[2] <= 0; pred_table_addr[3] <= 0;
            pred_table_addr[4] <= 0; pred_table_addr[5] <= 0; pred_table_addr[6] <= 0; pred_table_addr[7] <= 0;
            pred_table_addr[8] <= 0; pred_table_addr[9] <= 0; pred_table_addr[10] <= 0; pred_table_addr[11] <= 0;
            pred_table_addr[12] <= 0; pred_table_addr[13] <= 0; pred_table_addr[14] <= 0; pred_table_addr[15] <= 0;

            pred_table_stride[0] <= 0; pred_table_stride[1] <= 0; pred_table_stride[2] <= 0; pred_table_stride[3] <= 0;
            pred_table_stride[4] <= 0; pred_table_stride[5] <= 0; pred_table_stride[6] <= 0; pred_table_stride[7] <= 0;
            pred_table_stride[8] <= 0; pred_table_stride[9] <= 0; pred_table_stride[10] <= 0; pred_table_stride[11] <= 0;
            pred_table_stride[12] <= 0; pred_table_stride[13] <= 0; pred_table_stride[14] <= 0; pred_table_stride[15] <= 0;

            pred_table_conf[0] <= 0; pred_table_conf[1] <= 0; pred_table_conf[2] <= 0; pred_table_conf[3] <= 0;
            pred_table_conf[4] <= 0; pred_table_conf[5] <= 0; pred_table_conf[6] <= 0; pred_table_conf[7] <= 0;
            pred_table_conf[8] <= 0; pred_table_conf[9] <= 0; pred_table_conf[10] <= 0; pred_table_conf[11] <= 0;
            pred_table_conf[12] <= 0; pred_table_conf[13] <= 0; pred_table_conf[14] <= 0; pred_table_conf[15] <= 0;

            pred_table_valid[0] <= 0; pred_table_valid[1] <= 0; pred_table_valid[2] <= 0; pred_table_valid[3] <= 0;
            pred_table_valid[4] <= 0; pred_table_valid[5] <= 0; pred_table_valid[6] <= 0; pred_table_valid[7] <= 0;
            pred_table_valid[8] <= 0; pred_table_valid[9] <= 0; pred_table_valid[10] <= 0; pred_table_valid[11] <= 0;
            pred_table_valid[12] <= 0; pred_table_valid[13] <= 0; pred_table_valid[14] <= 0; pred_table_valid[15] <= 0;

            predict_valid <= 0;
            predict_addr1 <= 0;
            predict_addr2 <= 0;
            predictions_made <= 0;
            predictions_correct <= 0;
            total_accesses <= 0;
        end else begin
            // Generate predictions on every cycle for the current PC
            if (prediction_ready && pc == current_pc) begin
                predict_valid <= 1;
                predict_addr1 <= current_addr + current_stride;
                predict_addr2 <= current_addr + (current_stride << 1);
                predictions_made <= predictions_made + 1;
            end else begin
                predict_valid <= 0;
                predict_addr1 <= 0;
                predict_addr2 <= 0;
            end

            // Update prediction table on completed memory access
            if (mem_access_complete) begin
                total_accesses <= total_accesses + 1;

                // Check if this matches a previous prediction
                if (predict_valid && (mem_addr == predict_addr1 || mem_addr == predict_addr2)) begin
                    predictions_correct <= predictions_correct + 1;
                end

                if (current_valid && (pc == current_pc)) begin
                    // Update existing entry
                    pred_table_addr[mem_pc_hash] <= mem_addr;
                    pred_table_stride[mem_pc_hash] <= new_stride;
                    pred_table_conf[mem_pc_hash] <= new_conf;
                end else begin
                    // Create new entry
                    pred_table_pc[mem_pc_hash] <= pc;
                    pred_table_addr[mem_pc_hash] <= mem_addr;
                    pred_table_stride[mem_pc_hash] <= 0; // No stride yet
                    pred_table_conf[mem_pc_hash] <= 2'b01; // Low confidence
                    pred_table_valid[mem_pc_hash] <= 1;
                end
            end
        end
    end

endmodule