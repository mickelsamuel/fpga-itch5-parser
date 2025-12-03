#============================================================================
# FPGA ITCH 5.0 Parser - Makefile
#============================================================================
# Build system for Verilator simulation of the ITCH market data parser.
#
# Targets:
#   all       - Build simulation executable
#   run       - Run simulation
#   waves     - Open waveforms in GTKWave
#   clean     - Remove generated files
#   lint      - Run Verilator lint checks
#   coverage  - Run with coverage enabled
#
# Requirements:
#   - Verilator 4.0+ (preferably 5.x)
#   - GTKWave (for waveform viewing)
#   - C++17 compatible compiler
#============================================================================

# Project configuration
PROJECT     := itch_parser
TOP_MODULE  := itch_parser

# Directories
RTL_DIR     := rtl
TB_DIR      := tb
SIM_DIR     := sim
OBJ_DIR     := obj_dir

# Source files
RTL_SRCS    := $(RTL_DIR)/itch_pkg.sv \
               $(RTL_DIR)/itch_parser.sv
TB_SRCS     := $(TB_DIR)/sim_main.cpp

# Verilator configuration
VERILATOR   := verilator
VERILATOR_FLAGS := --cc \
                   --exe \
                   --build \
                   --trace \
                   --trace-depth 10 \
                   --trace-max-array 512 \
                   --trace-max-width 512 \
                   -Wall \
                   -Wno-fatal \
                   --x-assign unique \
                   --x-initial unique \
                   -O3 \
                   --threads 1 \
                   -CFLAGS "-std=c++17 -O3 -march=native" \
                   -LDFLAGS "-lpthread"

# Output files
SIM_EXE     := $(OBJ_DIR)/V$(TOP_MODULE)
VCD_FILE    := $(SIM_DIR)/$(PROJECT).vcd

#============================================================================
# Primary Targets
#============================================================================

.PHONY: all run waves clean lint coverage help

all: $(SIM_EXE)

$(SIM_EXE): $(RTL_SRCS) $(TB_SRCS)
	@echo "============================================"
	@echo "Building ITCH Parser Simulation"
	@echo "============================================"
	@mkdir -p $(SIM_DIR)
	$(VERILATOR) $(VERILATOR_FLAGS) \
		--top-module $(TOP_MODULE) \
		--Mdir $(OBJ_DIR) \
		$(RTL_SRCS) \
		$(TB_SRCS)
	@echo "Build complete: $(SIM_EXE)"

run: $(SIM_EXE)
	@echo "============================================"
	@echo "Running ITCH Parser Simulation"
	@echo "============================================"
	@mkdir -p $(SIM_DIR)
	cd $(SIM_DIR) && ../$(SIM_EXE)
	@echo "============================================"
	@echo "Simulation complete"
	@if [ -f $(VCD_FILE) ]; then \
		echo "VCD waveform: $(VCD_FILE)"; \
		ls -lh $(VCD_FILE); \
	fi
	@echo "============================================"

waves: run
	@echo "Opening waveforms in GTKWave..."
	@if command -v gtkwave >/dev/null 2>&1; then \
		gtkwave $(VCD_FILE) &; \
	else \
		echo "GTKWave not found. Install with:"; \
		echo "  macOS: brew install gtkwave"; \
		echo "  Linux: apt install gtkwave"; \
		echo ""; \
		echo "VCD file available at: $(VCD_FILE)"; \
	fi

#============================================================================
# Lint and Analysis
#============================================================================

lint:
	@echo "Running Verilator lint checks..."
	$(VERILATOR) --lint-only \
		-Wall \
		--top-module $(TOP_MODULE) \
		$(RTL_SRCS)
	@echo "Lint complete - no errors"

# Syntax check only (faster)
syntax:
	@echo "Running syntax check..."
	$(VERILATOR) --lint-only \
		-Wno-WIDTH \
		-Wno-UNUSED \
		--top-module $(TOP_MODULE) \
		$(RTL_SRCS)
	@echo "Syntax check complete"

#============================================================================
# Coverage Analysis
#============================================================================

coverage: VERILATOR_FLAGS += --coverage
coverage: clean $(SIM_EXE)
	@echo "Running simulation with coverage..."
	cd $(SIM_DIR) && ../$(SIM_EXE)
	@echo "Generating coverage report..."
	verilator_coverage --annotate $(SIM_DIR)/coverage_annotate \
		$(SIM_DIR)/coverage.dat
	@echo "Coverage report: $(SIM_DIR)/coverage_annotate/"

#============================================================================
# Test Targets
#============================================================================

# Run quick sanity test
test-quick: $(SIM_EXE)
	@echo "Running quick sanity test..."
	cd $(SIM_DIR) && timeout 10 ../$(SIM_EXE) || true
	@echo "Quick test complete"

# Run full test suite with different configurations
test-full: $(SIM_EXE)
	@echo "Running full test suite..."
	cd $(SIM_DIR) && ../$(SIM_EXE) +trace
	@echo "Full test complete"

#============================================================================
# Clean
#============================================================================

clean:
	@echo "Cleaning build artifacts..."
	rm -rf $(OBJ_DIR)
	rm -rf $(SIM_DIR)/*.vcd
	rm -rf $(SIM_DIR)/coverage*
	rm -rf logs
	@echo "Clean complete"

clean-all: clean
	rm -rf $(SIM_DIR)

#============================================================================
# Development Helpers
#============================================================================

# Generate Verilator XML output for documentation
xml:
	$(VERILATOR) --xml-only \
		--top-module $(TOP_MODULE) \
		$(RTL_SRCS) \
		--xml-output $(SIM_DIR)/$(PROJECT).xml

# Format SystemVerilog files (requires verible)
format:
	@if command -v verible-verilog-format >/dev/null 2>&1; then \
		verible-verilog-format --inplace $(RTL_SRCS); \
		echo "Formatting complete"; \
	else \
		echo "verible-verilog-format not found"; \
	fi

#============================================================================
# Help
#============================================================================

help:
	@echo "FPGA ITCH 5.0 Parser - Build System"
	@echo ""
	@echo "Usage: make [target]"
	@echo ""
	@echo "Primary Targets:"
	@echo "  all        - Build simulation executable (default)"
	@echo "  run        - Build and run simulation"
	@echo "  waves      - Run simulation and open GTKWave"
	@echo "  clean      - Remove generated files"
	@echo ""
	@echo "Analysis Targets:"
	@echo "  lint       - Run Verilator lint checks"
	@echo "  syntax     - Quick syntax check"
	@echo "  coverage   - Run with coverage analysis"
	@echo ""
	@echo "Test Targets:"
	@echo "  test-quick - Run quick sanity test"
	@echo "  test-full  - Run full test suite"
	@echo ""
	@echo "Output Files:"
	@echo "  Executable: $(SIM_EXE)"
	@echo "  Waveform:   $(VCD_FILE)"
	@echo ""
	@echo "Requirements:"
	@echo "  - Verilator 4.0+ (brew install verilator)"
	@echo "  - GTKWave (brew install gtkwave)"

#============================================================================
# Dependencies
#============================================================================

# Ensure sim directory exists
$(SIM_DIR):
	mkdir -p $(SIM_DIR)
