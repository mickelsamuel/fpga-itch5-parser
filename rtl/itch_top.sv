//============================================================================
// ITCH Parser Top-Level Module with UDP/IP Header Processing
//============================================================================
// This top-level module demonstrates a complete market data processing
// pipeline, including:
// - Ethernet frame detection
// - IPv4 header parsing
// - UDP header parsing and port filtering
// - ITCH message extraction and parsing
//
// This pipelined architecture achieves line-rate processing at 10Gbps
// with deterministic latency.
//============================================================================

module itch_top
    import itch_pkg::*;
#(
    parameter logic [15:0] ITCH_UDP_PORT = 16'd26477  // NASDAQ ITCH port
)(
    input  logic        clk,
    input  logic        rst_n,

    // Raw byte stream input (from MAC or testbench)
    input  logic [7:0]  rx_data,
    input  logic        rx_valid,
    input  logic        rx_sof,           // Start of frame
    input  logic        rx_eof,           // End of frame
    output logic        rx_ready,

    // Parsed message outputs
    output add_order_t  add_order_data,
    output logic        add_order_valid,

    output order_executed_t order_exec_data,
    output logic            order_exec_valid,

    output order_delete_t order_delete_data,
    output logic          order_delete_valid,

    // Status and statistics
    output logic [31:0] frames_received,
    output logic [31:0] itch_messages_parsed,
    output logic [31:0] packets_filtered,
    output logic        parser_active
);

    //------------------------------------------------------------------------
    // Packet Processing FSM States
    //------------------------------------------------------------------------
    typedef enum logic [3:0] {
        PKT_IDLE,
        PKT_ETH_HEADER,      // Parse 14-byte Ethernet header
        PKT_IP_HEADER,       // Parse 20-byte IPv4 header
        PKT_UDP_HEADER,      // Parse 8-byte UDP header
        PKT_ITCH_PAYLOAD,    // Forward to ITCH parser
        PKT_DROP,            // Drop non-matching packet
        PKT_WAIT_EOF         // Wait for end of frame
    } pkt_state_t;

    pkt_state_t pkt_state, pkt_next_state;

    //------------------------------------------------------------------------
    // Header Field Definitions
    //------------------------------------------------------------------------
    // Ethernet header positions (14 bytes total)
    localparam int ETH_HDR_LEN = 14;
    localparam int ETH_ETHERTYPE_POS = 12;

    // IPv4 header positions (20 bytes minimum)
    localparam int IP_HDR_MIN_LEN = 20;
    localparam int IP_PROTOCOL_POS = 9;
    localparam int IP_PROTOCOL_UDP = 8'h11;

    // UDP header positions (8 bytes)
    localparam int UDP_HDR_LEN = 8;
    localparam int UDP_DEST_PORT_POS = 2;

    // EtherType values
    localparam logic [15:0] ETHERTYPE_IPV4 = 16'h0800;

    //------------------------------------------------------------------------
    // Internal Registers
    //------------------------------------------------------------------------
    logic [15:0] byte_count;
    logic [15:0] ethertype;
    logic [7:0]  ip_protocol;
    logic [15:0] udp_dest_port;
    logic [15:0] ip_hdr_len;

    // Statistics
    logic [31:0] frames_count;
    logic [31:0] itch_msg_count;
    logic [31:0] filtered_count;

    // ITCH parser interface
    logic [7:0]  itch_data;
    logic        itch_valid;
    logic        itch_ready;

    //------------------------------------------------------------------------
    // Packet Processing State Machine
    //------------------------------------------------------------------------
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            pkt_state <= PKT_IDLE;
        end else begin
            pkt_state <= pkt_next_state;
        end
    end

    always_comb begin
        pkt_next_state = pkt_state;

        case (pkt_state)
            PKT_IDLE: begin
                if (rx_valid && rx_sof) begin
                    pkt_next_state = PKT_ETH_HEADER;
                end
            end

            PKT_ETH_HEADER: begin
                if (rx_valid) begin
                    if (byte_count >= ETH_HDR_LEN - 1) begin
                        // Check EtherType
                        if (ethertype == ETHERTYPE_IPV4) begin
                            pkt_next_state = PKT_IP_HEADER;
                        end else begin
                            pkt_next_state = PKT_DROP;
                        end
                    end
                end
                if (rx_eof) begin
                    pkt_next_state = PKT_IDLE;
                end
            end

            PKT_IP_HEADER: begin
                if (rx_valid) begin
                    if (byte_count >= ETH_HDR_LEN + IP_HDR_MIN_LEN - 1) begin
                        if (ip_protocol == IP_PROTOCOL_UDP) begin
                            pkt_next_state = PKT_UDP_HEADER;
                        end else begin
                            pkt_next_state = PKT_DROP;
                        end
                    end
                end
                if (rx_eof) begin
                    pkt_next_state = PKT_IDLE;
                end
            end

            PKT_UDP_HEADER: begin
                if (rx_valid) begin
                    if (byte_count >= ETH_HDR_LEN + IP_HDR_MIN_LEN + UDP_HDR_LEN - 1) begin
                        if (udp_dest_port == ITCH_UDP_PORT) begin
                            pkt_next_state = PKT_ITCH_PAYLOAD;
                        end else begin
                            pkt_next_state = PKT_DROP;
                        end
                    end
                end
                if (rx_eof) begin
                    pkt_next_state = PKT_IDLE;
                end
            end

            PKT_ITCH_PAYLOAD: begin
                if (rx_eof) begin
                    pkt_next_state = PKT_IDLE;
                end
            end

            PKT_DROP: begin
                if (rx_eof) begin
                    pkt_next_state = PKT_IDLE;
                end
            end

            PKT_WAIT_EOF: begin
                if (rx_eof) begin
                    pkt_next_state = PKT_IDLE;
                end
            end

            default: begin
                pkt_next_state = PKT_IDLE;
            end
        endcase
    end

    //------------------------------------------------------------------------
    // Header Field Extraction
    //------------------------------------------------------------------------
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            byte_count    <= 16'd0;
            ethertype     <= 16'd0;
            ip_protocol   <= 8'd0;
            udp_dest_port <= 16'd0;
            ip_hdr_len    <= 16'd0;
        end else begin
            case (pkt_state)
                PKT_IDLE: begin
                    byte_count <= 16'd0;
                    if (rx_valid && rx_sof) begin
                        byte_count <= 16'd1;
                    end
                end

                PKT_ETH_HEADER: begin
                    if (rx_valid) begin
                        byte_count <= byte_count + 16'd1;
                        // Capture EtherType (bytes 12-13)
                        if (byte_count == ETH_ETHERTYPE_POS) begin
                            ethertype[15:8] <= rx_data;
                        end
                        if (byte_count == ETH_ETHERTYPE_POS + 1) begin
                            ethertype[7:0] <= rx_data;
                        end
                    end
                end

                PKT_IP_HEADER: begin
                    if (rx_valid) begin
                        byte_count <= byte_count + 16'd1;
                        // Capture IP header length (first byte, lower nibble * 4)
                        if (byte_count == ETH_HDR_LEN) begin
                            ip_hdr_len <= {12'd0, rx_data[3:0]} << 2;
                        end
                        // Capture protocol (byte 9 of IP header)
                        if (byte_count == ETH_HDR_LEN + IP_PROTOCOL_POS) begin
                            ip_protocol <= rx_data;
                        end
                    end
                end

                PKT_UDP_HEADER: begin
                    if (rx_valid) begin
                        byte_count <= byte_count + 16'd1;
                        // Capture destination port (bytes 2-3 of UDP header)
                        if (byte_count == ETH_HDR_LEN + IP_HDR_MIN_LEN + UDP_DEST_PORT_POS) begin
                            udp_dest_port[15:8] <= rx_data;
                        end
                        if (byte_count == ETH_HDR_LEN + IP_HDR_MIN_LEN + UDP_DEST_PORT_POS + 1) begin
                            udp_dest_port[7:0] <= rx_data;
                        end
                    end
                end

                PKT_ITCH_PAYLOAD, PKT_DROP, PKT_WAIT_EOF: begin
                    if (rx_valid) begin
                        byte_count <= byte_count + 16'd1;
                    end
                end

                default: begin
                    // Hold values
                end
            endcase
        end
    end

    //------------------------------------------------------------------------
    // Statistics Counters
    //------------------------------------------------------------------------
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            frames_count   <= 32'd0;
            filtered_count <= 32'd0;
        end else begin
            if (rx_valid && rx_sof) begin
                frames_count <= frames_count + 32'd1;
            end
            if (pkt_state == PKT_DROP && pkt_next_state == PKT_IDLE) begin
                filtered_count <= filtered_count + 32'd1;
            end
        end
    end

    //------------------------------------------------------------------------
    // ITCH Parser Data Path
    //------------------------------------------------------------------------
    assign itch_data  = rx_data;
    assign itch_valid = rx_valid && (pkt_state == PKT_ITCH_PAYLOAD);

    //------------------------------------------------------------------------
    // ITCH Parser Instantiation
    //------------------------------------------------------------------------
    itch_parser u_itch_parser (
        .clk              (clk),
        .rst_n            (rst_n),

        .s_axis_tdata     (itch_data),
        .s_axis_tvalid    (itch_valid),
        .s_axis_tready    (itch_ready),

        .add_order_data   (add_order_data),
        .add_order_valid  (add_order_valid),

        .order_exec_data  (order_exec_data),
        .order_exec_valid (order_exec_valid),

        .order_delete_data  (order_delete_data),
        .order_delete_valid (order_delete_valid),

        .msg_count        (itch_msg_count),
        .add_order_count  (),
        .error_count      (),
        .parsing_active   (parser_active)
    );

    //------------------------------------------------------------------------
    // Output Assignments
    //------------------------------------------------------------------------
    assign rx_ready = itch_ready || (pkt_state != PKT_ITCH_PAYLOAD);
    assign frames_received = frames_count;
    assign itch_messages_parsed = itch_msg_count;
    assign packets_filtered = filtered_count;

endmodule : itch_top
