##============================================================================
## Digilent Arty A7-100T constraints for itch_synth_wrapper
##   Part: xc7a100tcsg324-1
##   Pin names and PACKAGE_PIN assignments taken verbatim from the Digilent
##   official master XDC:
##   https://github.com/Digilent/digilent-xdc/blob/master/Arty-A7-100-Master.xdc
##
## Top module: itch_synth_wrapper (synthesis harness — see rtl/itch_synth_wrapper.sv).
## Only the board-facing wrapper ports are constrained here; the parser core's
## wide internal buses never reach a physical pin (that is the wrapper's purpose).
##============================================================================

## ---------------------------------------------------------------------------
## 100 MHz system clock  (Arty pin E3)
## ---------------------------------------------------------------------------
set_property -dict { PACKAGE_PIN E3   IOSTANDARD LVCMOS33 } [get_ports { clk }];
create_clock -add -name sys_clk_pin -period 10.00 -waveform {0 5} [get_ports { clk }];

## ---------------------------------------------------------------------------
## Reset button  (Arty ck_rst, pin C2 — ACTIVE-LOW)
##   Maps to wrapper port ck_rst_n. Synchronized inside the wrapper.
## ---------------------------------------------------------------------------
set_property -dict { PACKAGE_PIN C2   IOSTANDARD LVCMOS33 } [get_ports { ck_rst_n }];

## ---------------------------------------------------------------------------
## Slide switches sw[3:0]
## ---------------------------------------------------------------------------
set_property -dict { PACKAGE_PIN A8   IOSTANDARD LVCMOS33 } [get_ports { sw[0] }];
set_property -dict { PACKAGE_PIN C11  IOSTANDARD LVCMOS33 } [get_ports { sw[1] }];
set_property -dict { PACKAGE_PIN C10  IOSTANDARD LVCMOS33 } [get_ports { sw[2] }];
set_property -dict { PACKAGE_PIN A10  IOSTANDARD LVCMOS33 } [get_ports { sw[3] }];

## ---------------------------------------------------------------------------
## Push buttons btn[3:0]
## ---------------------------------------------------------------------------
set_property -dict { PACKAGE_PIN D9   IOSTANDARD LVCMOS33 } [get_ports { btn[0] }];
set_property -dict { PACKAGE_PIN C9   IOSTANDARD LVCMOS33 } [get_ports { btn[1] }];
set_property -dict { PACKAGE_PIN B9   IOSTANDARD LVCMOS33 } [get_ports { btn[2] }];
set_property -dict { PACKAGE_PIN B8   IOSTANDARD LVCMOS33 } [get_ports { btn[3] }];

## ---------------------------------------------------------------------------
## Green LEDs led[3:0]
## ---------------------------------------------------------------------------
set_property -dict { PACKAGE_PIN H5   IOSTANDARD LVCMOS33 } [get_ports { led[0] }];
set_property -dict { PACKAGE_PIN J5   IOSTANDARD LVCMOS33 } [get_ports { led[1] }];
set_property -dict { PACKAGE_PIN T9   IOSTANDARD LVCMOS33 } [get_ports { led[2] }];
set_property -dict { PACKAGE_PIN T10  IOSTANDARD LVCMOS33 } [get_ports { led[3] }];

## ---------------------------------------------------------------------------
## Reset is an asynchronous push-button input: tell the timing engine not to
## time the (already-synchronized) reset path against the 100 MHz clock.
## ---------------------------------------------------------------------------
set_false_path -from [get_ports { ck_rst_n }]

## Async board inputs (switches/buttons) into the first capture FF: relax I/O
## timing so a missing input delay does not create spurious failing paths.
set_false_path -from [get_ports { sw[*] btn[*] }]

## ---------------------------------------------------------------------------
## Configuration / bitstream settings (standard Arty A7 defaults)
## ---------------------------------------------------------------------------
set_property CFGBVS VCCO        [current_design];
set_property CONFIG_VOLTAGE 3.3 [current_design];
