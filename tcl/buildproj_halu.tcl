# Out-of-context build of halu32 for Artix-7 100T, with fmax report
# Run: vivado -mode batch -source buildproj_halu32.tcl [-tclargs <clmul latency>]

set part xc7a100tcsg324-1
set top  halu32
# clmul32's latency in cycles: must match the real unit.
# build_halu.bat passes it with -tclargs; 5 if run without one.
set lat_clmul 5
if {[info exists argv] && [llength $argv] > 0} { set lat_clmul [lindex $argv 0] }
# 1: time result/zero/done/*_res as if they go straight into a register in
#    the core (the OR and the zero compare are then on timed paths).
# 0: leave outputs unconstrained, as in the other unit builds.
set time_outputs 1
file mkdir out

# DSP48E1 comes from Vivado's built-in unisim library: nothing to read for it
read_vhdl -vhdl2008 {register.vhdl xorpress.vhdl clmul32.vhdl popcnt32.vhdl mul32.vhdl halu32.vhdl}
read_xdc halu32_ooc.xdc

# mul32 has no ALT_EDGE generic. -shreg_min_size keeps the operand delay
# lines as flip-flops instead of SRLs (an SRL's clock-to-out is much slower).
# -keep_equivalent_registers stops synthesis merging the per-pin copies of
# the sign bits back into one high-fanout flip-flop.
synth_design -top $top -part $part -mode out_of_context -shreg_min_size 100 \
    -keep_equivalent_registers -generic LAT_CLMUL=$lat_clmul
report_utilization -file out/synth_util.rpt

proc constrain_outputs {} {
    set outs [get_ports {result[*] zero done[*] mul_res[*] pop_res[*] clm_res[*]}]
    set_output_delay -clock clk -max 0.000 $outs
    set_output_delay -clock clk -min 0.000 $outs
}
if {$time_outputs} { constrain_outputs }

opt_design
place_design
phys_opt_design
route_design

report_utilization    -file out/util.rpt
report_timing_summary -max_paths 10 -report_unconstrained -file out/timing.rpt
report_timing -setup -max_paths 20 -nworst 1 -file out/critical_paths.rpt
report_pulse_width    -file out/pulse_width.rpt
write_checkpoint -force out/routed.dcp

# ---------------------------------------------------------------------------
# fmax
#   T     : constrained clock period, ns
#   R     : a path's requirement, ns (T for rise->rise, T/2 for rise<->fall)
#   slack : that path's setup slack, ns
#   R - slack is the time the path actually needs. Scaling by T/R turns it
#   into the full clock period that path needs: P = (R - slack) * T / R.
#   P_min = the largest P over all paths; fmax = 1000 / P_min (MHz).
# ---------------------------------------------------------------------------
# Stop with a clear message if nothing survived to be timed
if {[llength [get_cells -hier -filter {IS_PRIMITIVE}]] == 0 || \
    [llength [get_timing_paths -setup -max_paths 1]] == 0} {
    set f [open out/fmax.rpt w]
    foreach ch [list stdout $f] {
        puts $ch "NO TIMING PATHS: the routed design is empty or has no register-to-register paths."
        puts $ch "Check the synthesis log for 'does not have driver' / 'unconnected or has no load':"
        puts $ch "logic that drives no output port is trimmed away."
    }
    close $f
    return
}

set T [get_property PERIOD [get_clocks clk]]
set P_min 0.0
set crit  ""
foreach p [get_timing_paths -setup -max_paths 2000 -nworst 1] {
    set R [get_property REQUIREMENT $p]
    set s [get_property SLACK $p]
    if {$R eq "" || $s eq "" || $R <= 0} { continue }
    set P [expr {($R - $s) * $T / $R}]
    if {$P > $P_min} { set P_min $P; set crit $p }
}

set wns [get_property SLACK [get_timing_paths -setup -max_paths 1]]
set whs [get_property SLACK [get_timing_paths -hold  -max_paths 1]]
# Hold between registers inside the unit only. Paths from input ports are
# out-of-context artifacts: the port has no clock-tree delay of its own.
set whs_int "n/a"
set hp [get_timing_paths -hold -max_paths 1 -from [all_registers] -to [all_registers]]
if {[llength $hp]} { set whs_int [get_property SLACK $hp] }

# Minimum periods of the clocked cells themselves (DSP48E1, BRAM, BUFG ...).
# These are pulse-width checks, not paths, so P_min above never sees them.
proc min_period_limit {} {
    set worst 0.0
    set cell  ""
    foreach line [split [report_pulse_width -return_string] "\n"] {
        if {[regexp {^Min Period\s+\S+\s+(\S+)\s+\S+\s+([0-9.]+)} $line -> lib req]} {
            if {$req > $worst} { set worst $req; set cell $lib }
        }
    }
    return [list $worst $cell]
}
lassign [min_period_limit] P_cell cell_lim
set P_unit [expr {max($P_min, $P_cell)}]

set f [open out/fmax.rpt w]
foreach ch [list stdout $f] {
    puts $ch "==================== halu32 / $part ===================="
    puts $ch [format "Constrained period T : %.3f ns (%.1f MHz)" $T [expr {1000.0/$T}]]
    puts $ch [format "WNS (setup)          : %.3f ns" $wns]
    puts $ch [format "WHS (hold)           : %.3f ns" $whs]
    if {$whs_int ne "n/a"} {
        puts $ch [format "WHS reg->reg         : %.3f ns" $whs_int]
    }
    if {$crit ne ""} {
        puts $ch [format "Critical path        : %s -> %s" \
            [get_property STARTPOINT_PIN $crit] [get_property ENDPOINT_PIN $crit]]
        puts $ch [format "  requirement %.3f ns, slack %.3f ns, data path %.3f ns" \
            [get_property REQUIREMENT $crit] [get_property SLACK $crit] \
            [get_property DATAPATH_DELAY $crit]]
        puts $ch [format "Min period P_min     : %.3f ns" $P_min]
        puts $ch [format "fmax (paths)         : %.1f MHz" [expr {1000.0/$P_min}]]
        if {$P_cell > 0} {
            puts $ch [format "Cell min period      : %.3f ns (%s)" $P_cell $cell_lim]
        }
        puts $ch [format "fmax (unit)          : %.1f MHz" [expr {1000.0/$P_unit}]]
    }
    puts $ch "========================================================="
}
close $f

# Check: re-time the routed design at P_min. WNS should come out near 0.
# The DSP48E1 and the clock tree also have a minimum period of their own
# (pulse-width checks, not setup paths), so they are not in P_min above.
# out/pulse_width_at_fmax.rpt shows whether they pass at P_min.
if {$P_min > 0} {
    if {[catch {
        create_clock -period [format %.3f $P_min] -name clk [get_ports clk]
        set_input_delay  -clock clk -max 0.000 [get_ports {a[*] b[*] c[*] op[*] en}]
        set_input_delay  -clock clk -min 0.478 [get_ports {a[*] b[*] c[*] op[*] en}]
        if {$time_outputs} { constrain_outputs }
        report_timing_summary -max_paths 10 -file out/timing_at_fmax.rpt
        report_pulse_width    -file out/pulse_width_at_fmax.rpt
        set chk [get_property SLACK [get_timing_paths -setup -max_paths 1]]
        set f [open out/fmax.rpt a]
        foreach ch [list stdout $f] {
            puts $ch [format "Re-timed at P_min    : WNS %.3f ns" $chk]
        }
        close $f
    } err]} { puts "fmax re-check skipped: $err" }
}