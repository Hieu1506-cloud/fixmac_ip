

proc generate {drv_handle} {
	xdefine_include_file $drv_handle "xparameters.h" "pwm_ip" "NUM_INSTANCES" "DEVICE_ID"  "C_S3_AXI_BASEADDR" "C_S3_AXI_HIGHADDR"
}
