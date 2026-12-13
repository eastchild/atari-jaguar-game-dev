# Atari Jaguar Game Development Skill

![AI Assisted](https://img.shields.io/badge/AI-Assisted-success?style=flat-square&logo=robot)

A skill (knowledge file for AI coding assistants) for bare-metal Atari Jaguar game development in
assembly: hardware, toolchain, cartridge build, the rules the real console enforces but emulators
do not, the documented hardware bugs, and testing on emulators and real hardware.

---

## About

The Atari Jaguar (1993) combines a 68000 with four custom processing units in two chips, Tom and
Jerry. Programs that run fine in MAME, BigPEmu or Virtual Jaguar often hang or glitch on the
console, because the emulators ignore access-size rules and hardware bugs. This skill collects
what an assistant needs to write Jaguar code that works on the real machine.

The skill is [SKILL.md](SKILL.md), plus [performance.md](performance.md) for speed on the console
and [testing.md](testing.md) for testing and debugging. It targets bare-metal development with
JagStudio's assembler and linker (no Raptor or U235 engine).

## What the skill covers

- **Hardware**: 68000, GPU and Blitter (Tom), DSP (Jerry), Object Processor, memory map, bus
  priorities
- **Real hardware rules**: long-only 68000 accesses to GPU/DSP memory and registers (no `clr.l`,
  no `-(an)`), registers never to write, RISC processors stopped at boot and never from outside
  afterwards, OLP written by the GPU, mandatory object list structure
- **Hardware bugs and workarounds**: GPU/DSP scoreboard, divide and external-write bugs, Blitter
  and Object Processor bugs (from Atari's "Hardware Bugs & Warnings")
- **Toolchain**: rmac/rln pitfalls, cartridge layout (`Univ.bin`, entry at $802000), build script
- **Startup**: video init, object list, VBlank interrupt
- **GPU/DSP programming**: interrupts, register banks, DSP audio over I2S
- **Pipeline scheduling**: the wait states of the RISC processors (result of the previous
  instruction, flags, register write-back port, indexed stores, jumps, external loads), how to
  interleave instructions, branch-free tricks, and how to estimate the lost cycles offline from a
  MAME trace
- **Blitter**: block copies, phrase mode, Gouraud/Z limits
- **Joypad, cartridge EEPROM saves, Atari game standards**
- **Performance on the console**: why emulator speed is misleading, an on-screen measurement HUD,
  68000 bus starvation, the 68000 cost model (bus accesses) and how to cut them, moving a loop
  from the 68000 to the DSP main code with a parameter block and a GO/STATUS handshake
- **Testing**: MAME (headless Lua probes, memory taps, instruction traces, WAV and video capture,
  deterministic picture-by-picture regression tests), JagMCP (cycle-faithful emulator: real
  console speed, 68000 profiling by sampling), Virtual Jaguar (3.x: headless runs, scripted pad
  input, RAM over GDB), timing bugs that frame dumps miss, checking code ported from another CPU,
  SkunkBoard, diagnostic ROMs, audio checks without listening

## Why it exists

MAME, BigPEmu and Virtual Jaguar accept code that the console rejects: word accesses to GPU/DSP
memory, a DSP left running by the boot ROM, an object list written at the wrong time, a RISC
polling loop that starves the 68000. Such a ROM runs in every emulator and shows a black screen
on the console, or runs at half speed there. SKILL.md lists these rules with their source
(documentation or hardware test).

## Installation

Clone the repository:

```bash
git clone https://github.com/eastchild/atari-jaguar-game-dev.git
```

**Claude Code**: copy (or link) the folder into your skills directory, so that the file ends up
at `~/.claude/skills/atari-jaguar-game-dev/SKILL.md` (personal) or
`.claude/skills/atari-jaguar-game-dev/SKILL.md` inside a project. Claude loads it when you work on
Jaguar code, and reads `performance.md` or `testing.md` when it optimises, tests or debugs.

**Other assistants**: give `SKILL.md` (plus `performance.md` / `testing.md` when needed) to the
assistant as context
(system prompt, rules file or attached document).

## Prerequisites for Jaguar development

1. **JagStudio**, for `rmac.exe` (68000/GPU/DSP assembler), `rln.exe` (linker), `JAGUAR.INC` and
   `Univ.bin` (cartridge header): http://www.retremode.com/jagstudio/
2. **Emulators** for quick iteration:
   - **MAME**: scriptable in Lua, debugger, audio capture
   - **BigPEmu**
   - **Virtual Jaguar**
   - **JagMCP**: emulator ported from the Jaguar_MiSTer FPGA core, cycle-faithful and slow;
     unlike the others it reproduces the console's speed (bus contention), driven over MCP
3. **Real hardware** to validate: a Jaguar console with a SkunkBoard or a flash cartridge. An
   emulator alone does not prove that a ROM works.
4. **Python 3.10+** for build scripts (assembling the cartridge image).

## Documentation used

The skill was checked against:

- Stephen Moss, *Software Reference Manual (Tom & Jerry)*, *Technical Reference Manual* and
  *Technical Overview*, version 10 (2021), updated from Atari's documentation
- Atari, *Hardware Bugs & Warnings*, developer kit appendices, libraries and workshop documents
  (1994-1995)
- *Jaguar Technical Reference Manual*, revision 8 (2001)

These documents are not distributed with this repository.

## Resources

- **JagStudio**: http://www.retremode.com/jagstudio/
- **MAME**: https://www.mamedev.org/
- **BigPEmu**: https://www.richwhitehouse.com/jaguar/
- **Virtual Jaguar**: https://github.com/virtualjaguar/virtualjaguar
- **AtariAge Jaguar forum**: https://forums.atariage.com/forum/23-atari-jaguar/

## Contributing

Contributions are welcome, especially rules confirmed on real hardware:

1. **Fork** the repository
2. Create a **feature branch** (`git checkout -b feature/amazing-feature`)
3. **Commit** your changes (`git commit -m 'Add amazing feature'`)
4. **Push** to the branch (`git push origin feature/amazing-feature`)
5. Open a **Pull Request**

Please say where a rule comes from (documentation reference or hardware test) and keep SKILL.md
concise.

## License

This project is licensed under the **MIT License**; see the [LICENSE](LICENSE) file for details.

This skill is provided as-is for educational and development purposes. It is based on public
Jaguar documentation, on the analysis of existing Jaguar projects, and on measurements made in
emulators and on a real console.

## Acknowledgments

- Thanks to the Jaguar development community
- Special thanks to the JagStudio developers and to Stephen Moss for the updated documentation

---

*Compatible with any LLM*
