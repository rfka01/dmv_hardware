# TEST386.PY - checks the K386 firmware extension in an x86 emulator
#
#   pip install unicorn
#   python TEST386.PY k386_fw02.bin
#
# Runs the extension of a built flash image (MKROM.PY) without MAME: the
# reset path up to the jump into the K235 core, INT 15h AH=88h and AH=87h,
# and the configuration service KFN against a simulated I2C FRAM on port
# 9Ah.  The K235 core itself is not run here (it needs the DMV).
#
# License: MIT (code: Claude, prompts: rfka01)
import struct, sys
from unicorn import Uc, UC_ARCH_X86, UC_MODE_16, UC_HOOK_INSN, UC_HOOK_CODE
from unicorn.x86_const import *

img = open(sys.argv[1], 'rb').read()
assert len(img) == 0x20000

# ---- simulated MB85RC256V -------------------------------------------------
class Fram:
    def __init__(self):
        self.mem = bytearray(32768)
        self.scl = self.sdam = self.sdas = 1
        self.mode = 'idle'
        self.bits = 0
        self.shift = 0
        self.ptr = 0
        self.nptr = 0
        self.read = False
        self.byte = 0

    def sda(self):
        return self.sdam & self.sdas

    def write(self, scl, sdam):
        old_scl, old_sda = self.scl, self.sda()
        self.scl, self.sdam = scl, sdam
        new_sda = self.sda()
        if old_scl and scl and old_sda != new_sda:
            if not new_sda:                     # start
                self.mode, self.bits, self.shift, self.sdas = 'addr', 0, 0, 1
            else:                               # stop
                self.mode, self.sdas = 'idle', 1
            return
        if not old_scl and scl:
            self.rise()
        elif old_scl and not scl:
            self.fall()

    def rise(self):
        if self.mode in ('addr', 'rx'):
            if self.bits < 8:
                self.shift = (self.shift << 1) | self.sda()
                self.bits += 1
            elif self.bits == 8:
                self.bits = 9
        elif self.mode == 'tx':
            if self.bits < 8:
                self.bits += 1
            elif self.bits == 8:
                self.mack = self.sda()
                self.bits = 9

    def fall(self):
        if self.mode in ('addr', 'rx'):
            if self.bits == 8:
                b = self.shift & 0xFF
                if self.mode == 'addr':
                    self.ok = (b & 0xFE) == 0xA0
                    self.read = bool(b & 1)
                    if self.ok and not self.read:
                        self.nptr = 0
                else:
                    if self.nptr < 2:
                        self.ptr = ((self.ptr << 8) | b) & 0x7FFF
                        self.nptr += 1
                    else:
                        self.mem[self.ptr] = b
                        self.ptr = (self.ptr + 1) & 0x7FFF
                    self.ok = True
                self.sdas = 0 if self.ok else 1
            elif self.bits == 9:
                self.sdas = 1
                self.bits, self.shift = 0, 0
                if self.mode == 'addr':
                    if not self.ok:
                        self.mode = 'idle'
                    elif self.read:
                        self.mode = 'tx'
                        self.load()
                    else:
                        self.mode = 'rx'
        elif self.mode == 'tx':
            if self.bits < 8:
                self.sdas = (self.byte >> (7 - self.bits)) & 1
            elif self.bits == 8:
                self.sdas = 1
            elif self.bits == 9:
                if self.mack == 0:
                    self.ptr = (self.ptr + 1) & 0x7FFF
                    self.load()
                else:
                    self.mode, self.sdas = 'idle', 1

    def load(self):
        self.byte = self.mem[self.ptr]
        self.bits = 0
        self.sdas = (self.byte >> 7) & 1

# ---- machine ---------------------------------------------------------------
fram = Fram()
ports = {0x92: 0x02, 0x94: 0x02}
writes = []

uc = Uc(UC_ARCH_X86, UC_MODE_16)
uc.mem_map(0, 0x1000000)
uc.mem_write(0xFE0000, img)
uc.mem_write(0xF0000, img[0x10000:])        # the 386's real mode window

def hook_in(uc, port, size, user):
    if port == 0x9A:
        return (fram.scl) | (fram.sda() << 1)
    return ports.get(port, 0xFF)

def hook_out(uc, port, size, value, user):
    value &= 0xFF
    if port == 0x9A:
        fram.write(value & 1, (value >> 1) & 1)
    else:
        assert not (port == 0x92 and value & 1), "reset through port 92h"
        ports[port] = value
        writes.append((port, value))

uc.hook_add(UC_HOOK_INSN, hook_in, None, 1, 0, UC_X86_INS_IN)
uc.hook_add(UC_HOOK_INSN, hook_out, None, 1, 0, UC_X86_INS_OUT)

hdr = uc.mem_read(0xF0000, 16)
assert hdr[:6] == b'K386FW', hdr
int15_off, int15_seg, kfn_off, kfn_seg = struct.unpack('<HHHH', hdr[8:16])

STUB = 0x7C00
def run_stub(code, regs, count=5_000_000):
    uc.mem_write(STUB, code + b'\x90')
    uc.reg_write(UC_X86_REG_CS, 0)
    uc.reg_write(UC_X86_REG_SS, 0x0800)
    uc.reg_write(UC_X86_REG_SP, 0xFFF0)
    uc.reg_write(UC_X86_REG_EFLAGS, 0x0202)
    for r, v in regs.items():
        uc.reg_write(r, v)
    uc.emu_start(STUB, STUB + len(code), count=count)
    return uc.reg_read(UC_X86_REG_EAX) & 0xFFFF, uc.reg_read(UC_X86_REG_EFLAGS)

# Unicorn does not dispatch INT through the vector table: PUSHF + CALL FAR
INT15 = b'\x9C\x9A' + struct.pack('<HH', int15_off, int15_seg)
CALL_KFN = b'\x9A' + struct.pack('<HH', kfn_off, kfn_seg)
fails = 0
def check(name, cond):
    global fails
    print(('ok   ' if cond else 'FAIL ') + name)
    fails += 0 if cond else 1

# 1. reset path, empty FRAM: defaults, RUN and A20 off, then FF00:0003
reached = []
def hook_core(uc, addr, size, user):
    reached.append(addr)
    uc.emu_stop()
h = uc.hook_add(UC_HOOK_CODE, hook_core, None, 0xFF003, 0xFF003)
uc.reg_write(UC_X86_REG_CS, 0xF000)
uc.emu_start(0xF0010, 0, count=5_000_000)
uc.hook_del(h)
check('reset ends at FF00:0003', reached == [0xFF003])
check('reset writes 94h = 00h (K235 behaviour, A20 off)', (0x94, 0x00) in writes)
cr0 = uc.reg_read(UC_X86_REG_CR0)
check('CR0 EM and TS off', not (cr0 & 0x0C))

# 2. INT 15h AH=88h with defaults
ax, fl = run_stub(INT15, {UC_X86_REG_AX: 0x8800})
check('INT 15h AH=88h = 15232 KB, CF=0', ax == 15232 and not fl & 1)

# 3. unknown function
ax, fl = run_stub(INT15, {UC_X86_REG_AX: 0xC000})
check('INT 15h AH=C0h: AH=86h, CF=1', ax >> 8 == 0x86 and fl & 1)

# 4. configuration: save with 1024 KB reserve and RUN
def put(flags, reserve):
    rec = bytes(4) + bytes([flags, 0, 0, 0]) + struct.pack('<HH', 0, reserve)
    uc.mem_write(0x9000, rec)
    return run_stub(CALL_KFN, {UC_X86_REG_AX: 0x0100, UC_X86_REG_DS: 0x0900, UC_X86_REG_SI: 0})
def get():
    ax, fl = run_stub(CALL_KFN, {UC_X86_REG_AX: 0x0000, UC_X86_REG_ES: 0x0A00, UC_X86_REG_DI: 0})
    return ax & 0xFF, bytes(uc.mem_read(0xA000, 64)), fl

ax, fl = put(0x01, 1024)
check('KFN AH=1 first save, CF=0', not fl & 1)
check('FRAM header K386', bytes(fram.mem[0:4]) == b'K386')
src, rec, fl = get()
check('KFN AH=0 reads copy A, sequence 1', src == 1 and rec[0:2] == b'\x01\x00' and rec[4] == 0x01)
ax, fl = run_stub(INT15, {UC_X86_REG_AX: 0x8800})
check('INT 15h AH=88h = 14208 KB after 1024 KB reserve', ax == 14208)

ax, fl = put(0x03, 2048)
src, rec, fl = get()
check('second save goes to copy B, sequence 2', src == 2 and rec[0:2] == b'\x02\x00' and rec[4] == 0x03)
ax, fl = run_stub(INT15, {UC_X86_REG_AX: 0x8800})
check('INT 15h AH=88h = 13184 KB', ax == 13184)

fram.mem[0x200 + 5] ^= 0xFF                  # spoil copy B
src, rec, fl = get()
check('spoilt copy B: back to copy A', src == 1 and rec[4] == 0x01)
ax, fl = put(0x00, 0)
src, rec, fl = get()
check('next save repairs copy B, sequence 2', src == 2 and rec[0:2] == b'\x02\x00')

# 5. block move 3 MB -> 128 KB and back
pat = bytes((i * 7 + 3) & 0xFF for i in range(0x10000))
uc.mem_write(0x300000, pat)
uc.mem_write(0x020000, bytes(0x10000))
def desc(base):
    return struct.pack('<HHBBBB', 0xFFFF, base & 0xFFFF, (base >> 16) & 0xFF, 0x93, 0, (base >> 24) & 0xFF)
gdt = bytes(16) + desc(0x300000) + desc(0x020000) + bytes(16)
uc.mem_write(0x8000, gdt)
ports[0x92] = 0x00
ax, fl = run_stub(INT15, {UC_X86_REG_AX: 0x8700, UC_X86_REG_ES: 0x0800, UC_X86_REG_SI: 0, UC_X86_REG_CX: 0x8000})
check('INT 15h AH=87h 64 KB: AH=0, CF=0, ZF=1', ax >> 8 == 0 and not fl & 1 and fl & 0x40)
check('64 KB arrived at 20000h', bytes(uc.mem_read(0x020000, 0x10000)) == pat)
check('A20 back off after the move', ports[0x92] == 0x00)
check('back in real mode', not uc.reg_read(UC_X86_REG_CR0) & 1)
ax, fl = run_stub(INT15, {UC_X86_REG_AX: 0x8700, UC_X86_REG_ES: 0x0800, UC_X86_REG_SI: 0, UC_X86_REG_CX: 0x8001})
check('INT 15h AH=87h CX > 8000h: CF=1', fl & 1)

# 6. reset with RUN and A20 in the configuration
put(0x03, 0)
writes.clear()
reached.clear()
h = uc.hook_add(UC_HOOK_CODE, hook_core, None, 0xFF003, 0xFF003)
uc.reg_write(UC_X86_REG_CS, 0xF000)
uc.emu_start(0xF0010, 0, count=5_000_000)
uc.hook_del(h)
check('reset with RUN and A20 configured writes 94h = 03h', reached == [0xFF003] and (0x94, 0x03) in writes)

# 7. memory test above 1 MB (F000:0013), with putc/putdec of the core
#    replaced by stubs that report through ports F0h/F2h
out_txt = []
def hook_txt(uc, port, size, value, user):
    if port == 0xF0:
        out_txt.append(chr(value & 0xFF))
    elif port == 0xF2:
        out_txt.append(str(value & 0xFFFF))
    else:
        hook_out(uc, port, size, value, user)
uc.mem_write(0xFFFE8, b'\xE6\xF0\xCB\x90\xE7\xF2\xCB\x90')   # out F0h,al / out F2h,ax
h = uc.hook_add(UC_HOOK_INSN, hook_txt, None, 1, 0, UC_X86_INS_OUT)
XMT = b'\x9A\x13\x00\x00\xF0'
uc.mem_write(0x7F0000, b'\x11' * 0x100)
uc.mem_write(0xF800, b'\x05\x06')
put(0x00, 0)
out_txt.clear()
ports[0x92] = 0x00
run_stub(XMT, {UC_X86_REG_DS: 0, UC_X86_REG_ES: 0}, count=0)
txt = ''.join(out_txt)
check('EXT test full: ' + txt, txt == 'EXT test [' + '#' * 14 + '+] 15232 KB')
check('memory above 1 MB left zeroed', bytes(uc.mem_read(0x7F0000, 0x100)) == bytes(0x100))
check('cursor and A20 restored', bytes(uc.mem_read(0xF800, 2)) == b'\x05\x06' and ports[0x92] == 0x00)
put(0x04, 0)
out_txt.clear()
run_stub(XMT, {UC_X86_REG_DS: 0, UC_X86_REG_ES: 0}, count=0)
txt = ''.join(out_txt)
check('EXT test short: ' + txt, txt == 'EXT test [' + '#' * 14 + '+] 15232 KB')
uc.hook_del(h)

print('%d failed' % fails)
sys.exit(1 if fails else 0)
