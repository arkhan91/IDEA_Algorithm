# Digilent Zybo, XC7Z010-1CLG400C

set_property -dict {PACKAGE_PIN L16 IOSTANDARD LVCMOS33} [get_ports clk]
create_clock -period 8.000 -name sys_clk -waveform {0.000 4.000} [get_ports clk]

# BTN0 is active high and is converted to the core's active-low reset.
set_property -dict {PACKAGE_PIN R18 IOSTANDARD LVCMOS33} [get_ports reset_button]

# J9/Pmod JE is a 3.3 V USB-UART adapter connection:
# adapter TX -> J9/JE1/V12 (FPGA RX)
# adapter RX <- J9/JE2/W16 (FPGA TX)
# adapter GND -> J9/Pmod ground
set_property -dict {PACKAGE_PIN V12 IOSTANDARD LVCMOS33} [get_ports pmod_uart_rx_in]
set_property -dict {PACKAGE_PIN W16 IOSTANDARD LVCMOS33 SLEW SLOW} \
    [get_ports pmod_uart_tx_out]

set_property -dict {PACKAGE_PIN M14 IOSTANDARD LVCMOS33} [get_ports busy_led]

set_property BITSTREAM.GENERAL.COMPRESS TRUE [current_design]
