# Out-of-context build of popcnt32 for Artix-7 100T, with fmax report
# Run: vivado -mode batch -source build.tcl

set part xc7a100tcsg324-1
set top  popcnt32
file mkdir out

read_vhdl -vhdl2008 {tripress.vhdl register.vhdl popcnt32.vhdl}
read_xdc popcnt32_ooc.xdc

# alt edge true
# synth_design -top $top -part $part -mode out_of_context
#alt edge false attempts
#synth_design -top $top -part $part -mode out_of_context -generic ALT_EDGE=false
synth_design -top $top -part $part -mode out_of_context -generic ALT_EDGE=true -shreg_min_size 100
report_utilization -file out/synth_util.rpt

opt_design
place_design
phys_opt_design
route_design

report_utilization    -file out/util.rpt
report_timing_summary -max_paths 10 -report_unconstrained -file out/timing.rpt
report_timing -setup -max_paths 20 -nworst 1 -file out/critical_paths.rpt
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

set f [open out/fmax.rpt w]
foreach ch [list stdout $f] {
    puts $ch "==================== popcnt32 / $part ===================="
    puts $ch [format "Constrained period T : %.3f ns (%.1f MHz)" $T [expr {1000.0/$T}]]
    puts $ch [format "WNS (setup)          : %.3f ns" $wns]
    puts $ch [format "WHS (hold)           : %.3f ns" $whs]
    if {$crit ne ""} {
        puts $ch [format "Critical path        : %s -> %s" \
            [get_property STARTPOINT_PIN $crit] [get_property ENDPOINT_PIN $crit]]
        puts $ch [format "  requirement %.3f ns, slack %.3f ns, data path %.3f ns" \
            [get_property REQUIREMENT $crit] [get_property SLACK $crit] \
            [get_property DATAPATH_DELAY $crit]]
        puts $ch [format "Min period P_min     : %.3f ns" $P_min]
        puts $ch [format "fmax                 : %.1f MHz" [expr {1000.0/$P_min}]]
    }
    puts $ch "========================================================="
}
close $f

# Check: re-time the routed design at P_min. WNS should come out near 0.
# Removed:
#         set_output_delay -clock clk 0.000 [get_ports {clmull[*] clmulh[*] clmulr[*]}]
# was right after line 90.
if {$P_min > 0} {
    if {[catch {
        create_clock -period [format %.3f $P_min] -name clk [get_ports clk]
        set_input_delay  -clock clk 0.000 [get_ports {a[*] en}]
        report_timing_summary -max_paths 10 -file out/timing_at_fmax.rpt
        set chk [get_property SLACK [get_timing_paths -setup -max_paths 1]]
        set f [open out/fmax.rpt a]
        foreach ch [list stdout $f] {
            puts $ch [format "Re-timed at P_min    : WNS %.3f ns" $chk]
        }
        close $f
    } err]} { puts "fmax re-check skipped: $err" }
}