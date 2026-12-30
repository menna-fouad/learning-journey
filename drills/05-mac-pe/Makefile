DATA_W ?= 8
ACC_W ?= 32
VARIANT ?= 3

ifeq ($(VARIANT),1)
    TOP = mac_pe_a
else ifeq ($(VARIANT),2)
    TOP = mac_pe_b
else ifeq ($(VARIANT),3)
    TOP = mac_pe_c
else
    $(error Invalid VARIANT: $(VARIANT). Must be 1, 2 or 3)
endif

TB = mac_pe_tb
PARAMS = -GDATA_W=$(DATA_W) -GACC_W=$(ACC_W) -GVARIANT=$(VARIANT)

PERIOD ?= 10.0
SEED ?= 1

.PHONY: sim test synth clean

sim:
	python3 tb/gen_vectors.py
	verilator --binary --sv --timing --assert \
		--Wall --Wno-fatal \
		$(PARAMS) rtl/$(TOP).sv tb/$(TB).sv \
		--top-module $(TB)
	./obj_dir/V$(TB) +verilator+seed+$(SEED)
	rm -f vectors.txt

test:
	$(MAKE) sim VARIANT=1
	$(MAKE) sim VARIANT=2
	$(MAKE) sim VARIANT=3

synth:
	vivado -mode batch -nojournal -nolog \
		-source ../../scripts/synth.tcl \
		-tclargs $(TOP) $(CURDIR) $(PERIOD)

clean:
	rm -rf obj_dir tb/__pycache__
	rm -f vectors.txt