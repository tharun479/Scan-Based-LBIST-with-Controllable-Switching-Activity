## Vivado XDC Constraints for MIPS32 Scan LBIST (xc7z010 / xa7z010clg400)
## 100 MHz Test Clock (10.0 ns period)
create_clock -period 10.000 -name clk -waveform {0.000 5.000} [get_ports clk]

## Default I/O Standard
set_property IOSTANDARD LVCMOS33 [get_ports *]
