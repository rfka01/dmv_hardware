# MKROM.PY - firmware for the K386 (fictional 386SX card) of the
#            NCR Decision Mate V
#
#   python MKROM.PY dmv_int_8088_pic_33473.bin k386_fw02.bin
#
# Output: the 128 KB flash image the K386 shows at FE0000h-FFFFFFh.
#   00000h-0FFFFh  reserve (FFh), reachable in protected mode only
#   10000h-1EFFFh  K386 extension (K386EXT.ASM), F000:0000 in real mode;
#                  the last byte at 1EFFFh makes its 60 KB sum to 0
#   1F000h-1FFFFh  K235 core (K235FW.ASM of firmware 2.5/1M built with
#                  -dK386), FF00:0000; the last byte makes its 4 KB sum to 0
#
# Input: the original K235 ROM 33473 (4 KB, CRC32 104195dc, as in MAME), as
# for K235FW: K235FW.ASM takes the parts it keeps with incbin.  Needs nasm
# in the PATH.
import os, shutil, subprocess, sys, tempfile, zlib

src, dst = sys.argv[1], sys.argv[2]
d = open(src, 'rb').read()
assert len(d) == 4096 and zlib.crc32(d) == 0x104195DC, "not ROM 33473"

here = os.path.dirname(os.path.abspath(__file__))
core_asm = os.path.join(here, '..', '..', '..', 'K235FW', 'Sourcen', 'K235FW.ASM')

with tempfile.TemporaryDirectory() as tmp:
    shutil.copy(src, os.path.join(tmp, '33473.bin'))
    shutil.copy(core_asm, os.path.join(tmp, 'K235FW.ASM'))
    shutil.copy(os.path.join(here, 'K386EXT.ASM'), os.path.join(tmp, 'K386EXT.ASM'))
    subprocess.run(['nasm', '-dK386', '-f', 'bin', '-o', 'core.bin', 'K235FW.ASM'], cwd=tmp, check=True)
    subprocess.run(['nasm', '-f', 'bin', '-o', 'ext.bin', 'K386EXT.ASM'], cwd=tmp, check=True)
    core = bytearray(open(os.path.join(tmp, 'core.bin'), 'rb').read())
    ext = bytearray(open(os.path.join(tmp, 'ext.bin'), 'rb').read())

assert len(core) == 0x1000, "core is not 4 KB"
core[0xFFF] = 0
core[0xFFF] = (-sum(core)) & 0xFF

used = len(ext)
assert used < 0xF000, "extension larger than 60 KB - 1"
ext += b'\xff' * (0xF000 - len(ext))
ext[0xEFFF] = 0
ext[0xEFFF] = (-sum(ext)) & 0xFF

rom = b'\xff' * 0x10000 + bytes(ext) + bytes(core)
assert len(rom) == 0x20000
open(dst, 'wb').write(rom)
print('%s: CRC32 %08x, extension %d of %d bytes' % (dst, zlib.crc32(rom), used, 0xF000 - 1))
