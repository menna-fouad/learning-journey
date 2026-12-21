TOP ?= axi_lite_slave
PERIOD ?= 10.0

# directed or randomized
TB ?= $(TOP)_randomized_tb
BFM := rtl/axi_lite_pkg.sv tb/axi_lite_if.sv
SEED ?= 1

.PHONY: synth
synth:
	vivado -mode batch -nojournal -nolog \
	-source ../../scripts/synth.tcl \
	-tclargs $(TOP) $(CURDIR) $(PERIOD)

.PHONY: sim
sim:
	verilator --binary --sv --timing --assert \
	--Wall --Wno-fatal -Wno-PROCASSINIT -Wno-UNUSEDSIGNAL -Wno-BLKSEQ \
	$(BFM) $$(find rtl -name "*.sv" ! -name "axi_lite_pkg.sv") \
	../01-skid-buffer/rtl/skid_buffer.sv tb/$(TB).sv \
	-top-module $(TB)
	./obj_dir/V$(TB) +verilator+seed+$(SEED)

.PHONY: test_version
test_version:
	$(MAKE) sim TB=$(TOP)_directed_tb SEED=1
	$(MAKE) sim TB=$(TOP)_randomized_tb SEED=1
	$(MAKE) sim TB=$(TOP)_randomized_tb SEED=2
	$(MAKE) sim TB=$(TOP)_randomized_tb SEED=3

.PHONY: test
test:
	$(MAKE) test_version TOP=axi_lite_slave
	$(MAKE) test_version TOP=axi_lite_slave_buffered

.PHONY: clean
clean:
	rm -rf obj_dir
