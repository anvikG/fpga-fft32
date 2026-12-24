#!/usr/bin/env python3
"""gen_twiddle.py: twiddle-factor ROM for a 32-point FFT.
W_32^k = cos(2*pi*k/32) - j*sin(2*pi*k/32), k = 0..15, Q1.15.
Each line of twiddle.mem = {cos[15:0], -sin[15:0]} as 8 hex digits."""
import math
N = 32
def q15(x):
    v = int(round(x * 32767))
    return max(-32768, min(32767, v)) & 0xFFFF
with open("mem/twiddle.mem", "w") as f:
    for k in range(N // 2):
        c = q15(math.cos(2 * math.pi * k / N))
        s = q15(-math.sin(2 * math.pi * k / N))
        f.write(f"{c:04x}{s:04x}\n")
print("wrote mem/twiddle.mem")

# one-cycle sine table for the fft32_top signal generator
with open("mem/sin32.mem", "w") as f:
    for i in range(N):
        f.write(f"{q15(math.sin(2 * math.pi * i / N)):04x}\n")
print("wrote mem/sin32.mem")
