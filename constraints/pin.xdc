## Pmod Header JA cho stepper_ip (IN1, IN2, IN3, IN4)
set_property -dict { PACKAGE_PIN G13   IOSTANDARD LVCMOS33 } [get_ports { step_out[0] }]; # JA1 -> IN1
set_property -dict { PACKAGE_PIN B11   IOSTANDARD LVCMOS33 } [get_ports { step_out[1] }]; # JA2 -> IN2
set_property -dict { PACKAGE_PIN A11   IOSTANDARD LVCMOS33 } [get_ports { step_out[2] }]; # JA3 -> IN3
set_property -dict { PACKAGE_PIN D12   IOSTANDARD LVCMOS33 } [get_ports { step_out[3] }]; # JA4 -> IN4
