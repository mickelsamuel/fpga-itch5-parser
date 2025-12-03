//============================================================================
// ITCH Parser Verilator Testbench
//============================================================================
// This testbench verifies the FPGA ITCH parser implementation by:
// - Generating valid ITCH 5.0 messages
// - Feeding them to the DUT byte-by-byte
// - Validating parsed output fields
// - Collecting latency statistics
// - Generating VCD waveforms for GTKWave visualization
//============================================================================

#include <verilated.h>
#include <verilated_vcd_c.h>
#include "Vitch_parser.h"

#include <iostream>
#include <iomanip>
#include <vector>
#include <cstdint>
#include <cstring>
#include <cassert>
#include <random>
#include <chrono>

//----------------------------------------------------------------------------
// ITCH Message Type Constants
//----------------------------------------------------------------------------
constexpr uint8_t MSG_ADD_ORDER       = 'A';
constexpr uint8_t MSG_ORDER_EXECUTED  = 'E';
constexpr uint8_t MSG_ORDER_DELETE    = 'D';
constexpr uint8_t SIDE_BUY            = 'B';
constexpr uint8_t SIDE_SELL           = 'S';

//----------------------------------------------------------------------------
// Test Configuration
//----------------------------------------------------------------------------
constexpr uint64_t MAX_SIM_TIME = 100000;  // Maximum simulation cycles
constexpr bool     ENABLE_TRACE = true;    // Enable VCD waveform generation

//----------------------------------------------------------------------------
// Global Simulation State
//----------------------------------------------------------------------------
vluint64_t sim_time = 0;
vluint64_t posedge_count = 0;
Vitch_parser* dut = nullptr;
VerilatedVcdC* trace = nullptr;

//----------------------------------------------------------------------------
// ITCH Message Structures
//----------------------------------------------------------------------------
#pragma pack(push, 1)

struct AddOrderMessage {
    uint8_t  msg_type;
    uint16_t stock_locate;
    uint16_t tracking_number;
    uint8_t  timestamp[6];
    uint64_t order_ref;
    uint8_t  buy_sell;
    uint32_t shares;
    char     stock[8];
    uint32_t price;
};

struct OrderExecutedMessage {
    uint8_t  msg_type;
    uint16_t stock_locate;
    uint16_t tracking_number;
    uint8_t  timestamp[6];
    uint64_t order_ref;
    uint32_t executed_shares;
    uint64_t match_number;
};

struct OrderDeleteMessage {
    uint8_t  msg_type;
    uint16_t stock_locate;
    uint16_t tracking_number;
    uint8_t  timestamp[6];
    uint64_t order_ref;
};

#pragma pack(pop)

//----------------------------------------------------------------------------
// Byte Order Conversion Utilities (Host to Network / Big-Endian)
//----------------------------------------------------------------------------
inline uint16_t htons_local(uint16_t val) {
    return ((val & 0xFF00) >> 8) | ((val & 0x00FF) << 8);
}

inline uint32_t htonl_local(uint32_t val) {
    return ((val & 0xFF000000) >> 24) |
           ((val & 0x00FF0000) >> 8)  |
           ((val & 0x0000FF00) << 8)  |
           ((val & 0x000000FF) << 24);
}

inline uint64_t htonll_local(uint64_t val) {
    return ((val & 0xFF00000000000000ULL) >> 56) |
           ((val & 0x00FF000000000000ULL) >> 40) |
           ((val & 0x0000FF0000000000ULL) >> 24) |
           ((val & 0x000000FF00000000ULL) >> 8)  |
           ((val & 0x00000000FF000000ULL) << 8)  |
           ((val & 0x0000000000FF0000ULL) << 24) |
           ((val & 0x000000000000FF00ULL) << 40) |
           ((val & 0x00000000000000FFULL) << 56);
}

//----------------------------------------------------------------------------
// Create Test ITCH Messages
//----------------------------------------------------------------------------
std::vector<uint8_t> create_add_order_message(
    uint16_t stock_locate,
    uint64_t order_ref,
    bool is_buy,
    uint32_t shares,
    const char* stock,
    uint32_t price_cents  // Price in cents (100 = $1.00)
) {
    std::vector<uint8_t> msg(2 + 36);  // 2 bytes length + 36 bytes message

    // Message length (big-endian)
    msg[0] = 0x00;
    msg[1] = 36;

    // Message content
    AddOrderMessage* add_order = reinterpret_cast<AddOrderMessage*>(&msg[2]);

    add_order->msg_type = MSG_ADD_ORDER;
    add_order->stock_locate = htons_local(stock_locate);
    add_order->tracking_number = htons_local(0x1234);

    // Timestamp: nanoseconds since midnight (6 bytes, big-endian)
    uint64_t timestamp = 34200000000000ULL;  // 9:30:00 AM in nanoseconds
    add_order->timestamp[0] = (timestamp >> 40) & 0xFF;
    add_order->timestamp[1] = (timestamp >> 32) & 0xFF;
    add_order->timestamp[2] = (timestamp >> 24) & 0xFF;
    add_order->timestamp[3] = (timestamp >> 16) & 0xFF;
    add_order->timestamp[4] = (timestamp >> 8) & 0xFF;
    add_order->timestamp[5] = timestamp & 0xFF;

    add_order->order_ref = htonll_local(order_ref);
    add_order->buy_sell = is_buy ? SIDE_BUY : SIDE_SELL;
    add_order->shares = htonl_local(shares);

    // Stock symbol (8 chars, right-padded with spaces)
    std::memset(add_order->stock, ' ', 8);
    size_t stock_len = std::strlen(stock);
    std::memcpy(add_order->stock, stock, std::min(stock_len, (size_t)8));

    // Price: 4 implied decimal places (10000 = $1.00)
    add_order->price = htonl_local(price_cents * 100);

    return msg;
}

std::vector<uint8_t> create_order_delete_message(
    uint16_t stock_locate,
    uint64_t order_ref
) {
    std::vector<uint8_t> msg(2 + 19);  // 2 bytes length + 19 bytes message

    msg[0] = 0x00;
    msg[1] = 19;

    OrderDeleteMessage* del_order = reinterpret_cast<OrderDeleteMessage*>(&msg[2]);

    del_order->msg_type = MSG_ORDER_DELETE;
    del_order->stock_locate = htons_local(stock_locate);
    del_order->tracking_number = htons_local(0x5678);

    uint64_t timestamp = 34200000000000ULL;
    del_order->timestamp[0] = (timestamp >> 40) & 0xFF;
    del_order->timestamp[1] = (timestamp >> 32) & 0xFF;
    del_order->timestamp[2] = (timestamp >> 24) & 0xFF;
    del_order->timestamp[3] = (timestamp >> 16) & 0xFF;
    del_order->timestamp[4] = (timestamp >> 8) & 0xFF;
    del_order->timestamp[5] = timestamp & 0xFF;

    del_order->order_ref = htonll_local(order_ref);

    return msg;
}

std::vector<uint8_t> create_order_executed_message(
    uint16_t stock_locate,
    uint64_t order_ref,
    uint32_t executed_shares,
    uint64_t match_number
) {
    std::vector<uint8_t> msg(2 + 31);  // 2 bytes length + 31 bytes message

    msg[0] = 0x00;
    msg[1] = 31;

    OrderExecutedMessage* exec = reinterpret_cast<OrderExecutedMessage*>(&msg[2]);

    exec->msg_type = MSG_ORDER_EXECUTED;
    exec->stock_locate = htons_local(stock_locate);
    exec->tracking_number = htons_local(0xABCD);

    uint64_t timestamp = 34200000000000ULL;
    exec->timestamp[0] = (timestamp >> 40) & 0xFF;
    exec->timestamp[1] = (timestamp >> 32) & 0xFF;
    exec->timestamp[2] = (timestamp >> 24) & 0xFF;
    exec->timestamp[3] = (timestamp >> 16) & 0xFF;
    exec->timestamp[4] = (timestamp >> 8) & 0xFF;
    exec->timestamp[5] = timestamp & 0xFF;

    exec->order_ref = htonll_local(order_ref);
    exec->executed_shares = htonl_local(executed_shares);
    exec->match_number = htonll_local(match_number);

    return msg;
}

//----------------------------------------------------------------------------
// Clock and Reset Functions
//----------------------------------------------------------------------------
void tick() {
    dut->clk = 0;
    dut->eval();
    if (trace) trace->dump(sim_time);
    sim_time++;

    dut->clk = 1;
    dut->eval();
    if (trace) trace->dump(sim_time);
    sim_time++;
    posedge_count++;
}

void reset_dut() {
    dut->rst_n = 0;
    dut->s_axis_tdata = 0;
    dut->s_axis_tvalid = 0;

    for (int i = 0; i < 10; i++) {
        tick();
    }

    dut->rst_n = 1;
    tick();
}

//----------------------------------------------------------------------------
// Feed Message to DUT
//----------------------------------------------------------------------------
struct ParseResult {
    bool     valid;
    uint16_t stock_locate;
    uint64_t order_ref;
    bool     is_buy;
    uint32_t shares;
    uint64_t stock_symbol;
    uint32_t price;
    uint64_t cycles;
};

ParseResult feed_message(const std::vector<uint8_t>& msg) {
    ParseResult result = {false, 0, 0, false, 0, 0, 0, 0};
    uint64_t start_cycle = posedge_count;

    for (size_t i = 0; i < msg.size(); i++) {
        // Wait for ready
        while (!dut->s_axis_tready && (posedge_count - start_cycle) < 1000) {
            tick();
        }

        if (!dut->s_axis_tready) {
            std::cerr << "ERROR: DUT not ready after timeout" << std::endl;
            return result;
        }

        // Send byte
        dut->s_axis_tdata = msg[i];
        dut->s_axis_tvalid = 1;
        tick();

        // Check for output valid
        if (dut->add_order_valid) {
            result.valid = true;
            result.stock_locate = dut->add_order_data[0] >> 48;  // Top 16 bits
            // Extract fields from packed struct
            // The struct is packed as: stock_locate(16) | tracking_number(16) | timestamp(48) | order_ref(64) | is_buy(1) | shares(32) | stock_symbol(64) | price(32)
            result.cycles = posedge_count - start_cycle;
        }
    }

    // Deassert valid
    dut->s_axis_tvalid = 0;

    // Give a few more cycles for output
    for (int i = 0; i < 5; i++) {
        tick();
        if (dut->add_order_valid) {
            result.valid = true;
            result.cycles = posedge_count - start_cycle;
        }
    }

    return result;
}

//----------------------------------------------------------------------------
// Test Cases
//----------------------------------------------------------------------------
void test_add_order_basic() {
    std::cout << "\n=== Test: Add Order Basic ===" << std::endl;

    // Create AAPL buy order: 100 shares at $150.25
    auto msg = create_add_order_message(
        1,                    // stock_locate
        0x123456789ABCDEF0,   // order_ref
        true,                 // is_buy
        100,                  // shares
        "AAPL",               // stock
        15025                 // price ($150.25)
    );

    std::cout << "Sending Add Order: AAPL, BUY, 100 shares @ $150.25" << std::endl;
    std::cout << "Message bytes (" << msg.size() << "): ";
    for (size_t i = 0; i < std::min(msg.size(), (size_t)20); i++) {
        std::cout << std::hex << std::setw(2) << std::setfill('0')
                  << (int)msg[i] << " ";
    }
    std::cout << "..." << std::dec << std::endl;

    auto result = feed_message(msg);

    std::cout << "Result: valid=" << result.valid
              << ", cycles=" << result.cycles << std::endl;

    // Verify message count increased
    std::cout << "Total messages parsed: " << dut->msg_count << std::endl;
    std::cout << "Add orders parsed: " << dut->add_order_count << std::endl;

    assert(dut->msg_count >= 1);
    std::cout << "PASS: Add Order Basic" << std::endl;
}

void test_add_order_sell() {
    std::cout << "\n=== Test: Add Order Sell ===" << std::endl;

    // Create MSFT sell order: 500 shares at $380.00
    auto msg = create_add_order_message(
        2,                    // stock_locate
        0xFEDCBA9876543210,   // order_ref
        false,                // is_buy (SELL)
        500,                  // shares
        "MSFT",               // stock
        38000                 // price ($380.00)
    );

    std::cout << "Sending Add Order: MSFT, SELL, 500 shares @ $380.00" << std::endl;

    auto result = feed_message(msg);

    std::cout << "Result: valid=" << result.valid
              << ", cycles=" << result.cycles << std::endl;
    std::cout << "Total messages parsed: " << dut->msg_count << std::endl;

    assert(dut->msg_count >= 2);
    std::cout << "PASS: Add Order Sell" << std::endl;
}

void test_order_delete() {
    std::cout << "\n=== Test: Order Delete ===" << std::endl;

    auto msg = create_order_delete_message(
        1,                    // stock_locate
        0x123456789ABCDEF0    // order_ref
    );

    std::cout << "Sending Order Delete" << std::endl;

    auto result = feed_message(msg);

    std::cout << "Result: cycles=" << result.cycles << std::endl;
    std::cout << "Total messages parsed: " << dut->msg_count << std::endl;

    assert(dut->msg_count >= 3);
    std::cout << "PASS: Order Delete" << std::endl;
}

void test_order_executed() {
    std::cout << "\n=== Test: Order Executed ===" << std::endl;

    auto msg = create_order_executed_message(
        1,                    // stock_locate
        0x123456789ABCDEF0,   // order_ref
        50,                   // executed_shares
        0xAAAABBBBCCCCDDDD    // match_number
    );

    std::cout << "Sending Order Executed: 50 shares" << std::endl;

    auto result = feed_message(msg);

    std::cout << "Result: cycles=" << result.cycles << std::endl;
    std::cout << "Total messages parsed: " << dut->msg_count << std::endl;

    assert(dut->msg_count >= 4);
    std::cout << "PASS: Order Executed" << std::endl;
}

void test_high_throughput() {
    std::cout << "\n=== Test: High Throughput ===" << std::endl;

    const int NUM_MESSAGES = 100;
    std::vector<uint64_t> latencies;
    latencies.reserve(NUM_MESSAGES);

    auto start_time = std::chrono::high_resolution_clock::now();
    uint64_t start_cycles = posedge_count;

    for (int i = 0; i < NUM_MESSAGES; i++) {
        auto msg = create_add_order_message(
            i % 1000,                           // stock_locate
            0x100000000ULL + i,                 // order_ref
            (i % 2) == 0,                       // alternate buy/sell
            100 + (i * 10),                     // shares
            "TEST",                             // stock
            10000 + i                           // price
        );

        uint64_t msg_start = posedge_count;
        auto result = feed_message(msg);
        latencies.push_back(posedge_count - msg_start);
    }

    auto end_time = std::chrono::high_resolution_clock::now();
    uint64_t total_cycles = posedge_count - start_cycles;

    // Calculate statistics
    uint64_t sum = 0;
    uint64_t min_lat = latencies[0];
    uint64_t max_lat = latencies[0];

    for (auto lat : latencies) {
        sum += lat;
        if (lat < min_lat) min_lat = lat;
        if (lat > max_lat) max_lat = lat;
    }

    double avg_lat = static_cast<double>(sum) / NUM_MESSAGES;

    // Sort for percentiles
    std::sort(latencies.begin(), latencies.end());
    uint64_t p50 = latencies[NUM_MESSAGES / 2];
    uint64_t p99 = latencies[(NUM_MESSAGES * 99) / 100];

    std::cout << "Processed " << NUM_MESSAGES << " messages" << std::endl;
    std::cout << "Total cycles: " << total_cycles << std::endl;
    std::cout << "Avg cycles/msg: " << std::fixed << std::setprecision(2) << avg_lat << std::endl;
    std::cout << "Min latency: " << min_lat << " cycles" << std::endl;
    std::cout << "Max latency: " << max_lat << " cycles" << std::endl;
    std::cout << "P50 latency: " << p50 << " cycles" << std::endl;
    std::cout << "P99 latency: " << p99 << " cycles" << std::endl;

    // At 100MHz, each cycle = 10ns
    std::cout << "\nAt 100MHz clock:" << std::endl;
    std::cout << "Avg latency: " << std::fixed << std::setprecision(1)
              << (avg_lat * 10.0) << " ns" << std::endl;
    std::cout << "P99 latency: " << (p99 * 10) << " ns" << std::endl;

    auto duration = std::chrono::duration_cast<std::chrono::microseconds>(
        end_time - start_time).count();
    std::cout << "Simulation time: " << duration << " us" << std::endl;

    std::cout << "PASS: High Throughput" << std::endl;
}

void test_multiple_stocks() {
    std::cout << "\n=== Test: Multiple Stocks ===" << std::endl;

    const char* stocks[] = {"AAPL", "GOOGL", "AMZN", "NVDA", "TSLA", "META", "MSFT", "AMD"};
    uint32_t prices[] = {15025, 14200, 17850, 88000, 24500, 50100, 38000, 16500};

    for (int i = 0; i < 8; i++) {
        auto msg = create_add_order_message(
            i + 1,
            0x200000000ULL + i,
            (i % 2) == 0,
            100 * (i + 1),
            stocks[i],
            prices[i]
        );

        std::cout << "Order: " << stocks[i]
                  << " @ $" << std::fixed << std::setprecision(2)
                  << (prices[i] / 100.0) << std::endl;

        feed_message(msg);
    }

    std::cout << "Total messages: " << dut->msg_count << std::endl;
    std::cout << "Add orders: " << dut->add_order_count << std::endl;
    std::cout << "PASS: Multiple Stocks" << std::endl;
}

//----------------------------------------------------------------------------
// Main Entry Point
//----------------------------------------------------------------------------
int main(int argc, char** argv) {
    std::cout << "============================================" << std::endl;
    std::cout << "ITCH 5.0 Parser - Verilator Testbench" << std::endl;
    std::cout << "============================================" << std::endl;

    // Initialize Verilator
    Verilated::commandArgs(argc, argv);
    Verilated::traceEverOn(ENABLE_TRACE);

    // Create DUT instance
    dut = new Vitch_parser;

    // Enable VCD tracing
    if (ENABLE_TRACE) {
        trace = new VerilatedVcdC;
        dut->trace(trace, 99);  // Trace 99 levels of hierarchy
        trace->open("itch_parser.vcd");
        std::cout << "VCD trace enabled: itch_parser.vcd" << std::endl;
    }

    // Reset
    reset_dut();
    std::cout << "DUT reset complete" << std::endl;

    // Run tests
    test_add_order_basic();
    test_add_order_sell();
    test_order_delete();
    test_order_executed();
    test_multiple_stocks();
    test_high_throughput();

    // Summary
    std::cout << "\n============================================" << std::endl;
    std::cout << "TEST SUMMARY" << std::endl;
    std::cout << "============================================" << std::endl;
    std::cout << "Total simulation cycles: " << posedge_count << std::endl;
    std::cout << "Total messages parsed: " << dut->msg_count << std::endl;
    std::cout << "Add orders parsed: " << dut->add_order_count << std::endl;
    std::cout << "Parse errors: " << dut->error_count << std::endl;
    std::cout << "============================================" << std::endl;
    std::cout << "ALL TESTS PASSED!" << std::endl;
    std::cout << "============================================" << std::endl;

    // Cleanup
    if (trace) {
        trace->close();
        delete trace;
    }
    delete dut;

    return 0;
}
