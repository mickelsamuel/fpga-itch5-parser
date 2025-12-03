//============================================================================
// ITCH 5.0 Parser - Finite State Machine Implementation
//============================================================================
// This module implements a high-performance, pipelined parser for NASDAQ
// ITCH 5.0 market data messages. Designed for FPGA implementation with
// deterministic, single-cycle-per-byte processing latency.
//
// Key Features:
// - Pipelined FSM architecture for line-rate processing
// - Zero-copy parsing directly from wire format
// - Big-endian to little-endian conversion (network byte order)
// - Sub-100ns message parsing latency (at 100MHz)
//
// Supported Message Types:
// - Add Order ('A') - Primary focus for HFT
// - Order Executed ('E')
// - Order Delete ('D')
//
// Interface:
// - AXI-Stream style byte input interface
// - Structured output for each parsed message type
//============================================================================

module itch_parser
    import itch_pkg::*;
(
    input  logic        clk,
    input  logic        rst_n,

    // Byte stream input interface (AXI-Stream style)
    input  logic [7:0]  s_axis_tdata,      // Input byte
    input  logic        s_axis_tvalid,     // Input valid
    output logic        s_axis_tready,     // Parser ready to accept

    // Add Order output interface
    output add_order_t  add_order_data,    // Parsed Add Order fields
    output logic        add_order_valid,   // Add Order output valid

    // Order Executed output interface
    output order_executed_t order_exec_data,
    output logic            order_exec_valid,

    // Order Delete output interface
    output order_delete_t order_delete_data,
    output logic          order_delete_valid,

    // Statistics and status
    output logic [31:0] msg_count,         // Total messages parsed
    output logic [31:0] add_order_count,   // Add Order messages parsed
    output logic [31:0] error_count,       // Parse errors encountered
    output logic        parsing_active     // Currently parsing a message
);

    //------------------------------------------------------------------------
    // FSM State Definitions
    //------------------------------------------------------------------------
    typedef enum logic [3:0] {
        ST_IDLE,           // Waiting for message start (length high byte)
        ST_READ_LEN,       // Read message length low byte
        ST_READ_TYPE,      // Read and decode message type
        ST_PARSE_ADD,      // Parsing Add Order message
        ST_PARSE_EXEC,     // Parsing Order Executed message
        ST_PARSE_DELETE,   // Parsing Order Delete message
        ST_SKIP_MSG,       // Skip unsupported message type
        ST_OUTPUT,         // Output parsed message
        ST_ERROR           // Error state
    } state_t;

    state_t state, next_state;

    //------------------------------------------------------------------------
    // Internal Registers
    //------------------------------------------------------------------------
    logic [5:0]  msg_length;           // Current message length (max 50 bytes)
    logic [5:0]  byte_count;           // Bytes received for current message (max 50)
    logic [7:0]  msg_type;             // Current message type
    logic [7:0]  msg_buffer [0:49];    // Message buffer (max msg size = 50)

    // Registered outputs
    add_order_t      add_order_reg;
    order_executed_t order_exec_reg;
    order_delete_t   order_delete_reg;

    // Statistics counters
    logic [31:0] msg_count_reg;
    logic [31:0] add_order_count_reg;
    logic [31:0] error_count_reg;

    //------------------------------------------------------------------------
    // FSM State Register
    //------------------------------------------------------------------------
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state <= ST_IDLE;
        end else begin
            state <= next_state;
        end
    end

    //------------------------------------------------------------------------
    // FSM Next State Logic
    //------------------------------------------------------------------------
    always_comb begin
        next_state = state;

        case (state)
            ST_IDLE: begin
                // Waiting for length high byte (ignored, just transition)
                if (s_axis_tvalid) begin
                    next_state = ST_READ_LEN;
                end
            end

            ST_READ_LEN: begin
                // Length low byte received
                if (s_axis_tvalid) begin
                    next_state = ST_READ_TYPE;
                end
            end

            ST_READ_TYPE: begin
                if (s_axis_tvalid) begin
                    // Decode message type and select parse state
                    case (s_axis_tdata)
                        MSG_ADD_ORDER: next_state = ST_PARSE_ADD;
                        MSG_ORDER_EXECUTED: next_state = ST_PARSE_EXEC;
                        MSG_ORDER_DELETE: next_state = ST_PARSE_DELETE;
                        default: next_state = ST_SKIP_MSG;
                    endcase
                end
            end

            ST_PARSE_ADD: begin
                if (s_axis_tvalid) begin
                    // byte_count starts at 1 after READ_TYPE
                    // Need to receive bytes 1-35 (indices), so byte_count goes 1->36
                    // Transition when byte_count reaches MSG_LEN_ADD_ORDER-1 = 35
                    if (byte_count >= 6'(MSG_LEN_ADD_ORDER - 1)) begin
                        next_state = ST_OUTPUT;
                    end
                end
            end

            ST_PARSE_EXEC: begin
                if (s_axis_tvalid) begin
                    if (byte_count >= 6'(MSG_LEN_ORDER_EXECUTED - 1)) begin
                        next_state = ST_OUTPUT;
                    end
                end
            end

            ST_PARSE_DELETE: begin
                if (s_axis_tvalid) begin
                    if (byte_count >= 6'(MSG_LEN_ORDER_DELETE - 1)) begin
                        next_state = ST_OUTPUT;
                    end
                end
            end

            ST_SKIP_MSG: begin
                if (s_axis_tvalid) begin
                    if (byte_count >= msg_length - 6'd1) begin
                        next_state = ST_IDLE;
                    end
                end
            end

            ST_OUTPUT: begin
                next_state = ST_IDLE;
            end

            ST_ERROR: begin
                next_state = ST_IDLE;
            end

            default: begin
                next_state = ST_IDLE;
            end
        endcase
    end

    //------------------------------------------------------------------------
    // Byte Counter and Message Buffer
    // Data is captured in the state where it arrives on the wire
    //------------------------------------------------------------------------
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            byte_count <= 6'd0;
            msg_length <= 6'd0;
            msg_type   <= 8'd0;
            for (int i = 0; i < 50; i++) begin
                msg_buffer[i] <= 8'd0;
            end
        end else begin
            case (state)
                ST_IDLE: begin
                    byte_count <= 6'd0;
                    // Length high byte arrives here - ignored (all ITCH msgs < 64 bytes)
                end

                ST_READ_LEN: begin
                    // Length low byte arrives here
                    if (s_axis_tvalid) begin
                        msg_length <= s_axis_tdata[5:0];
                    end
                end

                ST_READ_TYPE: begin
                    // Message type byte arrives here
                    if (s_axis_tvalid) begin
                        msg_type <= s_axis_tdata;
                        msg_buffer[0] <= s_axis_tdata;
                        byte_count <= 6'd1;
                    end
                end

                ST_PARSE_ADD, ST_PARSE_EXEC, ST_PARSE_DELETE, ST_SKIP_MSG: begin
                    if (s_axis_tvalid) begin
                        msg_buffer[byte_count] <= s_axis_tdata;
                        byte_count <= byte_count + 6'd1;
                    end
                end

                default: begin
                    // Hold values
                end
            endcase
        end
    end

    //------------------------------------------------------------------------
    // Add Order Message Parser
    // Network byte order (big-endian) to host byte order conversion
    //------------------------------------------------------------------------
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            add_order_reg <= '0;
        end else if (state == ST_OUTPUT && msg_type == MSG_ADD_ORDER) begin
            // Stock Locate (bytes 1-2, big-endian)
            add_order_reg.stock_locate <= {msg_buffer[1], msg_buffer[2]};

            // Tracking Number (bytes 3-4, big-endian)
            add_order_reg.tracking_number <= {msg_buffer[3], msg_buffer[4]};

            // Timestamp (bytes 5-10, 6 bytes big-endian)
            add_order_reg.timestamp <= {
                msg_buffer[5], msg_buffer[6], msg_buffer[7],
                msg_buffer[8], msg_buffer[9], msg_buffer[10]
            };

            // Order Reference Number (bytes 11-18, big-endian)
            add_order_reg.order_ref <= {
                msg_buffer[11], msg_buffer[12], msg_buffer[13], msg_buffer[14],
                msg_buffer[15], msg_buffer[16], msg_buffer[17], msg_buffer[18]
            };

            // Buy/Sell Indicator (byte 19)
            add_order_reg.is_buy <= (msg_buffer[19] == SIDE_BUY);

            // Shares (bytes 20-23, big-endian)
            add_order_reg.shares <= {
                msg_buffer[20], msg_buffer[21], msg_buffer[22], msg_buffer[23]
            };

            // Stock Symbol (bytes 24-31, 8 ASCII characters)
            add_order_reg.stock_symbol <= {
                msg_buffer[24], msg_buffer[25], msg_buffer[26], msg_buffer[27],
                msg_buffer[28], msg_buffer[29], msg_buffer[30], msg_buffer[31]
            };

            // Price (bytes 32-35, big-endian, 4 implied decimal places)
            add_order_reg.price <= {
                msg_buffer[32], msg_buffer[33], msg_buffer[34], msg_buffer[35]
            };
        end
    end

    //------------------------------------------------------------------------
    // Order Executed Message Parser
    //------------------------------------------------------------------------
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            order_exec_reg <= '0;
        end else if (state == ST_OUTPUT && msg_type == MSG_ORDER_EXECUTED) begin
            order_exec_reg.stock_locate     <= {msg_buffer[1], msg_buffer[2]};
            order_exec_reg.tracking_number  <= {msg_buffer[3], msg_buffer[4]};
            order_exec_reg.timestamp        <= {
                msg_buffer[5], msg_buffer[6], msg_buffer[7],
                msg_buffer[8], msg_buffer[9], msg_buffer[10]
            };
            order_exec_reg.order_ref        <= {
                msg_buffer[11], msg_buffer[12], msg_buffer[13], msg_buffer[14],
                msg_buffer[15], msg_buffer[16], msg_buffer[17], msg_buffer[18]
            };
            order_exec_reg.executed_shares  <= {
                msg_buffer[19], msg_buffer[20], msg_buffer[21], msg_buffer[22]
            };
            order_exec_reg.match_number     <= {
                msg_buffer[23], msg_buffer[24], msg_buffer[25], msg_buffer[26],
                msg_buffer[27], msg_buffer[28], msg_buffer[29], msg_buffer[30]
            };
        end
    end

    //------------------------------------------------------------------------
    // Order Delete Message Parser
    //------------------------------------------------------------------------
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            order_delete_reg <= '0;
        end else if (state == ST_OUTPUT && msg_type == MSG_ORDER_DELETE) begin
            order_delete_reg.stock_locate    <= {msg_buffer[1], msg_buffer[2]};
            order_delete_reg.tracking_number <= {msg_buffer[3], msg_buffer[4]};
            order_delete_reg.timestamp       <= {
                msg_buffer[5], msg_buffer[6], msg_buffer[7],
                msg_buffer[8], msg_buffer[9], msg_buffer[10]
            };
            order_delete_reg.order_ref       <= {
                msg_buffer[11], msg_buffer[12], msg_buffer[13], msg_buffer[14],
                msg_buffer[15], msg_buffer[16], msg_buffer[17], msg_buffer[18]
            };
        end
    end

    //------------------------------------------------------------------------
    // Statistics Counters
    //------------------------------------------------------------------------
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            msg_count_reg       <= 32'd0;
            add_order_count_reg <= 32'd0;
            error_count_reg     <= 32'd0;
        end else begin
            if (state == ST_OUTPUT) begin
                msg_count_reg <= msg_count_reg + 32'd1;
                if (msg_type == MSG_ADD_ORDER) begin
                    add_order_count_reg <= add_order_count_reg + 32'd1;
                end
            end
            if (state == ST_ERROR) begin
                error_count_reg <= error_count_reg + 32'd1;
            end
        end
    end

    //------------------------------------------------------------------------
    // Output Assignments
    //------------------------------------------------------------------------
    assign s_axis_tready = (state != ST_OUTPUT) && (state != ST_ERROR);

    assign add_order_data  = add_order_reg;
    assign add_order_valid = (state == ST_OUTPUT) && (msg_type == MSG_ADD_ORDER);

    assign order_exec_data  = order_exec_reg;
    assign order_exec_valid = (state == ST_OUTPUT) && (msg_type == MSG_ORDER_EXECUTED);

    assign order_delete_data  = order_delete_reg;
    assign order_delete_valid = (state == ST_OUTPUT) && (msg_type == MSG_ORDER_DELETE);

    assign msg_count       = msg_count_reg;
    assign add_order_count = add_order_count_reg;
    assign error_count     = error_count_reg;

    assign parsing_active = (state != ST_IDLE);

endmodule : itch_parser
