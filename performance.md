# Atari Jaguar: performance on the real console

Companion to SKILL.md (rules, Hardware and Pipeline sections refer to it).

Emulator speed says little: MAME models no bus contention, no DRAM page or ROM wait states and
none of the RISC wait states (a program at 60 fps in MAME can run at half speed on the console;
a 68000 program measured with half its time idle in MAME can lack time on the console). Measure
on the console, in jagrun (`--advise`, `--timeline`) or in JagMCP ([testing.md](testing.md)):

- **On-screen HUD** (a small bitmap object, debug build), refreshed every 60 VBlanks: game
  frames, drawn frames, % of the time the 68000 waits for the GPU, % of the time it is idle.
  Time a wait without a timer: at its start and end take `VBlank count * lines per frame +
  half-lines since the VBlank line` (VC & $7FF at $F00006; 525 half-lines NTSC, 625 PAL) and
  add the difference to a counter.
- **A build that draws nothing** (GPU idle, no pacing, only the HUD shown): its game-frame rate is
  the 68000's raw speed. Same speed as the normal build: the 68000 is the limit; much faster: the
  rendering's bus traffic starves the 68000 (or the 68000 waits for the GPU).
- **68000 bus starvation**: the OP, the GPU and the Blitter all outrank the 68000 on the bus
  (bus priorities under Hardware in SKILL.md); every GPU or Blitter access to main RAM steals
  68000 cycles. Keep
  RISC data in local RAM, read main RAM in longs/phrases, and do not let the 68000 busy-wait on
  RAM: `stop #$2000` until the next interrupt instead of a polling loop (Atari's Cinepak player:
  5-10 % less contention).
  **A GPU/DSP wait loop must read LOCAL RAM ONLY.** A main RAM load inside a polling loop (for
  example the next command of a queue read ahead while waiting for its head index) keeps the bus
  busy at RISC speed: the 68000 starves. On the console: black screen, the VBlank interrupt never
  taken; MAME showed nothing, JagMCP only a 40% slower 68000. Read the shared index in local RAM,
  and touch main RAM only once it says there is work.
- **Count accesses in MAME** to find what loads the bus: read/write taps on main RAM, ROM and
  RISC RAM, per frame (68000 reads from ROM are up to 10x slower than from DRAM).
- **RISC wait states**: estimate them offline from a MAME trace (Pipeline section of SKILL.md).
- **68000 cost model**: on the console a 68000 instruction costs about its BUS ACCESSES
  (instruction words + data words), internal cycles matter much less. Measured in JagMCP, in
  26.59 MHz ticks: `moveq` ~15, register-only instructions ~16 (one word fetch), memory operands
  45-90, ~40 on average: about 11k 68000 instructions per NTSC frame (443k ticks), half of what
  MAME runs (~21k). So: fewer words beats fewer cycles. Count them offline from a MAME trace
  (instruction length = next PC - PC on sequential steps, data size from the operands, RMW = 2 accesses, `rts`/`bsr` 2 stack words, `movem` 1-2
  per register) per routine and per instruction pattern, and attack the top patterns. Examples:
  the high byte of a word register through the stack (`move.w d1,-(a7)` / `move.b (a7)+,d7`:
  4 accesses) -> `move.w d1,d7` / `ror.w #8,d7` (2; `ror` keeps X, `lsr` does not); writing it
  `ror.w #8,d1` / `move.b src,d1` / `ror.w #8,d1` (3) instead of stack + `movem.w` (~8); no
  shared tail reached by `bra` in hot dispatchers (a taken branch refetches 2 words); `bra.w`
  (2 words) instead of `jmp abs.l` (3) when in range; skip calls whose preconditions fail late.
  rmac's `+o` optimisations change little (it already shortens branches).
- **Per-line 68000 loops** (raster effects, line-by-line state): keep the loop state in
  registers and write the state variables once after the loop, not on every line: a body of ~50
  instructions run on every display line can alone exceed the frame on the console. Publish a
  ring's write index to the GPU/DSP once per batch, not after every entry. A data-bound copy gains little from `movem` (~15%): send less data.
- **Move whole loops off the 68000**: a per-line loop that only reads tables and writes a
  command list or RAM moves well to the DSP main code (next to the I2S interrupt, GPU-style
  code at RISC speed): the 68000 fills a parameter block of longs in DSP RAM, writes GO = 1,
  waits (polling spaced by a `dbra` delay), the DSP writes results + STATUS, then GO = 0 (last).
  If the output buffer may fill up, the DSP stops after N bytes with STATUS = "need room", GO = 0,
  waits for GO != 0; the 68000 makes room and writes the new pointer then GO = 2. Write results
  that only matter at the end (state bytes) once at the end. Measured: one such loop, ~20% of the
  68000's time, gave +15% game speed.
- **Costs measured on silicon** (jaguar-tools, docs/cost-model.md; quiet bus, 26.59 MHz ticks):

  | Access | GPU (Tom) | DSP (Jerry) |
  |--------|-----------|-------------|
  | load from main RAM, until the value is there | 15 | 27 |
  | store to main RAM, bus held | 4 | 13 |
  | DRAM page change, extra | 2 | 2 |
  | load a long from the cartridge | 23 | - |

  Blitter, phrase mode, per long: main RAM to main RAM 5.6; main RAM to GPU RAM 2.6 through the
  +$8000 window, 3.6 at its own address; to or from DSP RAM 13.8.
- **Display cost**: the OP is served before the 68000 and the GPU. Large or scaled bitmaps,
  overlapping layers and bitmaps read from ROM slow everything else down, in the display lines
  only: heavy 68000 work goes to the VBlank or below the picture.
