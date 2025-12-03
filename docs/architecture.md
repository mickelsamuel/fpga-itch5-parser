# FPGA ITCH Parser - Detailed Architecture

## Table of Contents

1. [Overview](#overview)
2. [Design Philosophy](#design-philosophy)
3. [Module Hierarchy](#module-hierarchy)
4. [Parser FSM Deep Dive](#parser-fsm-deep-dive)
5. [Timing Analysis](#timing-analysis)
6. [Resource Utilization](#resource-utilization)
7. [Integration Guide](#integration-guide)

---

## Overview

This document provides a detailed technical description of the FPGA-based ITCH 5.0 market data parser. The design prioritizes:

- **Deterministic latency**: Every message type has a fixed processing time
- **Line-rate throughput**: Processes one byte per clock cycle
- **Zero jitter**: No variable delays in the critical path
- **Minimal resource usage**: Efficient FSM-based design

## Design Philosophy

### Why Hardware Parsing?

In high-frequency trading, the "first mover advantage" is measured in nanoseconds. Software-based parsing, even with kernel bypass (DPDK), introduces several sources of latency:

```
Software Path (Best Case):
  NIC → PCIe → CPU Cache → Parse → Output
  ~200ns  ~100ns   ~50ns    ~200ns  ~50ns = ~600ns total

FPGA Path:
  NIC → FPGA Logic → Output
  ~50ns    ~350ns    ~50ns = ~450ns total (30% faster)
```

More critically, the FPGA path has **zero jitter** - the latency is identical for every message, whereas software latency varies based on:
- CPU cache state
- Context switches
- Memory allocation
- Branch mispredictions

### Pipelining Strategy

The parser uses a **byte-serial** architecture rather than a wide (64-bit or 128-bit) parallel approach:

**Pros of byte-serial:**
- Simpler FSM logic
- Lower resource usage
- Easier to verify
- Works with any MAC interface

**Cons:**
- Higher cycle count per message
- ~40 cycles for Add Order vs. ~5 cycles with 64-bit bus

For 10GbE networks at typical market data rates, byte-serial provides sufficient throughput. For 40GbE/100GbE or collocated systems, a wider architecture would be preferred.

---

## Module Hierarchy

```
itch_top
├── Packet FSM (ETH/IP/UDP filtering)
│   ├── Ethernet header parser
│   ├── IPv4 header parser
│   └── UDP port filter
│
└── itch_parser
    ├── Message length decoder
    ├── Message type dispatcher
    ├── Add Order parser
    ├── Order Executed parser
    ├── Order Delete parser
    └── Statistics counters
```

### Interface Signals

#### Input Interface (AXI-Stream style)

```systemverilog
input  logic [7:0]  s_axis_tdata,   // Byte data
input  logic        s_axis_tvalid,  // Data valid
output logic        s_axis_tready   // Parser ready
```

#### Output Interface (Structured)

```systemverilog
output add_order_t  add_order_data,   // Parsed fields
output logic        add_order_valid   // Output strobe (1 cycle)
```

---

## Parser FSM Deep Dive

### State Encoding

```systemverilog
typedef enum logic [3:0] {
    ST_IDLE,           // 0000 - Waiting for message
    ST_READ_LEN_HI,    // 0001 - Read length MSB
    ST_READ_LEN_LO,    // 0010 - Read length LSB
    ST_READ_TYPE,      // 0011 - Decode message type
    ST_PARSE_ADD,      // 0100 - Parse Add Order
    ST_PARSE_EXEC,     // 0101 - Parse Order Executed
    ST_PARSE_DELETE,   // 0110 - Parse Order Delete
    ST_SKIP_MSG,       // 0111 - Skip unknown message
    ST_OUTPUT,         // 1000 - Assert output valid
    ST_ERROR           // 1001 - Error recovery
} state_t;
```

### State Transition Timing

```
Clock  State           Action
─────────────────────────────────────────────────
  1    IDLE            Receive length byte 0
  2    READ_LEN_HI     Store length[15:8]
  3    READ_LEN_LO     Store length[7:0]
  4    READ_TYPE       Decode msg type, route
  5    PARSE_ADD       Store byte 1 (stock_locate[15:8])
  6    PARSE_ADD       Store byte 2 (stock_locate[7:0])
  ...  ...             ...
  39   PARSE_ADD       Store byte 35 (price[7:0])
  40   OUTPUT          Assert add_order_valid
  41   IDLE            Ready for next message
```

### Message Buffer Organization

```systemverilog
logic [7:0] msg_buffer [0:49];  // 50-byte buffer (max NOII = 50 bytes)
```

The buffer stores message bytes as they arrive. On `ST_OUTPUT`, fields are extracted using byte concatenation:

```systemverilog
// Big-endian to native byte order
add_order_reg.price <= {
    msg_buffer[32],  // MSB
    msg_buffer[33],
    msg_buffer[34],
    msg_buffer[35]   // LSB
};
```

---

## Timing Analysis

### Critical Path

The critical path in the design is the state transition logic:

```
                     ┌─────────────────┐
s_axis_tdata ───────▶│  msg_type ==    │
                     │  MSG_ADD_ORDER  │──────▶ next_state
                     └─────────────────┘
```

At 100MHz (10ns period), this provides ample timing margin. The design should easily meet timing at 200MHz or higher.

### Latency Breakdown

| Phase | Cycles | Description |
|-------|--------|-------------|
| Length | 2 | Read 2-byte message length |
| Type | 1 | Read and decode message type |
| Payload | 35 | Read remaining Add Order bytes |
| Output | 1 | Assert valid, latch outputs |
| **Total** | **39** | ~390ns @ 100MHz |

### Throughput Analysis

For a continuous stream of Add Order messages:

- Message size: 36 bytes + 2 length = 38 bytes
- Cycles per message: 39 cycles
- At 100MHz: 39 × 10ns = 390ns per message
- Max throughput: 2.56M messages/second

NASDAQ ITCH typically sees 100K-500K messages/second during peak trading, so this provides 5-25x headroom.

---

## Resource Utilization

### Estimated Resources (Xilinx 7-series)

| Resource | Usage | Notes |
|----------|-------|-------|
| LUTs | ~400 | FSM + comparators |
| FFs | ~600 | State + buffers + outputs |
| BRAM | 0 | No block RAM needed |
| DSP | 0 | No arithmetic operations |

### Power Estimation

- Static: ~50mW (device dependent)
- Dynamic: ~10mW @ 100MHz
- Total: ~60mW

---

## Integration Guide

### Connecting to 10GbE MAC

```systemverilog
// Example: Xilinx AXI Ethernet MAC to ITCH Parser
itch_top #(
    .ITCH_UDP_PORT(16'd26477)  // NASDAQ ITCH port
) u_itch (
    .clk        (mac_rx_clk),
    .rst_n      (sys_rst_n),

    .rx_data    (mac_rx_axis_tdata),
    .rx_valid   (mac_rx_axis_tvalid),
    .rx_sof     (mac_rx_axis_tuser[0]),
    .rx_eof     (mac_rx_axis_tlast),
    .rx_ready   (mac_rx_axis_tready),

    .add_order_data  (add_order_data),
    .add_order_valid (add_order_valid),
    // ...
);
```

### Output Processing

The `add_order_valid` signal is a single-cycle pulse. Downstream logic should either:

1. **Latch on valid**: Register the output when valid is asserted
2. **FIFO buffer**: Push to a FIFO for asynchronous processing

```systemverilog
// Example: Register on valid
always_ff @(posedge clk) begin
    if (add_order_valid) begin
        stored_order <= add_order_data;
    end
end
```

### Multi-message Streams

In production, ITCH messages arrive in bursts via MoldUDP64 packets. Each MoldUDP64 packet contains:

- Session ID (10 bytes)
- Sequence Number (8 bytes)
- Message Count (2 bytes)
- N × [Message Length (2) + Message Data]

The current parser handles individual messages. For production, add a MoldUDP64 deframer upstream:

```
UDP Payload → MoldUDP64 Parser → ITCH Parser → Order Book Logic
```

---

## Verification Strategy

### Testbench Architecture

```
┌─────────────────────────────────────────────────────────────┐
│                    C++ Testbench                            │
├─────────────────────────────────────────────────────────────┤
│  ┌───────────────┐  ┌───────────────┐  ┌───────────────┐   │
│  │  Message      │  │   DUT         │  │  Checker/     │   │
│  │  Generator    │─▶│  (Verilated)  │─▶│  Scoreboard   │   │
│  └───────────────┘  └───────────────┘  └───────────────┘   │
│         │                                      │            │
│         └──────────────────────────────────────┘            │
│                     Reference Model                         │
└─────────────────────────────────────────────────────────────┘
```

### Test Coverage

1. **Functional Tests**
   - Add Order (buy/sell)
   - Order Executed
   - Order Delete
   - Unknown message types (skip)
   - Back-to-back messages
   - Interleaved message types

2. **Corner Cases**
   - Maximum values (order_ref = 0xFFFFFFFFFFFFFFFF)
   - Minimum values (shares = 1)
   - All stock symbols (edge characters)
   - Price = 0, Price = MAX

3. **Stress Tests**
   - 10,000 continuous messages
   - Random message mix
   - Variable inter-message gaps

---

## Performance Optimization Opportunities

### 1. Wide Data Path

Convert from byte-serial to 64-bit parallel:
- Latency reduction: 40 cycles → ~10 cycles
- Complexity increase: ~3x more logic

### 2. Speculative Parsing

Begin parsing before message type is known:
- Start extracting stock_locate in parallel
- Discard if message type doesn't match
- Saves 1-2 cycles

### 3. Output Pipelining

Add output register stage:
- Breaks critical path
- Enables higher Fmax
- Adds 1 cycle latency

---

*Document Version: 1.0*
*Last Updated: 2025*
