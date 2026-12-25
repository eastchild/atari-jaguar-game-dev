# Atari Jaguar: testing and debugging

Companion to SKILL.md (rule numbers refer to its "Real hardware rules").

## Which tool for what

1. After every change: jagrun, NTSC and PAL, `--dirty-start 7 --audit --shot`, and look at the picture.
2. Game logic over many frames: jagrun `--agent` or Virtual Jaguar 3.x, scripted.
3. Rendering changes: picture-by-picture comparison. Speed: jagrun `--advise`, JagMCP to confirm.
4. Before a release: whole-game runs, JagMCP through the BIOS, then the real console.

When two emulators disagree, neither is right by default: find the cause (a misaligned object, a
register never written, a race between processors), it is nearly always a bug in the ROM.

## jagemu / jagrun (timing measured on silicon, fast enough for daily use)

Free tools: https://github.com/budfolk/jaguar-tools (`bin/jagemu` window, `bin/jagrun` command line,
`docs/agent.md` = session reference, `docs/cost-model.md` = measured costs). No BIOS needed.

```
jagrun game.j64 --frames 300 --dirty-start 7 --audit --shot ntsc.png --pad 60:right+down,90:none
jagrun game.j64 --frames 300 --dirty-start 7 --audit --shot pal.png --pal
```

- `--dirty-start SEED`: RAM and registers start random, as on the console. Try 2 or 3 seeds.
- `--audit`: reads of RAM never written, Blitter registers never set, odd accesses, hardware bugs...
  `--dev N`: the first N hardware bugs triggered. `--coverage`: Blitter/OP setups the emulator was
  not checked for on silicon (test those on the console first).
- `--advise N`: what limits the frame rate; `--timeline N`: who works when, ISR lengths included.
- `--wav FILE` records the sound; `--break CPU:ADDR`, `--break-mem ADDR,LEN,w`, `--dump-hw`.
- Exact mode runs ~50 fields per second; `--super` is faster but gives approximate timing and no
  pipeline bugs: use it to reach a place, not to judge speed.
- `--agent`: one command per line on stdin, one JSON object per line on stdout: `run N`,
  `continue MAX`, `break 68k ADDR`, `watch ADDR LEN w`, `mem ADDR LEN`, `write ADDR HEX`, `regs gpu`,
  `pad a+up`, `shot FILE`, `hw objects`, `profile`, `advise`, `timeline`. Addresses are hex.
  Answers with `"ok":false` do not stop the session: check them.
- It draws a misaligned bitmap object as if it were aligned (seen 2026-12); JagMCP shows a black
  screen and Virtual Jaguar garbage: always run a second emulator.
- **Late ISR**: break on the ISR's first instruction and take the stop's tick modulo the field
  length (NTSC 442780 ticks of 26.59 MHz, PAL 531024). It must be constant; a drift of more than
  ~1.2 ms is visible at the top of the screen.
- **Freeze**: read `hw objects` and walk the list (each LINK, then its target) BEFORE changing any
  code: a broken link names its author; a guess only moves the bug.

## Whole-game tests

- Drive the game with an autopilot (read positions in RAM, choose the pad, one decision per few
  fields) and play whole levels, then level after level: a corrupted buffer or a late ISR often
  shows only at the end of a level or in the next one.
- A run that ends is not a pass. Check that the player MOVES, that the result is the expected one,
  and look at pictures taken along the way.
- To reach a rare scene, write the game's variables (level, score, timer) from the emulator, then
  play the normal transition into it. Also test it once reached normally.
- Run rare random events many times (several seeds, several runs in parallel).
- Rerun the whole set after ANY change of timing (ISR, sound, copies), in NTSC and PAL.

## MAME (`mame jaguar -cart game.j64`)

- Headless: `-video none -sound none -nothrottle -autoboot_script probe.lua -autoboot_delay 0`;
  `-wavwrite out.wav` records audio; `-snapshot_directory`.
- Lua: `emu.register_frame_done`, `manager.machine.devices[":maincpu"].spaces["program"]`
  (`read_u32`, `install_write_tap` also on `:gpu` / `:dsp`), `manager.machine.video:snapshot()`,
  `manager.machine:exit()`. Write-only Tom registers read back their last value in MAME (OLP
  $F00020, VMODE $F00028, BG $F00058): handy for checks. A write tap on $800000-$DFFFFF catches
  writes to ROM (SKILL.md rule 8).
- Install memory taps in the first `register_frame_done` call, not when the script loads: taps
  installed before the machine starts are dropped (counters stay at 0). Keep a reference to the
  returned tap object.
- `-debug -debugger none` + `debugger:command("trace file,maincpu,noloop")` (or `,gpu` / `,dsp`)
  for instruction traces. Without `noloop` a repeated loop is written once, then `(loops for N
  instructions)`: profiles built from such a trace hugely under-count tight loops.
- Video: `-aviwrite name.avi` works with `-video none` (written in `-snapshot_directory`; raw
  RGB + 48 kHz PCM, about 1.5 GB per minute); convert with ffmpeg (`pip install imageio-ffmpeg`
  bundles a binary). The picture inside the AVI frame is the display area, borders included.
- The MAME config can skip the BIOS logo; also test with a fresh `-cfg_directory` to boot through
  it. TV system (NTSC/PAL) is a machine configuration setting: test both.
- Limits: no bus contention, GPU/DSP 1 cycle per instruction (a taken `jr`/`jump` 4 with its
  delay slot), the 68000 at full speed: performance measured there is optimistic. Snapshots do
  not show the BG colour. No interlace. Word accesses to RISC RAM are accepted, and none of the
  RISC/Blitter hardware bugs listed in SKILL.md are emulated.

## Picture-by-picture regression tests

Build a deterministic test variant: every frame drawn, the 68000 waits for the GPU, one game frame
per VBlank, joypad input read from a schedule (in game frames) that the Lua probe writes to RAM.
The picture of frame N then depends on neither processor's speed. Dump the displayed framebuffer
at fixed frames once as the reference, then after each change compare bit for bit (and make a
contact sheet of the differences). It validates every rendering or scheduling change, but not
timing-dependent effects: tearing, and audio (frames that take two VBlanks slow the music).

## JagMCP (cycle-faithful, from the MiSTer FPGA core)

- JagMCP ports the Jaguar_MiSTer core (Atari's Tom and Jerry netlists) to C++, tested cycle by
  cycle against it: unlike MAME it reproduces bus contention and timing, so a game too slow on
  the console is too slow there. It is slow itself (a few emulated frames per second). Needs
  your own BIOS (`--bios jagboot.rom`).
- `jagmcp-cli --mcp` serves MCP on stdio (or `--server` for JSON lines): `emu_load` (args as
  the command line: `--m68k --bios FILE --cart game.j64`), `emu_run_frames`, `input_set` (pad
  names a, b, c, up, ..., option, pause, star, hash), `memory_read`, `video_screenshot`,
  `cpu_get_state`, `debug_trace` (68000: the cycle each instruction began), breakpoints and
  watchpoints, `debug_diagnostics` (reads of addresses nothing answers: code that works only by
  chance).
- Over stdio it speaks JSON-RPC: `initialize`, the `notifications/initialized` notification, then
  `tools/call`. About 5 emulated frames per second (11x slower than real time).
- With `--bios` the cartridge starts only after the logo animation (hundreds of frames, minutes of
  real time): a screenshot taken earlier shows the logo, not your program.
- Measure the real speed by reading the program's own counters (VBlanks, game frames, frames
  drawn) between `emu_run_frames` calls.
- 68000 profile by sampling: `emu_run_cycles` a random number of cycles, then `debug_trace`
  (at most 1024 68000 instructions, each with the 26.59 MHz tick it began); cost of an
  instruction = next start - its start; aggregate per symbol of the linker map. Labels that are
  not exported fall into the previous global one: export the routines you want to see, or go down
  to costs per PC.

## Virtual Jaguar 2.1.2

- `virtualjaguar.exe -l game.j64`: writes `virtualjaguar.log` in the working directory (register
  writes, final 68000/GPU/DSP state, object list dump) **only on a clean exit** (close the window:
  `Process.CloseMainWindow()`, not a kill). Starts the cart at $802000 without the BIOS.
- Its window can be captured alone with user32 `PrintWindow` (flag 2). It crops wide scaled
  bitmaps.

## Virtual Jaguar 3.x (scriptable: headless runs, pad input, GDB)

Newer builds (3.13 here; `--help` lists everything) make VJ a test bench as handy as MAME's Lua:

- Headless: `--headless --frames N --dump-frame OUT` (OUT.0.png = the last frame; a frame hash is
  printed, `--expect-hash HEX` checks it). `--expect-ram A=VV` fails the run unless main-RAM byte
  A is VV at the end: a one-line pass/fail test (exit code) when the program writes a flag.
  `--cheat ADDR:VV` pokes RAM; `--break`, `--watch`, `--symbols` arm the debugger.
- Pad input: `--neuro ws://127.0.0.1:PORT` connects to a Neuro API websocket server (a ~70-line
  stdlib Python server is enough). After VJ's `actions/register`, send
  `{"command": "action", "data": {"id": "0", "name": "button_sequence", "data": "<json>"}}` with
  `{"steps": [{"buttons": ["a"], "frames": 4}, {"buttons": [], "frames": 150}, ...]}` (steps of at
  most 90 frames, ~20 per action); send the next one on `action/result` (a "queued" failure =
  queue full: resend later). A recipe in frames replays the same run every time.
- RAM while it runs: `--option virtualjaguar_gdb_stub=enabled --option virtualjaguar_gdb_port=N`,
  then the GDB remote protocol (`m ADDR,LEN` reads and `M` writes without halting; `qRcmd`
  monitor commands: `disasm gpu|dsp ADDR`, `regs`, `halt 68k|gpu|dsp`, `trace`, `watch`). A small
  socket client polls game variables or forces states (an item, a lap, the timer) mid-run. One
  port per run (two runs on the same port hang), kill stray VJ processes before a test series; a
  dropped GDB connection is usually that: rerun.
- Like MAME it models no bus contention: speed checks go to jagrun, JagMCP or the console.

## Timing bugs the pictures miss (raster positions, ISR overruns)

A raster effect positioned by time (a GPU or OP split restarted in the VBlank ISR, a line
interrupt) moves when the code before it takes longer, often for only a few frames: a player
sees "the horizon drops a few pixels for half a second", headless frame dumps look identical.
Measure time instead of pictures: read VC ($F00006, half-lines) at checkpoints of the ISR / main
loop and log it into a ring buffer in spare RAM (dump it with the GDB stub or a debugger), or set
a RAM flag when VC passes a threshold and run the scenario with `--expect-ram FLAG=FF`. Then
bisect the frames and the code between the checkpoints. Classic cause: bounded per-frame work
(an incremental sort limited to N swaps a frame, a list rebuilt in steps) that still runs at its
bound for tens of frames when one element must travel far: fix the data layout (start it where
it will be needed), not the bound.

## Porting code from another CPU (translated drivers, recompiled routines)

Check a translated routine against the original run in a reference emulator of the source CPU,
from the same start state (RAM + hardware registers copied over): log every hardware register
write in order (address, value, frame) on both sides and compare the streams, not the audio or
the pictures. Normalise orderings the hardware does not care about (e.g. a wave RAM upload vs its
channel-enable write) and mind registers the reference emulator reads back differently from the
real chip (write-only bits read as 0 or 1): give the translation a test mode that reproduces the
reference's readback, else every such read looks like a mismatch.

## Real hardware

- SkunkBoard: `jcp game.j64` (4 MB, or 6 MB / two 4 MB banks on 8 MB boards). Power the console
  off before plugging power to avoid flash damage.
- Black screen with no clue: build a **diagnostic ROM** that sets BG (and keeps BGEN) to a colour
  per boot stage (start, RAM/video done, GPU started, DSP started, game loop, first frame shown)
  and makes the VBlank ISR blink it (black every 32 frames). The last colour shown, steady or
  blinking, says where it stops and whether interrupts still run.
- Black screen checklist: SKILL.md rule 1 (word/byte/clr.l/-(an) on GPU/DSP RAM), RISC byte/word accesses
  to local RAM, RISC stopped from the 68000, OLP/list validity and alignment, VMODE written,
  forbidden registers, interrupts acknowledged (INT1 + INT2), jumps in RISC code run from main RAM,
  variables read before they are set (rule 10), sections linked without `-rq`.
- Hang with the picture still shown: a 68000 exception without a vector (rule 12), an ISR longer
  than the field, or an ISR waiting for the GPU (rule 11). Only the background shown: the OP is
  stopped (OBF not written, broken LINK).
- Glitches only on the console: the GPU/DSP bug list (scoreboard, divides, DSP external writes),
  Blitter A1_CLIP, CLUT writes with RELEASE objects, too many objects per line.

## Audio checks without listening

Record a WAV (MAME `-wavwrite`) and compare spectra (numpy FFT: dominant peaks and band energies
per window) with a reference recording; a missing channel shows as a missing peak. Also count the
samples at full scale (+/-32767): more than a fraction of a percent means the DSP mix saturates
(lower the channel or master gain before the final `sat16s`).
