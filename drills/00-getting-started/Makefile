# synthesis variables
TOP ?= dut
PERIOD ?= 10.0

# simulation variables
SEED ?= 1

.PHONY: synth
synth:
	vivado -mode batch -nojournal -nolog \
	-source ../../scripts/synth.tcl \
	-tclargs $(TOP) $(CURDIR) $(PERIOD)

.PHONY: sim
sim:
	verilator --binary --sv --timing --Wall --Wno-fatal \
	$$(find rtl -name "*.sv") tb/tb.sv \
	-top-module tb
	./obj_dir/Vtb +SEED=$(SEED)

.PHONY: test
test:
	$(MAKE) sim SEED=1
	$(MAKE) sim SEED=2
	$(MAKE) sim SEED=3

.PHONY: clean
clean:
	rm -rf obj_dir
