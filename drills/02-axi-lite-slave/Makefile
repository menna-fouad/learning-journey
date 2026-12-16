TOP ?= axi_lite_slave
PERIOD ?= 10.0

SEED ?= 1.0

.PHONY: synth
synth:
	vivado -mode batch -nojournal -nolog \
	-source ../../scripts/synth.tcl \
	-tclargs $(TOP) $(CURDIR) $(PERIOD)

.PHONY: sim
sim:
	verilator --binary --sv --timing --assert \
	--Wall --Wno-fatal \
	$$(find rtl -name "*.sv") tb/$(TOP)_tb.sv \
	-top-module $(TOP)_tb
	./obj_dir/V$(TOP)_tb +verilator+seed+$(SEED)

.PHONY: clean
clean:
	rm -rf obj_dir
