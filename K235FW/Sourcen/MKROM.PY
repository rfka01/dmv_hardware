# MKROM.PY - firmware 2.5 for the K235 / K235+ 16-bit modules of the
#            NCR Decision Mate V
#
#   python MKROM.PY dmv_int_8088_pic_33473.bin k235_fw25_512.bin 512
#   python MKROM.PY dmv_int_8088_pic_33473.bin k235_fw25_1m.bin 1m
#
# 512: K235 and K235+ up to 512 KB, never touches BA19 = 1 (8203 may stay).
# 1m:  K235+ with K0815 and the 8203 removed, up to 1020 KB.
#
# Input: the original K235 ROM 33473 (4 KB, CRC32 104195dc, as in MAME).
# Needs nasm in the PATH.  K235FW.ASM takes the parts it keeps from 33473
# (entries, 8259 test, keyboard and CRT drivers) with incbin from a copy
# named 33473.bin next to it; all other code is new.  The last byte is set
# so that the sum of all 4096 bytes is 0 (ROM test of the firmware).
import os, shutil, subprocess, sys, tempfile, zlib

src, dst = sys.argv[1], sys.argv[2]
variant = sys.argv[3].lower() if len(sys.argv) > 3 else ''
assert variant in ('512', '1m'), "third argument: 512 or 1m"
d = open(src, 'rb').read()
assert len(d) == 4096 and zlib.crc32(d) == 0x104195DC, "not ROM 33473"

here = os.path.dirname(os.path.abspath(__file__))
with tempfile.TemporaryDirectory() as tmp:
    shutil.copy(src, os.path.join(tmp, '33473.bin'))
    shutil.copy(os.path.join(here, 'K235FW.ASM'), os.path.join(tmp, 'K235FW.ASM'))
    subprocess.run(['nasm'] + (['-dFW512'] if variant == '512' else []) + ['-f', 'bin', '-o', 'fw.bin', 'K235FW.ASM'], cwd=tmp, check=True)
    rom = bytearray(open(os.path.join(tmp, 'fw.bin'), 'rb').read())

assert len(rom) == 4096
rom[0xFFF] = 0
rom[0xFFF] = (-sum(rom)) & 0xFF
open(dst, 'wb').write(rom)
print('%s: CRC32 %08x' % (dst, zlib.crc32(rom)))
