TOP ?= skid_buffer
PERIOD ?= 10.0

SEED ?= 1

.PHONY: synth
synth:
	vivado -mode batch -nojournal -nolog \
	-source ../../scripts/synth.tcl \
	-tclargs $(TOP) $(CURDIR) $(PERIOD)

.PHONY: sim
sim:
	verilator --binary --sv --timing --assert --Wall \
	--Wno-fatal -Wno-BLKSEQ -Wno-PROCASSINIT \
	$$(find rtl -name "*.sv" ! -name skid_buffer_bypass.sv) tb/$(TOP)_tb.sv \
	-top-module $(TOP)_tb
	./obj_dir/V$(TOP)_tb +verilator+seed+$(SEED)

.PHONY: test
test:
	$(MAKE) sim SEED=1
	$(MAKE) sim SEED=2
	$(MAKE) sim SEED=3

.PHONY: clean
clean:
	rm -rf obj_dir
