TOP ?= sync_fifo
PERIOD ?= 10.0

TB ?= $(TOP)_tb
SEED ?= 1

.PHONY: synth
synth:
	vivado -mode batch -nojournal -nolog \
	-source ../../scripts/synth.tcl \
	-tclargs $(TOP) $(CURDIR) $(PERIOD)

.PHONY: sim
sim:
	verilator --binary --sv --timing --assert \
	--Wall --Wno-fatal \
	$$(find rtl -name "*.sv") tb/$(TB).sv \
	-top-module $(TB)
	./obj_dir/V$(TB) +verilator+seed+$(SEED)

.PHONY: clean
clean:
	rm -rf obj_dir