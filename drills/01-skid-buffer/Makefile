TOP ?= skid_buffer
PERIOD ?= 10.0

SEED ?= 3.0

synth:
	vivado -mode batch -nojournal -nolog \
	-source ../../scripts/synth.tcl \
	-tclargs $(TOP) $(CURDIR) $(PERIOD)

sim:
	verilator --binary --sv --timing --Wall --Wno-fatal \
	$$(find rtl -name "*.sv") tb/$(TOP)_tb.sv \
	-top-module $(TOP)_tb
	./obj_dir/V$(TOP)_tb +SEED=$(SEED)

clean:
	rm -rf obj_dir
