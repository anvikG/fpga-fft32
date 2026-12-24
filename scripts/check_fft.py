#!/usr/bin/env python3
"""Bit-level check of fft32_core against NumPy.

  python3 scripts/check_fft.py gen     # write tb/vec_in.mem (random complex input)
  python3 scripts/check_fft.py check   # compare tb/vec_out.txt with np.fft.fft

The core divides by 2 in each of its 5 stages, so it returns X[k] / 32.
"""
import sys
import numpy as np

N = 32
SEED = 1
MAX_ERR_LSB = 4  # truncation in five fixed-point stages costs a few LSBs


def vectors():
    rng = np.random.default_rng(SEED)
    return rng.integers(-16000, 16000, (N, 2))


def gen():
    with open("tb/vec_in.mem", "w") as f:
        for re, im in vectors():
            f.write(f"{re & 0xFFFF:04x}{im & 0xFFFF:04x}\n")


def check():
    x = vectors()
    want = np.fft.fft(x[:, 0] + 1j * x[:, 1]) / N
    got = np.loadtxt("tb/vec_out.txt")
    got = got[:, 0] + 1j * got[:, 1]
    err = got - want
    worst = max(abs(err.real).max(), abs(err.imag).max())
    snr = 10 * np.log10((abs(want) ** 2).sum() / (abs(err) ** 2).sum())
    print(f"max error {worst:.2f} LSB, SNR {snr:.1f} dB")
    if worst > MAX_ERR_LSB:
        sys.exit("FAIL")
    print("PASS")


if __name__ == "__main__":
    {"gen": gen, "check": check}[sys.argv[1]]()
