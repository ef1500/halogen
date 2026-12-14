<div align="center">

<h1>Halogen</h1>

<p>
<b>Christopher J. Cole</b><br>
South Dakota School of Mines &amp; Technology
</p>

<p><i>A pipelined ALU for heavy computations that hits 400.2MHz on out-of-context builds (Artix-7 100T)</i></p>

</div>

Halogen is the "heavy" half of a 32-bit ALU, written in VHDL-2008. It handles the operations that are too slow for a single-cycle ALU: multiply, fused multiply-add, carryless multiply, and population count. Each unit is fully pipelined, so a new operation can start every clock cycle.

## Highlights

- **400.2 MHz on a -1 speed grade Artix-7.** The limiting path has zero levels of logic: it runs from an output register straight to an output port. The DSP48E1 blocks themselves stop at 464.3 MHz.
- **The multiplier uses no LUTs.** It is built from four DSP48E1s and 360 flip-flops, and on its own it runs at 464.3 MHz, the fastest those DSPs can be clocked.
- **FMA costs no extra DSPs or cycles.** `a*b + c` uses the same four cascaded DSP48E1s as a plain multiply. `c` enters through the first DSP's spare C input, and is zero for ordinary multiplies.
- **One multiplier covers every signedness.** Operands are extended to 33 bits, so signed, unsigned, and mixed multiplies share one datapath.
- **Carryless multiply has one LUT between registers.** A five-level XOR tree folds 32 partial products into a 63-bit product, using no DSPs. On its own it reaches 634.9 MHz.
- **Popcount takes 35 LUTs.** Each stage is built from 6-input lookup tables to match the FPGA's LUT6. This replaced a 3:2 compressor tree and is 42% faster, 27% smaller, and one cycle shorter.
- **Most opcodes follow RISC-V.** For multiply, carryless multiply, and the planned divide group, the low three opcode bits match the `funct3` field of the corresponding RISC-V instructions. The four FMA operations are custom, since RISC-V has no standard integer FMA, and popcount has its own opcode too.

## Operations

| `op` | Operation | Result | Operand signs | Unit |
|:---:|---|---|---|:---:|
| `0000` | mul | low 32 bits of `a*b` | any | MUL |
| `0001` | mulh | high 32 bits of `a*b` | signed × signed | MUL |
| `0010` | mulhsu | high 32 bits of `a*b` | signed × unsigned | MUL |
| `0011` | mulhu | high 32 bits of `a*b` | unsigned × unsigned | MUL |
| `0100` | fmal | low 32 bits of `a*b + c` | any | MUL |
| `0101` | fmah | high 32 bits of `a*b + c` | signed × signed + signed | MUL |
| `0110` | fmahu | high 32 bits of `a*b + c` | unsigned × unsigned + unsigned | MUL |
| `0111` | fmahsu | high 32 bits of `a*b + c` | unsigned × signed + signed | MUL |
| `1000` | popcnt | number of ones in `a` | n/a | POPCNT |
| `1001` | clmul | carryless product, bits 31..0 | n/a | CLMUL |
| `1010` | clmulr | carryless product, bits 62..31 | n/a | CLMUL |
| `1011` | clmulh | carryless product, bits 63..32 | n/a | CLMUL |
| `11xx` | div, divu, rem, remu | not implemented | | |

The FMA operations are integer, not floating point. `mulhsu` treats `a` as signed, while `fmahsu` treats `b` as signed.

## Latency

Cycles are counted from the clock edge that captures the operands. Times are at 400.2 MHz (2.499 ns).

| Unit | Unit alone | Through `halu32` | Time through `halu32` | Throughput |
|---|:---:|:---:|:---:|:---:|
| MUL / FMA | 7 | 8 | 20.0 ns | 1 per cycle |
| CLMUL | 5 | 6 | 15.0 ns | 1 per cycle |
| POPCNT | 4 | 5 | 12.5 ns | 1 per cycle |

The extra cycle is the output register. `zero` arrives one cycle after the `result` it describes.

**Several operations can run at once, and finish at once.** This is by design: Halogen accepts one operation per cycle, and the three units work independently, so up to three results can arrive in the same cycle. For example, a multiply started at cycle 0, a carryless multiply at cycle 2, and a popcount at cycle 3 all finish at cycle 8.

Each unit has its own `done` bit and result bus, so no result is lost or delayed:

| `done` bit | Unit | Bus |
|:---:|---|---|
| 2 | MUL / FMA | `mul_res` |
| 1 | POPCNT | `pop_res` |
| 0 | CLMUL | `clm_res` |

The shared `result` bus is a convenience for when only one unit finishes. It is the OR of all three buses, so it (and `zero`) is only valid when exactly one `done` bit is set.

`en` is a global clock enable: holding it low freezes the whole pipeline.

## Timing

All results are post-route, out-of-context builds for `xc7a100tcsg324-1` in Vivado 2026.1.

### Full ALU (`halu32`)

| Metric | Value |
|---|---:|
| **Fmax** | **400.2 MHz** |
| Minimum period | 2.499 ns |
| Constrained period | 2.154 ns (464.3 MHz) |
| Worst setup slack at the constrained period | -0.345 ns |
| Worst setup slack, re-timed at 2.499 ns | 0.000 ns |
| Worst hold slack, register to register | +0.096 ns |
| Worst hold slack, including input ports | -0.024 ns (3 endpoints) |
| DSP48E1 minimum period | 2.154 ns (464.3 MHz) |
| Critical path | `clm_reg` → `clm_res[10]`, 0 logic levels |
| Critical path delay | 1.491 ns (0.518 logic + 0.973 routing) |

The design was deliberately over-constrained to the DSP48E1's limit, so the negative setup slack is expected. The negative hold slack is only on paths from input ports, which have no real source register in an out-of-context build.

### Individual units

| Unit | Version | Pipeline stages | Fmax | Min period | Setup slack | Hold slack | Critical path delay | Logic levels |
|---|---|:---:|---:|---:|---:|---:|---:|:---:|
| MUL / FMA | **4 × DSP48E1 (used)** | **7** | **464.3 MHz** | 2.154 ns | 2.010 ns | -0.024 ns | 1.283 ns | 0 |
| CLMUL | **single edge (used)** | **5** | **634.9 MHz** | 1.575 ns | 2.425 ns | 0.037 ns | 1.520 ns | 1 |
| CLMUL | alternating edge | 5 (3 cycles) | 337.6 MHz | 2.962 ns | 0.519 ns | 0.144 ns | 1.426 ns | 1 |
| POPCNT | **LUT6 tables (used)** | **4** | **556.2 MHz** | 1.798 ns | 2.202 ns | 0.100 ns | 1.746 ns | 1 |
| POPCNT | 3:2 compressor tree | 5 | 391.8 MHz | 2.552 ns | 1.448 ns | 0.120 ns | 2.549 ns | 2 |

Units were constrained at 4.000 ns. Their output ports were not timed, so these figures are not directly comparable with the full ALU. The CLMUL and POPCNT figures are also path limits only, and a real clock network may not run that fast.

MUL is limited by the DSP48E1's own 2.154 ns minimum period, not by its wiring: its slowest path needs only 1.990 ns (502.5 MHz). Its negative hold slack is on paths from input ports, as in the full ALU; register to register, the worst is +0.097 ns.

The stage counts are uneven by design. Halogen is being built for [Zoltraak Z10k](https://github.com/ef1500/zoltraak-z10k), a 3-wide, nonstandard out-of-order RISC-V core that uses chain commit. Results there can finish out of order, so the shorter units are not padded to match the 7-stage multiplier. Each unit has its own `done` bit and result bus, so a 4-stage popcount can deliver its result while an older multiply is still in flight. Inside `halu32`, every unit gains one more stage for the output register.

### How Fmax is calculated

For each of the 2,000 worst setup paths, with clock period `T`, path requirement `R`, and slack `s`:

```
P = (R - s) * T / R        Fmax = 1000 / max(P)   [MHz, ns]
```

Scaling by `T / R` handles half-cycle paths, which the alternating-edge CLMUL needs. The routed design is then re-timed at the calculated period to check that worst setup slack is zero.

## Resource usage

| Design | LUTs | Flip-flops | Slices | DSP48E1 | Block RAM |
|---|---:|---:|---:|---:|---:|
| **`halu32` (full ALU)** | **1,146** (1.81%) | **1,663** (1.31%) | **418** (2.64%) | **4** (1.67%) | **0** |
| MUL / FMA | 0 | 360 | 65 | 4 | 0 |
| CLMUL, single edge (used) | 723 | 1,121 | 256 | 0 | 0 |
| CLMUL, alternating edge | 723 | 1,121 | 327 | 0 | 0 |
| POPCNT, LUT6 tables (used) | 35 | 43 | 10 | 0 | 0 |
| POPCNT, 3:2 compressor tree | 48 | 66 | 17 | 0 | 0 |

Percentages are of the whole XC7A100T.

## Design experiments

**Clocking CLMUL on both edges.** Setting `ALT_EDGE` makes every other tree level latch on the falling edge, cutting latency from 5 cycles to 3. Each level then has only half a period to settle, so Fmax drops by almost half. It loses even on total time:

| CLMUL version | Cycles | Min period | Total latency |
|---|:---:|---:|---:|
| Single edge | 5 | 1.575 ns | **7.9 ns** |
| Alternating edge | 3 | 2.962 ns | 8.9 ns |

**Rebuilding POPCNT around LUT6.** The first version was a tree built on 3:2 compressors. The current one uses four lookup stages:

| POPCNT version | Cycles | Fmax | LUTs | Flip-flops |
|---|:---:|---:|---:|---:|
| 3:2 compressor tree | 5 | 391.8 MHz | 48 | 66 |
| LUT6 tables | **4** | **556.2 MHz** | **35** | **43** |

## Verification

Simulated in GHDL 6.0.0 against behavioral models, using the Xilinx DSP48E1 simulation model.

| Design | Stimulus | Errors |
|---|---|---:|
| `mul32` | 512 edge-case + 20,000 random vectors | 0 |
| `popcnt32` | 8 fixed + 2,000 random vectors | 0 |
| `clmul32`, single edge | 20,000 vectors | 0 |
| `clmul32`, alternating edge | 20,000 vectors | 0 |
| `halu32`, `LAT_CLMUL = 5` | 30,000 random operations, one per cycle | 0 |
| `halu32`, `LAT_CLMUL = 3` (mismatched) | 30,000 random operations, one per cycle | 8,074 |

The testbenches are not in this repository yet.

## Repository layout

| Path | Contents |
|---|---|
| `src/halu32.vhdl` | Top level: decode, status pipeline, result buses |
| `src/mul32.vhdl` | Multiplier and FMA |
| `src/clmul32.vhdl` | Carryless multiplier |
| `src/xorpress.vhdl` | XOR cell used by the carryless multiplier |
| `src/popcnt32.vhdl` | Population count |
| `src/register.vhdl` | Generic register used throughout |
| `src/tripress.vhdl` | 3:2 compressor from the earlier popcount, now unused |
| `src/*_ooc.xdc` | Out-of-context timing constraints |
| `tcl/` | Vivado build and Fmax scripts |
| `tools/` | Scripts for GHDL simulation and remote Vivado builds |
| `timing/` | Vivado reports and logs |

Some report folder names are misleading: `timing/clmul32/out_alt_edge` and `out_alt_edge_false` both hold the **single-edge** build, while `out` and `out_dual_edge` hold the **alternating-edge** one. In `timing/popcnt32`, `out` is the current design and `out_1` is the compressor tree. `timing/halu32_lat5` is the current full-ALU build; `halu32_lat3` is an earlier one with the mismatched `LAT_CLMUL = 3`.

## Roadmap

- Signed and unsigned division and remainder (`11xx`)
- Integration into [Zoltraak-Z10k](https://github.com/ef1500/zoltraak-z10k)