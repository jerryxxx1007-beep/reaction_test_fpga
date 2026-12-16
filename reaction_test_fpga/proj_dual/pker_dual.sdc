create_clock -name CLOCK_50 -period 20.000 [get_ports CLOCK_50]
derive_clock_uncertainty
set_false_path -from [get_ports {KEY0 KEY1 KEY2 KEY3 SW0 SW1}]
