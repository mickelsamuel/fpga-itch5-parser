#==============================================================================
# build.tcl — reproducible Vivado synth + implementation for fpga-itch5-parser
#==============================================================================
# Targets the Digilent Arty A7-100T (part xc7a100tcsg324-1) at 100 MHz.
# Top module: itch_synth_wrapper (synthesis harness — board-pin-width I/O that
# instantiates the unmodified itch_parser core; see rtl/itch_synth_wrapper.sv).
#
# Run (non-project / batch flow, from the repo root):
#   vivado -mode batch -source vivado/build.tcl
#
# Or from the vivado/ directory:
#   cd vivado && vivado -mode batch -source build.tcl
#
# Outputs (written to vivado/reports/ and vivado/output/):
#   reports/timing_summary.rpt    — full timing summary (WNS/TNS/WHS/THS)
#   reports/utilization.rpt       — post-route resource utilization
#   reports/timing_summary_synth.rpt
#   reports/utilization_synth.rpt
#   reports/drc.rpt               — design rule checks
#   reports/clock_summary.txt     — one-line WNS + Fmax headline (parsed below)
#   output/itch_synth_wrapper.dcp — routed checkpoint (reproducible artifact)
#
# Bitstream generation is intentionally NOT run here (no board to flash, and the
# committed evidence is the timing/utilization reports + routed checkpoint).
# To also produce a .bit, append:  write_bitstream -force output/itch.bit
#==============================================================================

set PART       "xc7a100tcsg324-1"
set TOP        "itch_synth_wrapper"
set TARGET_NS  10.0   ;# 100 MHz target period (ns)

# Resolve paths relative to this script so it runs from any cwd.
set SCRIPT_DIR [file normalize [file dirname [info script]]]
set REPO_ROOT  [file normalize [file join $SCRIPT_DIR ".."]]
set RTL_DIR    [file join $REPO_ROOT "rtl"]
set RPT_DIR    [file join $SCRIPT_DIR "reports"]
set OUT_DIR    [file join $SCRIPT_DIR "output"]
file mkdir $RPT_DIR
file mkdir $OUT_DIR

puts "=== fpga-itch5-parser Vivado build ==="
puts "    part   : $PART"
puts "    top    : $TOP"
puts "    target : $TARGET_NS ns (100 MHz)"
puts "    repo   : $REPO_ROOT"

#------------------------------------------------------------------------------
# 1. Read sources (package first — itch_pkg is imported by the others)
#------------------------------------------------------------------------------
read_verilog -sv [file join $RTL_DIR "itch_pkg.sv"]
read_verilog -sv [file join $RTL_DIR "itch_parser.sv"]
read_verilog -sv [file join $RTL_DIR "itch_synth_wrapper.sv"]
# itch_top.sv is the optional full ETH/UDP front-end; not the synth top here.
# It is included as a source so it elaborates/checks, but TOP drives synthesis.
read_verilog -sv [file join $RTL_DIR "itch_top.sv"]

read_xdc [file join $SCRIPT_DIR "arty-a7.xdc"]

#------------------------------------------------------------------------------
# 2. Synthesis
#------------------------------------------------------------------------------
synth_design -top $TOP -part $PART -flatten_hierarchy rebuilt
write_checkpoint -force [file join $OUT_DIR "post_synth.dcp"]
report_timing_summary -file [file join $RPT_DIR "timing_summary_synth.rpt"]
report_utilization    -file [file join $RPT_DIR "utilization_synth.rpt"]

#------------------------------------------------------------------------------
# 3. Optimize, place, route
#------------------------------------------------------------------------------
opt_design
place_design
phys_opt_design
route_design

#------------------------------------------------------------------------------
# 4. Post-route reports (the committed evidence)
#------------------------------------------------------------------------------
write_checkpoint -force [file join $OUT_DIR "$TOP.dcp"]
report_timing_summary -file [file join $RPT_DIR "timing_summary.rpt"]
report_utilization    -file [file join $RPT_DIR "utilization.rpt"]
report_drc            -file [file join $RPT_DIR "drc.rpt"]
report_timing -sort_by group -max_paths 10 -path_type summary \
    -file [file join $RPT_DIR "timing_worst_paths.rpt"]

#------------------------------------------------------------------------------
# 5. Headline: WNS at 100 MHz and the achieved Fmax (D1 best-passing-clock rule)
#------------------------------------------------------------------------------
set wns [get_property SLACK [get_timing_paths -max_paths 1 -nworst 1 -setup]]
set fmax_mhz "n/a"
if { $wns ne "" && $wns ne "NA" } {
    # Achieved period = target - WNS ; Fmax = 1000 / achieved_period_ns
    set achieved_ns [expr {$TARGET_NS - $wns}]
    if { $achieved_ns > 0 } {
        set fmax_mhz [format "%.1f" [expr {1000.0 / $achieved_ns}]]
    }
}
set fh [open [file join $RPT_DIR "clock_summary.txt"] w]
puts $fh "part            : $PART"
puts $fh "top             : $TOP"
puts $fh "target_period_ns: $TARGET_NS  (100.0 MHz)"
puts $fh "setup_WNS_ns    : $wns"
puts $fh "timing_met      : [expr {($wns ne {} && $wns >= 0) ? {YES} : {NO}}]"
puts $fh "achieved_Fmax   : $fmax_mhz MHz"
close $fh

puts "=== build complete ==="
puts "    setup WNS at 100 MHz : $wns ns"
puts "    achieved Fmax        : $fmax_mhz MHz"
puts "    reports in           : $RPT_DIR"
#==============================================================================
# NOTE (D1 ruling): if WNS < 0 at 100 MHz, timing is NOT met at 100 MHz. The
# achieved_Fmax above is the best-passing clock to report. For a 43-cycle FSM on
# Artix-7 -1, 100 MHz is expected to close comfortably (findings.md Q5), so a
# negative WNS would warrant investigating the byte_count/msg_buffer paths before
# relaxing the clock.
#==============================================================================
