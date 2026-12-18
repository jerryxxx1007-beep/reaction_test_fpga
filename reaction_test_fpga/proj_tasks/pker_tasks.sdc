# 50 MHz system clock (DE2-115 oscillator on PIN_Y2)
create_clock -name CLOCK_50 -period 20.000 [get_ports {CLOCK_50}]

# The push buttons and slide switches are asynchronous: no timing analysis
# paths are needed for them (they are all synchronised inside the design).
set_false_path -from [get_ports {KEY0 KEY1 KEY2 KEY3 SW0 SW1 SW14 SW15 SW16 SW17}]
derive_clock_uncertainty
