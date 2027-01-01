DATA_W ?= 8
ACC_W ?= 32
VARIANT ?= 3

ifeq ($(VARIANT),1)
    TOP = mac_pe_a
else ifeq ($(VARIANT),2)
    TOP = mac_pe_b
else ifeq ($(VARIANT),3)
    TOP = mac_pe_c
else ifeq ($(VARIANT),4)
    TOP = mac_pe_d
else
    $(error Invalid VARIANT: $(VARIANT). Must be 1, 2, 3 or 4)
endif

TB = mac_pe_tb
PARAMS = -GDATA_W=$(DATA_W) -GACC_W=$(ACC_W) -GVARIANT=$(VARIANT)

PERIOD ?= 10.0
SEED ?= 1

.PHONY: sim vectors verilator_sim vivado_xsim test synth clean

sim:
ifeq ($(VARIANT),4)
	$(MAKE) vivado_xsim
else
	$(MAKE) verilator_sim
endif

vectors:
	python3 tb/gen_vectors.py

verilator_sim: vectors
	verilator --binary --sv --timing --assert \
		-Wall -Wno-fatal \
		$(PARAMS) rtl/$(TOP).sv tb/$(TB).sv \
		--top-module $(TB)
	./obj_dir/V$(TB) +verilator+seed+$(SEED)
	rm -f vectors.txt

vivado_xsim: vectors
	xvlog --sv rtl/mac_pe_*.sv tb/$(TB).sv
	xvlog "$(XILINX_VIVADO)/data/verilog/src/glbl.v"
	xelab $(TB) glbl \
		-L unisims_ver \
		-generic_top "DATA_W=$(DATA_W)" \
		-generic_top "ACC_W=$(ACC_W)" \
		-generic_top "VARIANT=$(VARIANT)" \
		-s mac_pe_sim
	xsim mac_pe_sim -runall
	rm -f vectors.txt

test:
	$(MAKE) sim VARIANT=1
	$(MAKE) sim VARIANT=2
	$(MAKE) sim VARIANT=3
	@if command -v xvlog >/dev/null 2>&1; then \
		$(MAKE) sim VARIANT=4; \
	else \
		echo "SKIP: Variant 4 requires Vivado XSIM"; \
	fi

synth:
	vivado -mode batch -nojournal -nolog \
		-source ../../scripts/synth.tcl \
		-tclargs $(TOP) $(CURDIR) $(PERIOD)

clean:
	rm -rf obj_dir tb/__pycache__ .Xil xsim.dir
	rm -f vectors.txt *.jou *.log *.pb
