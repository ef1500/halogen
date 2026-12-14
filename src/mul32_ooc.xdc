# Out-of-context constraints for mul32 on xc7a100tcsg324-1
# Starting clock: 4 ns (250 MHz). build.tcl works out fmax from the slack,
# so this only needs to be in the right neighbourhood.
create_clock -period 4.000 -name clk [get_ports clk]

# Treat a, b, c and en as coming from rising-edge registers and the results as
# going to rising-edge registers, as they would inside a core.
set_input_delay -clock clk -max 0.000 [get_ports {a[*] b[*] c[*] en}]
set_input_delay -clock clk -min 0.478 [get_ports {a[*] b[*] c[*] en}]