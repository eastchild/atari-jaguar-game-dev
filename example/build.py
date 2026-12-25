"""build.py [JAGSTUDIO_DIR]: main.s + boot.s -> game.j64 (cartridge image, 2 MB).
JAGSTUDIO_DIR (or the JAGSTUDIO environment variable) holds bin/rmac, bin/rln and include/."""
import os, shutil, subprocess, sys

HERE = os.path.dirname(os.path.abspath(__file__))
JAG = sys.argv[1] if len(sys.argv) > 1 else os.environ.get('JAGSTUDIO', '')
INC = os.path.join(JAG, 'include')
if not os.path.exists(os.path.join(INC, 'Univ.bin')):
    sys.exit('JagStudio not found: build.py DIR, DIR with bin/ and include/Univ.bin')


def tool(name, *args):
    exe = os.path.join(JAG, 'bin', name)
    r = subprocess.run([shutil.which(exe) or exe, *args], cwd=HERE, capture_output=True, text=True)
    if r.returncode:
        sys.exit('%s failed:\n%s%s' % (name, r.stdout, r.stderr))


def link(src, *where):
    """src.s -> its raw bytes (text + data; .bss takes no room), linked at the addresses given.
    -rq: sections aligned to 32 bytes, or .qphrase in .bss (the object list) means nothing."""
    tool('rmac', '-fb', '-i' + INC, '-o', src + '.o', src + '.s')
    tool('rln', '-z', '-n', '-rq', '-a', *where, '-o', src + '.bin', src + '.o')
    with open(os.path.join(HERE, src + '.bin'), 'rb') as f:
        return f.read()


boot, prog = link('boot', '802000', 'x', 'x'), link('main', '4000', 'x', 'x')
assert len(boot) <= 0xfc and 0 < len(prog) < 0x1fdf00
with open(os.path.join(INC, 'Univ.bin'), 'rb') as f:
    univ = f.read()
rom = bytearray(b'\xff' * 0x200000)                     # file offset 0 = $800000
rom[:len(univ)] = univ                                  # $800000: header, 8 KB
rom[0x2000:0x2000 + len(boot)] = boot                   # $802000: entry
rom[0x20fc:0x2100] = len(prog).to_bytes(4, 'big')       # $8020FC: program size
rom[0x2100:0x2100 + len(prog)] = prog                   # $802100: program, copied to $4000
with open(os.path.join(HERE, 'game.j64'), 'wb') as f:
    f.write(rom)
print('game.j64: program', len(prog), 'bytes')
