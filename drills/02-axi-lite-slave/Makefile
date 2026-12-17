TOP ?= axi_lite_slave
PERIOD ?= 10.0

# directed or randomized
TB ?= $(TOP)_randomized_tb
BFM := tb/axi_lite_pkg.sv tb/axi_lite_if.sv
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
	$(BFM) $$(find rtl -name "*.sv") tb/$(TB).sv \
	-top-module $(TB)
	./obj_dir/V$(TB) +verilator+seed+$(SEED)

.PHONY: clean
clean:
	rm -rf obj_dir
