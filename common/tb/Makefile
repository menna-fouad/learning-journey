TOP ?= axi4_mem_model
SEED ?= 1
RANDOM_LATENCY ?= 0
ERR_ENABLE ?= 0

.PHONY: sim test clean
sim:
	verilator --binary --sv --timing --assert \
		--Wall --Wno-fatal --Wno-BLKSEQ \
		-GRANDOM_LATENCY=$(RANDOM_LATENCY) \
		-GERR_ENABLE=$(ERR_ENABLE) \
		$(TOP).sv $(TOP)_tb.sv \
		-top-module $(TOP)_tb
	./obj_dir/V$(TOP)_tb +verilator+seed+$(SEED)

.PHONY: test
test: 
	$(MAKE) sim RANDOM_LATENCY=0 ERR_ENABLE=0
	$(MAKE) sim RANDOM_LATENCY=0 ERR_ENABLE=1
	$(MAKE) sim RANDOM_LATENCY=1 ERR_ENABLE=0
	$(MAKE) sim RANDOM_LATENCY=1 ERR_ENABLE=1

.PHONY: clean
clean:
	rm -rf obj_dir
