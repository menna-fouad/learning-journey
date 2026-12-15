TOP ?= skid_buffer
PERIOD ?= 10.0

SEED ?= 1

synth:
	vivado -mode batch -nojournal -nolog \
	-source ../../scripts/synth.tcl \
	-tclargs $(TOP) $(CURDIR) $(PERIOD)

sim:
	verilator --binary --sv --timing --assert --Wall \
	--Wno-fatal -Wno-BLKSEQ -Wno-PROCASSINIT \
	$$(find rtl -name "*.sv") tb/$(TOP)_tb.sv \
	-top-module $(TOP)_tb
	./obj_dir/V$(TOP)_tb +verilator+seed+$(SEED) +SEED=$(SEED)

clean:
	rm -rf obj_dir
