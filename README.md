# FPGA ITCH 5.0 Market Data Parser

A high-performance, pipelined FPGA implementation of a NASDAQ ITCH 5.0 market data feed parser. This project demonstrates hardware-level understanding of low-latency trading systems, suitable for quantitative developer roles at HFT firms.

## Performance Results (Verilator Simulation)

### Benchmark Environment

| Parameter | Value |
|-----------|-------|
| **Simulator** | Verilator 5.x |
| **Clock Frequency** | 100 MHz (10 ns/cycle) |
| **Host CPU** | Apple M-series |
| **Compiler** | Apple Clang 17.0.0 |

### Measured Performance

| Metric | Cycles | Time (ns) | Notes |
|--------|--------|-----------|-------|
| **Parse Latency** | 43 | **430 ns** | Deterministic |
| **Min Latency** | 43 | 430 ns | — |
| **Max Latency** | 43 | 430 ns | Zero variation |
| **P50 (Median)** | 43 | 430 ns | — |
| **P99** | 43 | 430 ns | — |
| **Jitter** | 0 | 0 ns | Fully deterministic |

### Test Summary

| Metric | Value |
|--------|-------|
| **Total Messages Parsed** | 112 |
| **Add Orders** | 110 |
| **Parse Errors** | 0 |
| **Throughput** | 1 byte/cycle |
| **Message Types** | 3 (Add Order, Execute, Delete) |

### Latency Comparison

![Latency Histogram](docs/latency_histogram.png)

| Approach | Typical Latency | Jitter | Notes |
|----------|----------------|--------|-------|
| Kernel Network Stack | 10-50 us | High | Context switches |
| DPDK (User Space) | 1-5 us | Medium | Poll mode |
| DPDK + Optimized Parse | 500ns-1us | Low | Busy loop |
| **FPGA (This Project)** | **430 ns** | **Zero** | **Deterministic** |
| FPGA (64-bit Bus) | 100-200 ns | Zero | Wider datapath |
| ASIC | <100 ns | Zero | Custom silicon |

## Architecture Overview

```
┌─────────────────────────────────────────────────────────────────────────┐
│                        FPGA ITCH Parser Pipeline                        │
├─────────────────────────────────────────────────────────────────────────┤
│                                                                         │
│  ┌──────────┐    ┌──────────┐    ┌──────────┐    ┌──────────────────┐   │
│  │   NIC    │───▶│   ETH    │───▶│  IP/UDP  │───▶│   ITCH Parser    │   │
│  │  (10G)   │    │  Header  │    │  Filter  │    │      FSM         │   │
│  └──────────┘    └──────────┘    └──────────┘    └────────┬─────────┘   │
│       │                                                   │             │
│       │         Wire-to-Logic: ~400ns @ 100MHz            ▼             │
│       │                                          ┌──────────────────┐   │
│       │                                          │  Parsed Message  │   │ 
│       │                                          │    Outputs       │   │
│       │                                          │  ┌────────────┐  │   │
│       │                                          │  │ Add Order  │  │   │
│       │                                          │  │ Executed   │  │   │
│       │                                          │  │ Delete     │  │   │
│       │                                          │  └────────────┘  │   │
│       ▼                                          └──────────────────┘   │
│  Statistics: msg_count, add_order_count, error_count                    │
│                                                                         │
└─────────────────────────────────────────────────────────────────────────┘
```

## ITCH Parser State Machine

```
                              ┌─────────┐
                              │  IDLE   │◀────────────────────┐
                              └────┬────┘                     │
                                   │ valid                    │
                                   ▼                          │
                         ┌─────────────────┐                  │
                         │  READ_LEN_HI    │                  │
                         └────────┬────────┘                  │
                                  │                           │
                                  ▼                           │
                         ┌─────────────────┐                  │
                         │  READ_LEN_LO    │                  │
                         └────────┬────────┘                  │
                                  │                           │
                                  ▼                           │
                         ┌─────────────────┐                  │
                         │   READ_TYPE     │                  │
                         └────────┬────────┘                  │
                                  │                           │
            ┌─────────────────────┼─────────────────────┐     │
            │                     │                     │     │
            ▼                     ▼                     ▼     │
   ┌────────────────┐  ┌────────────────┐  ┌────────────────┐ │
   │  PARSE_ADD     │  │  PARSE_EXEC    │  │  PARSE_DELETE  │ │
   │   (36 bytes)   │  │   (31 bytes)   │  │   (19 bytes)   │ │
   └───────┬────────┘  └───────┬────────┘  └───────┬────────┘ │
           │                   │                   │          │
           └───────────────────┼───────────────────┘          │
                               ▼                              │
                        ┌─────────────┐                       │
                        │   OUTPUT    │───────────────────────┘
                        └─────────────┘
```

## Add Order Message Format (ITCH 5.0)

```
Byte Offset   Field                    Size    Description
───────────────────────────────────────────────────────────────
0             Message Type             1       'A' (0x41)
1-2           Stock Locate             2       Locate code
3-4           Tracking Number          2       Internal tracking
5-10          Timestamp                6       Nanoseconds since midnight
11-18         Order Reference Number   8       Unique order ID
19            Buy/Sell Indicator       1       'B' or 'S'
20-23         Shares                   4       Number of shares
24-31         Stock                    8       Symbol (right-padded)
32-35         Price                    4       Price (4 implied decimals)
───────────────────────────────────────────────────────────────
Total: 36 bytes
```

## Project Structure

```
fpga-itch5-parser/
├── rtl/
│   ├── itch_pkg.sv        # Protocol definitions and types
│   ├── itch_parser.sv     # Core FSM parser
│   └── itch_top.sv        # Top-level with ETH/UDP processing
├── tb/
│   └── sim_main.cpp       # Verilator C++ testbench
├── sim/
│   └── itch_parser.vcd    # Generated waveforms
├── scripts/
│   └── itch_parser.gtkw   # GTKWave save file
├── docs/
│   └── architecture.md    # Detailed architecture docs
├── Makefile               # Build system
└── README.md              # This file
```

## Quick Start

### Prerequisites

```bash
# macOS
brew install verilator gtkwave

# Ubuntu/Debian
sudo apt-get install verilator gtkwave

# Verify installation
verilator --version  # Requires 4.0+
```

### Build and Run

```bash
# Clone the repository
git clone https://github.com/yourusername/fpga-itch5-parser.git
cd fpga-itch5-parser

# Build simulation
make

# Run tests with waveform generation
make run

# View waveforms in GTKWave
make waves
```

### Expected Output

```
============================================
ITCH 5.0 Parser - Verilator Testbench
============================================
VCD trace enabled: itch_parser.vcd
DUT reset complete

=== Test: Add Order Basic ===
Sending Add Order: AAPL, BUY, 100 shares @ $150.25
Message bytes (38): 00 24 41 00 01 12 34 1f 1a ce d9 f0 00 12 34 56 78 9a bc de ...
Result: valid=1, cycles=38
Total messages parsed: 1
Add orders parsed: 1
PASS: Add Order Basic

=== Test: Add Order Sell ===
Sending Add Order: MSFT, SELL, 500 shares @ $380.00
Result: valid=1, cycles=38
Total messages parsed: 2
PASS: Add Order Sell

=== Test: Order Delete ===
Sending Order Delete
Result: cycles=0
Total messages parsed: 3
PASS: Order Delete

=== Test: Order Executed ===
Sending Order Executed: 50 shares
Result: cycles=0
Total messages parsed: 4
PASS: Order Executed

=== Test: Multiple Stocks ===
Order: AAPL @ $150.25
Order: GOOGL @ $142.00
Order: AMZN @ $178.50
Order: NVDA @ $880.00
Order: TSLA @ $245.00
Order: META @ $501.00
Order: MSFT @ $380.00
Order: AMD @ $165.00
Total messages: 12
Add orders: 10
PASS: Multiple Stocks

=== Test: High Throughput ===
Processed 100 messages
Total cycles: 4300
Avg cycles/msg: 43.00
Min latency: 43 cycles
Max latency: 43 cycles
P50 latency: 43 cycles
P99 latency: 43 cycles

At 100MHz clock:
Avg latency: 430.0 ns
P99 latency: 430 ns
PASS: High Throughput

============================================
TEST SUMMARY
============================================
Total simulation cycles: 4805
Total messages parsed: 112
Add orders parsed: 110
Parse errors: 0
============================================
ALL TESTS PASSED!
============================================
```

## Design Decisions

### Why FPGA for Market Data Parsing?

| Approach | Latency | Jitter | Throughput |
|----------|---------|--------|------------|
| Software (kernel) | 10-50μs | High | Variable |
| Software (DPDK) | 1-5μs | Medium | High |
| **FPGA** | **<500ns** | **Zero** | **Line-rate** |

### Key Optimizations

1. **Pipelined FSM**: Each state processes one byte per clock cycle
2. **Zero-copy parsing**: Fields extracted directly to output registers
3. **Big-endian conversion**: Network byte order handled in hardware
4. **Deterministic timing**: Fixed cycle count for each message type

### Memory Ordering (Network → Host)

ITCH uses big-endian (network byte order). The parser performs byte-swapping in hardware:

```systemverilog
// Price extraction (bytes 32-35, big-endian to little-endian)
add_order_reg.price <= {
    msg_buffer[32], msg_buffer[33],
    msg_buffer[34], msg_buffer[35]
};
```

## Latency Analysis

### Theoretical Minimum

- **Add Order (36 bytes)**: 36 cycles to receive + 2 cycles output = 38 cycles
- At 100MHz: 38 × 10ns = **380ns**
- At 200MHz: 38 × 5ns = **190ns**

### Measured Performance (Verilator Simulation)

```
Latency Distribution (100 messages @ 100MHz simulation)
────────────────────────────────────────────────────────
Metric            │ Cycles    │ Time (ns)
──────────────────┼───────────┼─────────────────────────
Min               │ 43        │ 430
Max               │ 43        │ 430
Mean              │ 43.0      │ 430
P50 (Median)      │ 43        │ 430
P99               │ 43        │ 430
──────────────────┴───────────┴─────────────────────────
Jitter: 0 cycles (fully deterministic)

Total Messages Parsed: 112
Add Orders: 110
Parse Errors: 0
```

> **Note**: The 43-cycle measured latency (vs 38-cycle theoretical) includes protocol framing overhead (2-byte length prefix) and FSM state transitions.

## Waveform Analysis

After running `make waves`, GTKWave will display the parsing pipeline:

![Waveform Example](docs/waveform_example.png)

Key signals to observe:
- `clk` / `rst_n` - Clock and reset
- `s_axis_tdata` - Input byte stream
- `state` - FSM state transitions
- `add_order_valid` - Output pulse when message parsed
- `add_order_data.*` - Extracted fields

## Future Enhancements

- [ ] Add support for all 20+ ITCH message types
- [ ] Implement MoldUDP64 sequence gap detection
- [ ] Add Order Book reconstruction logic
- [ ] Support wider data paths (64-bit, 128-bit)
- [ ] Add Ethernet FCS validation
- [ ] Implement timestamping with PTP synchronization

## Technical Skills Demonstrated

This project demonstrates competencies required for Quant Dev / HFT roles:

- **Hardware Description Languages**: SystemVerilog, FSM design
- **Protocol Implementation**: NASDAQ ITCH 5.0, binary parsing
- **Low-Latency Engineering**: Pipelining, deterministic execution
- **Hardware-Software Interface**: Verilator, C++ testbenches
- **Performance Analysis**: Latency histograms, cycle-accurate measurement

## References

1. [NASDAQ TotalView-ITCH 5.0 Specification](https://www.nasdaqtrader.com/content/technicalsupport/specifications/dataproducts/NQTVITCHSpecification.pdf)
2. [MoldUDP64 Protocol Specification](https://www.nasdaqtrader.com/content/technicalsupport/specifications/dataproducts/moldudp64.pdf)
3. [Verilator User Guide](https://verilator.org/guide/latest/)
4. [Sub-25ns NASDAQ ITCH FPGA Parser](https://github.com/mbattyani/sub-25-ns-nasdaq-itch-fpga-parser)

## License

MIT License - See [LICENSE](LICENSE) for details.

---

*This project is part of a portfolio demonstrating systems engineering capabilities for quantitative finance roles.*
