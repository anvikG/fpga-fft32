# 32-point FFT processor in Verilog

A radix-2 decimation-in-time FFT that finishes a 32-point transform in **96 clock cycles** using a single butterfly.

## Design

- **One butterfly, reused 80 times** (5 stages of 16). It needs four real multiplications, each written to map to one DSP48 slice.
- **Two dual-port RAM banks in ping-pong.** Each stage reads from one bank while writing to the other, so there is no read/write conflict.
- **16-bit fixed point (Q1.15).** Every stage divides by 2, so the output is `X[k] / 32` and cannot overflow.
- **Bit reversal on load**, so the output comes out in natural order.

```
VIO (two tone bins) -> signal generator -> fft32_core -> ILA (spectrum)
```

## Results

| Check | Result |
|---|---|
| Transform time | 96 cycles (0.96 us at 100 MHz) |
| Random complex input against NumPy | Largest error 2.03 LSB, SNR 65.7 dB |
| Two-tone system test | Peaks only at the expected bins, 5 of 5 frames |

Reproduce these with Icarus Verilog, Python 3 and NumPy:

```
make test
```

## Files

| Path | Contents |
|---|---|
| `rtl/fft32_core.v` | FFT core: addressing, butterfly, control |
| `rtl/tdp_ram.v` | Dual-port RAM |
| `rtl/fft32_top.v` | Test-signal generator, core and magnitude estimate |
| `rtl/fft32_board.v` | Board top level with VIO and ILA |
| `scripts/gen_twiddle.py` | Twiddle-factor and sine tables |
| `scripts/check_fft.py` | NumPy comparison |

For hardware, generate the `vio_0` and `ila_0` IP in Vivado with the settings listed in `fft32_board.v`, copy the `.mem` files into the project, and add a constraints file for your board.
