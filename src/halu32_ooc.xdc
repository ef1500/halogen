# Out-of-context constraints for halu32 on xc7a100tcsg324-1
# Starting clock: 4 ns (250 MHz). The build script works out fmax from the
# slack, so this only needs to be in the right neighbourhood.
create_clock -period 2.154 -name clk [get_ports clk]

# Treat a, b, c, op and en as coming from rising-edge registers, as they
# would inside a core.
set_input_delay -clock clk -max 0.000 [get_ports {a[*] b[*] c[*] op[*] en}]
set_input_delay -clock clk -min 0.478 [get_ports {a[*] b[*] c[*] op[*] en}]

# Output delays (result, zero, done, *_res) are set by the build script,
# switched by time_outputs at its top.
