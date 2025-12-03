//============================================================================
// NASDAQ ITCH 5.0 Protocol Definitions Package
//============================================================================
// This package defines constants, message types, and structures for parsing
// NASDAQ TotalView-ITCH 5.0 market data feed messages.
//
// Reference: NASDAQ TotalView-ITCH 5.0 Specification
// https://www.nasdaqtrader.com/content/technicalsupport/specifications/dataproducts/NQTVITCHSpecification.pdf
//============================================================================

// Many constants defined here for documentation completeness but not all used
/* verilator lint_off UNUSEDPARAM */

package itch_pkg;

    //------------------------------------------------------------------------
    // ITCH Message Type Definitions (ASCII character codes)
    //------------------------------------------------------------------------
    // System Event Messages
    localparam logic [7:0] MSG_SYSTEM_EVENT         = 8'h53; // 'S'

    // Stock Related Messages
    localparam logic [7:0] MSG_STOCK_DIRECTORY      = 8'h52; // 'R'
    localparam logic [7:0] MSG_STOCK_TRADING_ACTION = 8'h48; // 'H'
    localparam logic [7:0] MSG_REG_SHO_RESTRICTION  = 8'h59; // 'Y'
    localparam logic [7:0] MSG_MARKET_PARTICIPANT   = 8'h4C; // 'L'
    localparam logic [7:0] MSG_MWCB_DECLINE_LEVEL   = 8'h56; // 'V'
    localparam logic [7:0] MSG_MWCB_STATUS          = 8'h57; // 'W'
    localparam logic [7:0] MSG_IPO_QUOTING_UPDATE   = 8'h4B; // 'K'
    localparam logic [7:0] MSG_LULD_AUCTION_COLLAR  = 8'h4A; // 'J'
    localparam logic [7:0] MSG_OPERATIONAL_HALT     = 8'h68; // 'h'

    // Add Order Messages (Primary focus for HFT)
    localparam logic [7:0] MSG_ADD_ORDER            = 8'h41; // 'A' - No MPID
    localparam logic [7:0] MSG_ADD_ORDER_MPID       = 8'h46; // 'F' - With MPID

    // Order Modify Messages
    localparam logic [7:0] MSG_ORDER_EXECUTED       = 8'h45; // 'E'
    localparam logic [7:0] MSG_ORDER_EXECUTED_PRICE = 8'h43; // 'C'
    localparam logic [7:0] MSG_ORDER_CANCEL         = 8'h58; // 'X'
    localparam logic [7:0] MSG_ORDER_DELETE         = 8'h44; // 'D'
    localparam logic [7:0] MSG_ORDER_REPLACE        = 8'h55; // 'U'

    // Trade Messages
    localparam logic [7:0] MSG_TRADE                = 8'h50; // 'P' - Non-cross
    localparam logic [7:0] MSG_CROSS_TRADE          = 8'h51; // 'Q'
    localparam logic [7:0] MSG_BROKEN_TRADE         = 8'h42; // 'B'

    // Net Order Imbalance Indicator
    localparam logic [7:0] MSG_NOII                 = 8'h49; // 'I'

    // Retail Interest Message
    localparam logic [7:0] MSG_RPII                 = 8'h4E; // 'N'

    //------------------------------------------------------------------------
    // Message Length Definitions (in bytes, excluding length field itself)
    //------------------------------------------------------------------------
    localparam int MSG_LEN_SYSTEM_EVENT         = 12;
    localparam int MSG_LEN_STOCK_DIRECTORY      = 39;
    localparam int MSG_LEN_STOCK_TRADING_ACTION = 25;
    localparam int MSG_LEN_REG_SHO_RESTRICTION  = 20;
    localparam int MSG_LEN_MARKET_PARTICIPANT   = 26;
    localparam int MSG_LEN_MWCB_DECLINE_LEVEL   = 35;
    localparam int MSG_LEN_MWCB_STATUS          = 12;
    localparam int MSG_LEN_IPO_QUOTING_UPDATE   = 28;
    localparam int MSG_LEN_LULD_AUCTION_COLLAR  = 35;
    localparam int MSG_LEN_OPERATIONAL_HALT     = 21;
    localparam int MSG_LEN_ADD_ORDER            = 36;  // Key message for HFT
    localparam int MSG_LEN_ADD_ORDER_MPID       = 40;
    localparam int MSG_LEN_ORDER_EXECUTED       = 31;
    localparam int MSG_LEN_ORDER_EXECUTED_PRICE = 36;
    localparam int MSG_LEN_ORDER_CANCEL         = 23;
    localparam int MSG_LEN_ORDER_DELETE         = 19;
    localparam int MSG_LEN_ORDER_REPLACE        = 35;
    localparam int MSG_LEN_TRADE                = 44;
    localparam int MSG_LEN_CROSS_TRADE          = 40;
    localparam int MSG_LEN_BROKEN_TRADE         = 19;
    localparam int MSG_LEN_NOII                 = 50;
    localparam int MSG_LEN_RPII                 = 20;

    //------------------------------------------------------------------------
    // Add Order Message Field Offsets (0-indexed from message start)
    //------------------------------------------------------------------------
    // Add Order without MPID attribution ('A') - 36 bytes total
    // Field                  Offset  Length  Description
    // Message Type           0       1       'A'
    // Stock Locate           1       2       Locate code identifying security
    // Tracking Number        3       2       NASDAQ internal tracking number
    // Timestamp              5       6       Nanoseconds since midnight
    // Order Reference Number 11      8       Unique order reference
    // Buy/Sell Indicator     19      1       'B' = Buy, 'S' = Sell
    // Shares                 20      4       Number of shares
    // Stock                  24      8       Stock symbol (right padded spaces)
    // Price                  32      4       Price (4 decimal places implied)

    localparam int ADD_ORDER_OFF_MSG_TYPE     = 0;
    localparam int ADD_ORDER_OFF_STOCK_LOCATE = 1;
    localparam int ADD_ORDER_OFF_TRACKING_NUM = 3;
    localparam int ADD_ORDER_OFF_TIMESTAMP    = 5;
    localparam int ADD_ORDER_OFF_ORDER_REF    = 11;
    localparam int ADD_ORDER_OFF_BUY_SELL     = 19;
    localparam int ADD_ORDER_OFF_SHARES       = 20;
    localparam int ADD_ORDER_OFF_STOCK        = 24;
    localparam int ADD_ORDER_OFF_PRICE        = 32;

    //------------------------------------------------------------------------
    // Buy/Sell Indicator Values
    //------------------------------------------------------------------------
    localparam logic [7:0] SIDE_BUY  = 8'h42; // 'B'
    localparam logic [7:0] SIDE_SELL = 8'h53; // 'S'

    //------------------------------------------------------------------------
    // Parsed Add Order Structure
    //------------------------------------------------------------------------
    typedef struct packed {
        logic [15:0]  stock_locate;      // Stock locate code
        logic [15:0]  tracking_number;   // Internal tracking number
        logic [47:0]  timestamp;         // Nanoseconds since midnight (6 bytes)
        logic [63:0]  order_ref;         // Order reference number
        logic         is_buy;            // 1 = Buy, 0 = Sell
        logic [31:0]  shares;            // Number of shares
        logic [63:0]  stock_symbol;      // 8-character stock symbol
        logic [31:0]  price;             // Price (4 implied decimals)
    } add_order_t;

    //------------------------------------------------------------------------
    // Order Executed Message Field Offsets
    //------------------------------------------------------------------------
    localparam int EXEC_OFF_MSG_TYPE      = 0;
    localparam int EXEC_OFF_STOCK_LOCATE  = 1;
    localparam int EXEC_OFF_TRACKING_NUM  = 3;
    localparam int EXEC_OFF_TIMESTAMP     = 5;
    localparam int EXEC_OFF_ORDER_REF     = 11;
    localparam int EXEC_OFF_EXEC_SHARES   = 19;
    localparam int EXEC_OFF_MATCH_NUM     = 23;

    typedef struct packed {
        logic [15:0]  stock_locate;
        logic [15:0]  tracking_number;
        logic [47:0]  timestamp;
        logic [63:0]  order_ref;
        logic [31:0]  executed_shares;
        logic [63:0]  match_number;
    } order_executed_t;

    //------------------------------------------------------------------------
    // Order Delete Message Field Offsets
    //------------------------------------------------------------------------
    localparam int DELETE_OFF_MSG_TYPE     = 0;
    localparam int DELETE_OFF_STOCK_LOCATE = 1;
    localparam int DELETE_OFF_TRACKING_NUM = 3;
    localparam int DELETE_OFF_TIMESTAMP    = 5;
    localparam int DELETE_OFF_ORDER_REF    = 11;

    typedef struct packed {
        logic [15:0]  stock_locate;
        logic [15:0]  tracking_number;
        logic [47:0]  timestamp;
        logic [63:0]  order_ref;
    } order_delete_t;

endpackage : itch_pkg

/* verilator lint_on UNUSEDPARAM */
