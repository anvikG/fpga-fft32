# Needs Icarus Verilog, Python 3 and NumPy.
RTL = rtl/fft32_core.v rtl/tdp_ram.v

test: core top

core:
	python3 scripts/check_fft.py gen
	iverilog -g2005-sv -o build_core tb/tb_fft32_core.v $(RTL)
	vvp build_core
	python3 scripts/check_fft.py check

top:
	iverilog -g2005-sv -o build_top tb/tb_fft32_top.v rtl/fft32_top.v $(RTL)
	vvp build_top

clean:
	rm -f build_* tb/vec_in.mem tb/vec_out.txt

.PHONY: test core top clean
