# Makefile for PicoRV32 Memory Access Prediction
# Provides targets for compilation, simulation, and testing

# Tool configuration
IVERILOG = iverilog
VVP = vvp
GTKWAVE = gtkwave

# Directories
SRC_DIR = src
TEST_DIR = tests
RESULTS_DIR = results

# Source files
SOURCES = $(SRC_DIR)/picorv32.v \
          $(SRC_DIR)/memory_predictor.v \
          $(SRC_DIR)/prefetch_buffer.v \
          $(SRC_DIR)/picorv32_with_prediction.v

TESTBENCH = $(TEST_DIR)/testbench_prediction.v

# Output files
TEST_OUT = $(RESULTS_DIR)/prediction_test.out
VCD_FILE = $(RESULTS_DIR)/prediction_test.vcd
LOG_FILE = $(RESULTS_DIR)/simulation.log

# Default target
all: test

# Create results directory
$(RESULTS_DIR):
	mkdir -p $(RESULTS_DIR)

# Compile testbench
$(TEST_OUT): $(SOURCES) $(TESTBENCH) | $(RESULTS_DIR)
	$(IVERILOG) -o $@ $(SOURCES) $(TESTBENCH)

# Run simulation
simulate: $(TEST_OUT)
	cd $(RESULTS_DIR) && ./prediction_test.out > simulation.log 2>&1

# Run complete test suite
test:
	@./test.sh

# View waveforms
view: $(VCD_FILE)
	$(GTKWAVE) $(VCD_FILE)

# Clean generated files
clean:
	rm -rf $(RESULTS_DIR)
	rm -f *.out *.vcd *.log

# Help target
help:
	@echo "Available targets:"
	@echo "  all       - Run complete test (default)"
	@echo "  test      - Run simulation and generate results"
	@echo "  simulate  - Run simulation only"
	@echo "  view      - Open waveform viewer (requires GTKWave)"
	@echo "  clean     - Remove generated files"
	@echo "  help      - Show this help message"

.PHONY: all test simulate view clean help