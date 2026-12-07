; K386 firmware extension 0.2 for the NCR Decision Mate V
;
; The K386 (fictional 386SX card, see ../../README.md) shows the top 64 KB
; of its flash to the 386 at F0000h-FFFFFh.  This file is the lower 60 KB
; of that window, F000:0000-F000:EFFF; the 4 KB above it is the K235 core
; (K235FW.ASM built with -dK386), whose reset vector jumps to F000:0010.
;
; F000:0000  header for the operating system and tools:
;              +0  'K386FW'
;              +6  version major, minor
;              +8  far pointer to the INT 15h service (the OS installs it:
;                  IO.SYS and DRBIOS rebuild the vector table at start)
;              +C  far pointer to the configuration service (KFN)
; F000:0010  reset entry: 387 and CR0, configuration from the FRAM, RUN
;            and A20 to port 94h, then FF00:0003 as after a K235 reset.
; F000:0013  test of 100000h-FDFFFFh, far call from the core after its own
;            memory test (DS = ES = 0): row 18 shows "EXT test [###...] n KB",
;            one '#' per MB; output through FF00:0FE8 (putc) and FF00:0FECh
;            (putdec) of the core.  Short test (flag bit 2): only the first
;            and the last dword of every 64 KB.
;
; INT 15h    AH=88h  extended memory in KB: 15232 (100000h-FDFFFFh) less
;                    the reserve in the configuration
;            AH=87h  block move, ES:SI -> descriptor table as on the PC AT
;                    (source at +10h, destination at +18h), CX words up to
;                    8000h; done in protected mode with A20 enabled for the
;                    move, interrupts off
;            others  AH=86h, CF=1
;
; KFN (far call F000:[000Ch], CF=1 on error):
;            AH=0  current configuration record -> ES:DI (64 bytes),
;                  AL = 0 defaults, 1 copy A, 2 copy B
;            AH=1  save the configuration: data bytes from DS:SI+4 (as in
;                  the record), the firmware sets sequence, length, version
;                  and CRC and writes the older copy
;            AH=2  FRAM read:  BX address, CX count (1..), ES:DI buffer
;            AH=3  FRAM write: BX address, CX count (1..), DS:SI data
;
; FRAM (MB85RC256V, 32 KB, I2C address A0h, port 9Ah: bit 0 SCL, bit 1 SDA,
; 1 = released; reading bit 1 gives SDA):
;   0000h  header 'K386', format, board revision
;   0100h  configuration copy A, 0200h copy B
;          +0 sequence (word), +2 length of the data (8), +3 format (1),
;          +4 data, then CRC-16/CCITT-FALSE over +0 to the end of the data
;   data   +0 flags  bit 0 RUN, bit 1 A20 on, bit 2 short memory test,
;                    bit 3 monitor at start, bit 4 serial console,
;                    bit 5 limit 512 KB   (0.2 applies RUN, A20 and bit 2)
;          +1 387: 0 detect, 1 fitted, 2 not fitted
;          +2 wait states  +3 reserved
;          +4 RAM disk in KB (word)  +6 reserve in KB (word)
;   The copy with the higher sequence wins; an empty FRAM gives defaults
;   (all zero: K235 behaviour, A20 off, 387 detected).
;
; Build: python MKROM.PY 33473.bin k386_fw02.bin
;
; License: MIT (code: Claude, prompts: rfka01)

        cpu     386
        bits    16
        org     0

VER_MAJ         equ     0
VER_MIN         equ     2
BOARD_REV       equ     1

EXTKB_TOTAL     equ     15232           ; 100000h-FDFFFFh
P_A20           equ     92h
P_CTRL          equ     94h
P_I2C           equ     9Ah

FRAM_W          equ     0A0h
FRAM_R          equ     0A1h
CFG_A           equ     0100h
CFG_B           equ     0200h
CFG_VER         equ     1
CFG_LEN         equ     8
REC_MAX         equ     64              ; record buffer, header + data + CRC

F_RUN           equ     01h
F_A20           equ     02h

; =========================================================================
; header
        db      'K386FW'
        db      VER_MAJ, VER_MIN
        dw      int15, 0F000h
        dw      kfn, 0F000h
        times   10h-($-$$) db 0FFh

; =========================================================================
; F000:0010 - reset, from the reset vector of the core
        jmp     near reset
; F000:0013 - test above 1 MB, from the memory test of the core
        jmp     near xmtest
        times   16h-($-$$) db 0FFh      ; both entries fixed, 3 bytes each

reset:  cli
        cld
        mov     ax,1000h                ; stack in bank 1, above x0000-x1FFF,
        mov     ss,ax                   ; which may still be the boot ROM
        mov     sp,0FFFEh
        sub     sp,REC_MAX
        mov     di,sp
        call    cfg_load
        mov     al,[ss:di+5]            ; 387 mode
        call    fpu_setup
        mov     al,[ss:di+4]            ; flags
        and     al,F_RUN|F_A20
        out     P_CTRL,al
        jmp     0FF00h:0003h            ; the K235 core as after a reset

; -------------------------------------------------------------------------
; 387 and CR0.  AL = 0 detect, 1 fitted, 2 not fitted
fpu_setup:
        push    bp
        push    bx
        mov     bl,al
        mov     eax,cr0
        and     eax,0FFFFFFE1h          ; MP, EM, TS, ET off
        mov     cr0,eax
        cmp     bl,1
        je      .yes
        cmp     bl,2
        je      .done
        fninit
        push    word 5A5Ah
        mov     bp,sp
        fnstsw  [bp]
        cmp     byte [bp],0
        jne     .no
        fnstcw  [bp]
        mov     ax,[bp]
        and     ax,103Fh
        cmp     ax,003Fh
.no:    pop     ax
        jne     .done
.yes:   mov     eax,cr0
        or      al,12h                  ; MP, ET
        mov     cr0,eax
        fninit
.done:  pop     bx
        pop     bp
        ret

; =========================================================================
; F000:0013 - memory above 1 MB
CURSX           equ     0F800h          ; cursor of the core (column, row)
XM_END          equ     0FE0000h        ; the flash window starts here

xmtest: pushad
        push    ds
        push    es
        xor     ax,ax
        mov     ds,ax
        push    word [CURSX]
        mov     word [CURSX],1200h+20
        mov     si,s_ext
        call    xputs
        sub     sp,REC_MAX              ; short test?
        mov     di,sp
        call    cfg_load
        mov     al,[ss:di+4]
        add     sp,REC_MAX
        xor     bp,bp
        test    al,04h
        jz      .full
        inc     bp                      ; BP = 1: short
.full:  in      al,P_A20
        push    ax
        mov     al,02h                  ; A20 on for the test
        out     P_A20,al
        mov     ebx,100000h
        xor     dx,dx                   ; good 64 KB blocks
.mb:    mov     cx,16
.blk:   cmp     ebx,XM_END
        jae     .end
        call    xm_block
        jc      .end
        add     ebx,10000h
        inc     dx
        loop    .blk
        mov     al,'#'
        call    xputc
        jmp     .mb
.end:   cmp     cx,16                   ; part of a MB
        je      .num
        mov     al,'+'
        call    xputc
.num:   pop     ax
        and     al,02h
        out     P_A20,al
        mov     al,']'
        call    xputc
        mov     al,' '
        call    xputc
        mov     ax,dx                   ; blocks * 64 = KB
        shl     ax,6
        call    0FF00h:0FECh
        mov     si,s_kb
        call    xputs
        pop     word [CURSX]
        pop     es
        pop     ds
        popad
        retf

; test 64 KB at EBX in protected mode; BP = 1 short test.  CF=1 on error
xm_block:
        pushad
        push    es
        pushf
        xor     esi,esi                 ; error flag
        cli
        o32 lgdt [cs:gdtr]
        mov     eax,cr0
        or      al,1
        mov     cr0,eax
        jmp     08h:.pm
.pm:    mov     ax,10h
        mov     es,ax
        cld
        or      bp,bp
        jnz     .short
        mov     edi,ebx                 ; dword = address xor 5AA55AA5h
        mov     ecx,4000h
.w:     mov     eax,edi
        xor     eax,5AA55AA5h
        a32 stosd
        dec     ecx
        jnz     .w
        mov     edi,ebx
        mov     ecx,4000h
.r:     mov     eax,edi
        xor     eax,5AA55AA5h
        a32 scasd
        jne     .bad
        dec     ecx
        jnz     .r
        mov     eax,0A55AA55Ah          ; inverted pattern everywhere
        mov     edi,ebx
        mov     ecx,4000h
        a32 rep stosd
        mov     edi,ebx
        mov     ecx,4000h
        a32 repe scasd
        jne     .bad
        jmp     .zero
.short: mov     eax,ebx
        xor     eax,5AA55AA5h
        mov     [es:ebx],eax
        mov     [es:ebx+0FFFCh],eax
        cmp     [es:ebx],eax
        jne     .bad
        cmp     [es:ebx+0FFFCh],eax
        jne     .bad
.zero:  xor     eax,eax                 ; leave it zeroed like the core
        mov     edi,ebx
        mov     ecx,4000h
        a32 rep stosd
        jmp     .out
.bad:   inc     esi
.out:   mov     ax,18h
        mov     es,ax
        mov     eax,cr0
        and     al,0FEh
        mov     cr0,eax
        jmp     0F000h:.rm
.rm:    popf
        pop     es
        cmp     esi,1                   ; CF=1 if ESI = 0, so flip it
        cmc
        popad
        ret

; the core's putc is 8086 code and may change any 16-bit register
xputc:  pushad
        call    0FF00h:0FE8h
        popad
        ret

xputs:  cs lodsb
        or      al,al
        jz      .end
        call    xputc
        jmp     xputs
.end:   ret

s_ext   db      'EXT test [',0
s_kb    db      ' KB',0

; =========================================================================
; INT 15h
int15:  cmp     ah,88h
        je      i15_88
        cmp     ah,87h
        je      i15_87
        mov     ah,86h
i15_fail:
        push    bp
        mov     bp,sp
        or      byte [bp+6],01h         ; CF
        pop     bp
        iret

i15_88: push    bp
        mov     bp,sp
        sub     sp,REC_MAX
        push    di
        lea     di,[bp-REC_MAX]
        call    cfg_load
        mov     ax,EXTKB_TOTAL
        sub     ax,[ss:di+4+6]          ; reserve
        jae     .ok
        xor     ax,ax
.ok:    pop     di
        mov     sp,bp
        pop     bp
        push    bp
        mov     bp,sp
        and     byte [bp+6],0FEh        ; CF off
        pop     bp
        iret

i15_87: push    bp
        push    ds
        push    es
        pushad
        cmp     cx,8000h
        ja      .bad
        mov     eax,[es:si+12h]         ; source base 0-23
        and     eax,00FFFFFFh
        movzx   edx,byte [es:si+17h]    ; source base 24-31
        shl     edx,24
        or      eax,edx
        mov     ebx,eax
        mov     eax,[es:si+1Ah]         ; destination base 0-23
        and     eax,00FFFFFFh
        movzx   edx,byte [es:si+1Fh]
        shl     edx,24
        or      eax,edx
        mov     edi,eax
        mov     esi,ebx
        movzx   ecx,cx
        in      al,P_A20
        mov     bl,al                   ; A20 as the caller had it
        mov     al,02h                  ; A20 on, never bit 0 (reset)
        out     P_A20,al
        cli
        o32 lgdt [cs:gdtr]
        mov     eax,cr0
        or      al,1
        mov     cr0,eax
        jmp     08h:.pm
.pm:    mov     ax,10h                  ; flat 4 GB
        mov     ds,ax
        mov     es,ax
        cld
        a32 rep movsw
        mov     ax,18h                  ; 64 KB, as real mode expects
        mov     ds,ax
        mov     es,ax
        mov     eax,cr0
        and     al,0FEh
        mov     cr0,eax
        jmp     0F000h:.rm
.rm:    mov     al,bl
        and     al,02h
        out     P_A20,al
        popad
        pop     es
        pop     ds
        pop     bp
        mov     ah,0
        push    bp
        mov     bp,sp
        and     byte [bp+6],0FEh        ; CF off
        or      byte [bp+6],40h         ; ZF on
        pop     bp
        iret
.bad:   popad
        pop     es
        pop     ds
        pop     bp
        mov     ah,02h
        jmp     i15_fail

        align   8
gdt:    dq      0
        db      0FFh,0FFh,00h,00h,0Fh,9Ah,00h,00h   ; 08h code, base F0000h, 16 bit
        db      0FFh,0FFh,00h,00h,00h,92h,0CFh,00h  ; 10h data, flat 4 GB
        db      0FFh,0FFh,00h,00h,00h,92h,00h,00h   ; 18h data, 64 KB
gdt_end:
gdtr:   dw      gdt_end-gdt-1
        dd      0F0000h+gdt

; =========================================================================
; KFN - configuration service, far call
kfn:    cmp     ah,0
        je      kfn_get
        cmp     ah,1
        je      kfn_put
        cmp     ah,2
        je      kfn_rd
        cmp     ah,3
        je      kfn_wr
        stc
        retf
kfn_rd: call    fram_read
        retf
kfn_wr: call    fram_write
        retf

kfn_get:
        push    bp
        mov     bp,sp
        sub     sp,REC_MAX
        push    ds
        push    si
        push    cx
        push    di
        lea     di,[bp-REC_MAX]
        call    cfg_load                ; AL = source
        pop     di
        push    ss
        pop     ds
        lea     si,[bp-REC_MAX]
        mov     cx,REC_MAX
        push    di
        rep     movsb
        pop     di
        pop     cx
        pop     si
        pop     ds
        mov     sp,bp
        pop     bp
        clc
        retf

kfn_put:
        push    bp
        mov     bp,sp
        sub     sp,REC_MAX
        push    es
        push    di
        push    si
        push    cx
        push    bx
        push    dx
        push    ds
        push    ss
        pop     es
        lea     di,[bp-REC_MAX]
        call    cfg_load                ; newest record, AL = source
        mov     dl,al
        mov     bx,[es:di]
        inc     bx                      ; next sequence
        push    di
        add     si,4
        add     di,4
        mov     cx,CFG_LEN
        rep     movsb                   ; caller's data
        pop     di
        mov     [es:di],bx
        mov     byte [es:di+2],CFG_LEN
        mov     byte [es:di+3],CFG_VER
        push    ss
        pop     ds
        mov     si,di
        mov     cx,4+CFG_LEN
        call    crc16
        mov     [di+4+CFG_LEN],ax
        mov     bx,CFG_A                ; write the copy that is not current
        cmp     dl,1
        jne     .tgt
        mov     bx,CFG_B
.tgt:   mov     si,di
        mov     cx,4+CFG_LEN+2
        call    fram_write
        jc      .end
        push    cs
        pop     ds
        mov     si,fram_hdr
        xor     bx,bx
        mov     cx,FRAM_HDR_LEN
        call    fram_write
.end:   pop     ds
        pop     dx
        pop     bx
        pop     cx
        pop     si
        pop     di
        pop     es
        mov     sp,bp
        pop     bp
        retf

fram_hdr:
        db      'K386', CFG_VER, BOARD_REV
FRAM_HDR_LEN    equ     $-fram_hdr

; =========================================================================
; configuration record -> SS:DI (REC_MAX bytes), AL = 0 defaults, 1 A, 2 B
cfg_load:
        push    bp
        mov     bp,sp
        sub     sp,REC_MAX              ; copy B at [bp-REC_MAX]
        push    ds
        push    es
        push    bx
        push    cx
        push    dx
        push    si
        push    ss
        pop     ds
        push    ss
        pop     es
        mov     dh,0                    ; bit 0: A valid, bit 1: B valid
        mov     bx,CFG_A
        mov     cx,REC_MAX
        call    fram_read
        jc      .na
        mov     si,di
        call    cfg_check
        jc      .na
        or      dh,1
.na:    push    di
        lea     di,[bp-REC_MAX]
        mov     bx,CFG_B
        mov     cx,REC_MAX
        call    fram_read
        pop     di
        jc      .nb
        lea     si,[bp-REC_MAX]
        call    cfg_check
        jc      .nb
        or      dh,2
.nb:    mov     al,1
        cmp     dh,1
        je      .done
        cmp     dh,2
        je      .useb
        cmp     dh,3
        jne     .dflt
        mov     ax,[bp-REC_MAX]         ; both valid: B newer?
        sub     ax,[di]
        mov     al,1
        jle     .done                   ; signed: copes with wrap-around
.useb:  lea     si,[bp-REC_MAX]
        mov     al,2
        jmp     .copy
.dflt:  push    cs
        pop     ds
        mov     si,cfg_default
        mov     al,0
.copy:  push    di
        mov     cx,REC_MAX
        rep     movsb
        pop     di
.done:  pop     si
        pop     dx
        pop     cx
        pop     bx
        pop     es
        pop     ds
        mov     sp,bp
        pop     bp
        ret

; record at DS:SI valid?  CF=1 if not
cfg_check:
        push    ax
        push    bx
        push    cx
        cmp     byte [si+3],CFG_VER
        jne     .bad
        movzx   cx,byte [si+2]
        cmp     cx,CFG_LEN
        jb      .bad
        cmp     cx,REC_MAX-6
        ja      .bad
        mov     bx,cx
        add     cx,4
        call    crc16
        cmp     ax,[si+bx+4]
        jne     .bad
        clc
        jmp     .end
.bad:   stc
.end:   pop     cx
        pop     bx
        pop     ax
        ret

; CRC-16/CCITT-FALSE of CX bytes at DS:SI -> AX
crc16:  push    bx
        push    cx
        push    si
        mov     bx,0FFFFh
        jcxz    .end
.byte:  lodsb
        xor     bh,al
        push    cx
        mov     cx,8
.bit:   shl     bx,1
        jnc     .nx
        xor     bx,1021h
.nx:    loop    .bit
        pop     cx
        loop    .byte
.end:   mov     ax,bx
        pop     si
        pop     cx
        pop     bx
        ret

cfg_default:
        dw      0                       ; sequence
        db      CFG_LEN, CFG_VER
        db      0, 0, 0, 0              ; flags, 387 detect, wait states, -
        dw      0, 0                    ; RAM disk, reserve
        times   REC_MAX-($-cfg_default) db 0

; =========================================================================
; FRAM over I2C, port 9Ah

; BX address, CX count, ES:DI buffer.  CF=1 if the FRAM does not answer
fram_read:
        push    ax
        push    cx
        push    dx
        push    di
        jcxz    .err
        call    fram_addr
        jc      .err
        call    i2c_start               ; repeated start
        mov     al,FRAM_R
        call    i2c_wbyte
        jc      .err
.loop:  xor     dl,dl                   ; ACK
        cmp     cx,1
        jne     .rd
        mov     dl,1                    ; NACK on the last byte
.rd:    call    i2c_rbyte
        stosb
        loop    .loop
        call    i2c_stop
        clc
        jmp     .end
.err:   call    i2c_stop
        stc
.end:   pop     di
        pop     dx
        pop     cx
        pop     ax
        ret

; BX address, CX count, DS:SI data.  CF=1 if the FRAM does not answer
fram_write:
        push    ax
        push    cx
        push    si
        jcxz    .err
        call    fram_addr
        jc      .err
.loop:  lodsb
        call    i2c_wbyte
        jc      .err
        loop    .loop
        call    i2c_stop
        clc
        jmp     .end
.err:   call    i2c_stop
        stc
.end:   pop     si
        pop     cx
        pop     ax
        ret

; start, device address for writing, address BX
fram_addr:
        call    i2c_start
        mov     al,FRAM_W
        call    i2c_wbyte
        jc      .end
        mov     al,bh
        call    i2c_wbyte
        jc      .end
        mov     al,bl
        call    i2c_wbyte
.end:   ret

; lines to AL (bit 0 SCL, bit 1 SDA), then a short wait
i2c_out:
        out     P_I2C,al
        push    cx
        mov     cx,8
.w:     loop    .w
        pop     cx
        ret

i2c_start:
        mov     al,03h                  ; both released (also for a repeated start)
        call    i2c_out
        mov     al,01h                  ; SDA low while SCL high
        call    i2c_out
        mov     al,00h
        jmp     i2c_out

i2c_stop:
        mov     al,00h
        call    i2c_out
        mov     al,01h                  ; SCL up, SDA still low
        call    i2c_out
        mov     al,03h                  ; SDA up while SCL high
        jmp     i2c_out

; AL -> bus, CF=1 without ACK
i2c_wbyte:
        push    cx
        mov     ah,al
        mov     cx,8
.bit:   xor     al,al
        shl     ah,1
        jnc     .z
        mov     al,02h
.z:     call    i2c_out                 ; data, SCL low
        or      al,01h
        call    i2c_out                 ; SCL high
        and     al,02h
        call    i2c_out                 ; SCL low
        loop    .bit
        mov     al,02h                  ; release SDA for the ACK
        call    i2c_out
        mov     al,03h
        call    i2c_out
        in      al,P_I2C
        mov     ah,al
        mov     al,02h
        call    i2c_out                 ; SCL low
        test    ah,02h
        jz      .ack
        stc
        jmp     .end
.ack:   clc
.end:   pop     cx
        ret

; bus -> AL; DL = 0 answer with ACK, 1 with NACK
i2c_rbyte:
        push    cx
        push    bx
        xor     bl,bl
        mov     cx,8
.bit:   mov     al,02h                  ; SDA released, SCL low
        call    i2c_out
        mov     al,03h                  ; SCL high
        call    i2c_out
        in      al,P_I2C
        shr     al,2                    ; SDA (bit 1) -> CF
        rcl     bl,1
        mov     al,02h
        call    i2c_out
        loop    .bit
        mov     al,dl
        shl     al,1                    ; ACK: SDA low, NACK: released
        call    i2c_out
        or      al,01h
        call    i2c_out
        and     al,02h
        call    i2c_out
        mov     al,bl
        pop     bx
        pop     cx
        ret

; =========================================================================
; MKROM.PY checks that this ends below F000:EFFF (the last byte there is
; the checksum of the extension)
