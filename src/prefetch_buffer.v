/*
 * Prefetch Buffer for PicoRV32 Memory Access Prediction
 *
 * This module implements an 8-entry prefetch buffer with:
 * - Direct-mapped cache structure
 * - LRU replacement policy
 * - Hit detection logic
 * - Write-through policy for coherency
 */

module prefetch_buffer (
    input clk,
    input resetn,

    // CPU memory interface
    input cpu_mem_valid,
    input [31:0] cpu_mem_addr,
    input [3:0] cpu_mem_wstrb,
    input [31:0] cpu_mem_wdata,
    output reg cpu_mem_ready,
    output reg [31:0] cpu_mem_rdata,

    // External memory interface
    output reg ext_mem_valid,
    input ext_mem_ready,
    output reg [31:0] ext_mem_addr,
    output reg [3:0] ext_mem_wstrb,
    output reg [31:0] ext_mem_wdata,
    input [31:0] ext_mem_rdata,

    // Predictor interface
    input predict_valid,
    input [31:0] predict_addr1,
    input [31:0] predict_addr2,

    // Performance counters
    output reg [31:0] prefetch_hits,
    output reg [31:0] prefetch_misses,
    output reg [31:0] prefetch_requests
);

    // Buffer entry structure: [valid][tag][data]
    reg buffer_valid [0:7];
    reg [31:0] buffer_addr [0:7];
    reg [31:0] buffer_data [0:7];
    reg [2:0] buffer_lru [0:7]; // LRU counter for each entry

    // Buffer management
    wire [2:0] addr_index = cpu_mem_addr[4:2]; // Simple direct mapping
    wire [2:0] predict_index1 = predict_addr1[4:2];
    wire [2:0] predict_index2 = predict_addr2[4:2];

    // Hit detection
    wire buffer_hit = buffer_valid[addr_index] &&
                     (buffer_addr[addr_index] == {cpu_mem_addr[31:2], 2'b00});

    // State machine for handling requests
    reg [2:0] state;
    localparam IDLE = 3'b000;
    localparam CPU_READ_HIT = 3'b001;
    localparam CPU_READ_MISS = 3'b010;
    localparam CPU_WRITE = 3'b011;
    localparam PREFETCH1 = 3'b100;
    localparam PREFETCH2 = 3'b101;

    reg [31:0] pending_addr;
    reg [31:0] pending_wdata;
    reg [3:0] pending_wstrb;
    reg prefetch_in_progress;

    // LRU management
    always @(posedge clk) begin
        if (!resetn) begin
            buffer_lru[0] <= 0; buffer_lru[1] <= 1; buffer_lru[2] <= 2; buffer_lru[3] <= 3;
            buffer_lru[4] <= 4; buffer_lru[5] <= 5; buffer_lru[6] <= 6; buffer_lru[7] <= 7;
        end else if (cpu_mem_valid && cpu_mem_ready && !cpu_mem_wstrb[0] && !cpu_mem_wstrb[1] && !cpu_mem_wstrb[2] && !cpu_mem_wstrb[3]) begin
            // Update LRU on read hit
            if (buffer_hit) begin
                buffer_lru[addr_index] <= 3'b111; // Most recently used
                if (addr_index != 0 && buffer_lru[0] > 0) buffer_lru[0] <= buffer_lru[0] - 1;
                if (addr_index != 1 && buffer_lru[1] > 0) buffer_lru[1] <= buffer_lru[1] - 1;
                if (addr_index != 2 && buffer_lru[2] > 0) buffer_lru[2] <= buffer_lru[2] - 1;
                if (addr_index != 3 && buffer_lru[3] > 0) buffer_lru[3] <= buffer_lru[3] - 1;
                if (addr_index != 4 && buffer_lru[4] > 0) buffer_lru[4] <= buffer_lru[4] - 1;
                if (addr_index != 5 && buffer_lru[5] > 0) buffer_lru[5] <= buffer_lru[5] - 1;
                if (addr_index != 6 && buffer_lru[6] > 0) buffer_lru[6] <= buffer_lru[6] - 1;
                if (addr_index != 7 && buffer_lru[7] > 0) buffer_lru[7] <= buffer_lru[7] - 1;
            end
        end
    end

    // Find LRU entry for replacement
    reg [2:0] lru_entry;
    always @(*) begin
        lru_entry = 0;
        if (buffer_lru[0] == 0) lru_entry = 0;
        else if (buffer_lru[1] == 0) lru_entry = 1;
        else if (buffer_lru[2] == 0) lru_entry = 2;
        else if (buffer_lru[3] == 0) lru_entry = 3;
        else if (buffer_lru[4] == 0) lru_entry = 4;
        else if (buffer_lru[5] == 0) lru_entry = 5;
        else if (buffer_lru[6] == 0) lru_entry = 6;
        else if (buffer_lru[7] == 0) lru_entry = 7;
    end

    always @(posedge clk) begin
        if (!resetn) begin
            // Reset all buffer entries
            buffer_valid[0] <= 0; buffer_valid[1] <= 0; buffer_valid[2] <= 0; buffer_valid[3] <= 0;
            buffer_valid[4] <= 0; buffer_valid[5] <= 0; buffer_valid[6] <= 0; buffer_valid[7] <= 0;

            buffer_addr[0] <= 0; buffer_addr[1] <= 0; buffer_addr[2] <= 0; buffer_addr[3] <= 0;
            buffer_addr[4] <= 0; buffer_addr[5] <= 0; buffer_addr[6] <= 0; buffer_addr[7] <= 0;

            buffer_data[0] <= 0; buffer_data[1] <= 0; buffer_data[2] <= 0; buffer_data[3] <= 0;
            buffer_data[4] <= 0; buffer_data[5] <= 0; buffer_data[6] <= 0; buffer_data[7] <= 0;

            state <= IDLE;
            cpu_mem_ready <= 0;
            cpu_mem_rdata <= 0;
            ext_mem_valid <= 0;
            ext_mem_addr <= 0;
            ext_mem_wstrb <= 0;
            ext_mem_wdata <= 0;
            pending_addr <= 0;
            pending_wdata <= 0;
            pending_wstrb <= 0;
            prefetch_in_progress <= 0;

            prefetch_hits <= 0;
            prefetch_misses <= 0;
            prefetch_requests <= 0;
        end else begin
            case (state)
                IDLE: begin
                    cpu_mem_ready <= 0;
                    ext_mem_valid <= 0;

                    if (cpu_mem_valid) begin
                        if (|cpu_mem_wstrb) begin
                            // Write request - always go to external memory
                            state <= CPU_WRITE;
                            pending_addr <= cpu_mem_addr;
                            pending_wdata <= cpu_mem_wdata;
                            pending_wstrb <= cpu_mem_wstrb;
                            ext_mem_valid <= 1;
                            ext_mem_addr <= cpu_mem_addr;
                            ext_mem_wdata <= cpu_mem_wdata;
                            ext_mem_wstrb <= cpu_mem_wstrb;
                        end else if (buffer_hit) begin
                            // Read hit
                            state <= CPU_READ_HIT;
                            cpu_mem_rdata <= buffer_data[addr_index];
                            cpu_mem_ready <= 1;
                            prefetch_hits <= prefetch_hits + 1;
                        end else begin
                            // Read miss
                            state <= CPU_READ_MISS;
                            pending_addr <= {cpu_mem_addr[31:2], 2'b00};
                            ext_mem_valid <= 1;
                            ext_mem_addr <= {cpu_mem_addr[31:2], 2'b00};
                            ext_mem_wstrb <= 4'b0000;
                            prefetch_misses <= prefetch_misses + 1;
                        end
                    end else if (predict_valid && !prefetch_in_progress) begin
                        // Start prefetching predicted addresses
                        state <= PREFETCH1;
                        pending_addr <= {predict_addr1[31:2], 2'b00};
                        ext_mem_valid <= 1;
                        ext_mem_addr <= {predict_addr1[31:2], 2'b00};
                        ext_mem_wstrb <= 4'b0000;
                        prefetch_in_progress <= 1;
                        prefetch_requests <= prefetch_requests + 1;
                    end
                end

                CPU_READ_HIT: begin
                    cpu_mem_ready <= 0;
                    state <= IDLE;
                end

                CPU_READ_MISS: begin
                    if (ext_mem_ready) begin
                        // Store fetched data in buffer
                        buffer_valid[lru_entry] <= 1;
                        buffer_addr[lru_entry] <= pending_addr;
                        buffer_data[lru_entry] <= ext_mem_rdata;

                        cpu_mem_rdata <= ext_mem_rdata;
                        cpu_mem_ready <= 1;
                        ext_mem_valid <= 0;
                        state <= IDLE;
                    end
                end

                CPU_WRITE: begin
                    if (ext_mem_ready) begin
                        // Invalidate buffer entry if it exists (write-through)
                        if (buffer_valid[addr_index] &&
                            buffer_addr[addr_index] == {pending_addr[31:2], 2'b00}) begin
                            buffer_valid[addr_index] <= 0;
                        end

                        cpu_mem_ready <= 1;
                        ext_mem_valid <= 0;
                        state <= IDLE;
                    end
                end

                PREFETCH1: begin
                    if (ext_mem_ready) begin
                        // Check if this address is already in buffer
                        if (!(buffer_valid[predict_index1] &&
                              buffer_addr[predict_index1] == {predict_addr1[31:2], 2'b00})) begin
                            // Store prefetched data
                            buffer_valid[lru_entry] <= 1;
                            buffer_addr[lru_entry] <= {predict_addr1[31:2], 2'b00};
                            buffer_data[lru_entry] <= ext_mem_rdata;
                        end

                        // Move to prefetch second address
                        state <= PREFETCH2;
                        pending_addr <= {predict_addr2[31:2], 2'b00};
                        ext_mem_addr <= {predict_addr2[31:2], 2'b00};
                        // ext_mem_valid stays high
                    end
                end

                PREFETCH2: begin
                    if (ext_mem_ready) begin
                        // Check if this address is already in buffer
                        if (!(buffer_valid[predict_index2] &&
                              buffer_addr[predict_index2] == {predict_addr2[31:2], 2'b00})) begin
                            // Store prefetched data
                            buffer_valid[lru_entry] <= 1;
                            buffer_addr[lru_entry] <= {predict_addr2[31:2], 2'b00};
                            buffer_data[lru_entry] <= ext_mem_rdata;
                        end

                        ext_mem_valid <= 0;
                        prefetch_in_progress <= 0;
                        state <= IDLE;
                    end
                end

                default: state <= IDLE;
            endcase
        end
    end

endmodule