# K235FW – Firmware 2.5 für K235 und K235+

*English below.*

## Deutsch

Neue Firmware für die 16-Bit-Prozessormodule der NCR Decision Mate V mit
Interruptcontroller: die originale **K235** von NCR und die **K235+**. Sie
ist speziell für die beiden Neuentwicklungen entstanden, die im Forum des
[VzEkC e.V.](https://forum.classic-computing.de/forum/index.php?thread/35252-ncr-dmv-neue-erweiterungen/)
entwickelt wurden: die Speicherkarte **K0815** (1 MB SRAM) und das
16-Bit-Modul **K235+** (1 MB Adressraum, EPROM nur oben im Adressraum).

**Stand: in MAME getestet, ein Test auf echter Hardware steht noch aus.**

### Welche Fassung?

Seit 2.5 gibt es zwei Fassungen aus derselben Quelle:

| Datei | für | CRC32 |
|---|---|---|
| [`k235_fw25_512.bin`](k235_fw25_512.bin) | **K235 und K235+ bis 512 KB**: nur Hauptplatine, K200, K202, K208 oder K0815 mit GAL „-512“. Der 8203 darf stecken. Ohne „L“. | `2affa4b7` |
| [`k235_fw25_1m.bin`](k235_fw25_1m.bin) | **K235+ mit K0815** (GAL „+4“, S3 alle ON) **und ausgebautem 8203**: 1020 KB, „L“ begrenzt auf 512 KB | `bebd156a` |

Beide 4 KB, 2732. Der Grund für die Trennung: Der DRAM-Controller
**8203** auf der Hauptplatine hat PCS/ an **BA19**. Auf einen Buszugriff
über 512 KB antwortet er nie (kein XACK/), und der Prozessor wartet für
immer — gleich welche Speicherkarte steckt. 2.4 tastete auf der K235+
die Bänke über 512 KB ab und blieb deshalb mit gestecktem 8203 hängen.
Die Fassung **/512** greift nie über 512 KB, weder im Speichertest noch im
Monitor. Die Fassung **/1M** braucht den ausgebauten 8203 (XACK/ an
Masse gebrückt); das geht nur mit der K0815, denn K200–K208 und die 64 KB
der Hauptplatine sind reines DRAM am 8203. Einzelheiten:
`docs/DMV-Module-und-Anschluesse.md`, Abschnitt 3.

### Was neu ist

- **Speichertest** in 4-KB-Blöcken mit drei Mustern (Adresse, 55AAh,
  AA55h), etwa doppelt so schnell wie das Original. Er hört beim ersten
  Block auf, der kein RAM ist oder nur die Bank 512 KB tiefer spiegelt.
  Damit stimmt er auf allen Ausbaustufen. Danach ist der Speicher wie beim
  Original mit Nullen gefüllt.
- **Anzeige** mittig: „NCR“ in weißen Blockbuchstaben in einem roten Feld
  (Mono: helles Feld, dunkle Buchstaben), darunter „Decision Mate V“,
  „[L] limit 1MB card to 512KB - [S] skip RAM test - [M] enter ROM
  monitor“ und ein Balken „RAM test“ mit
  hochzählender KB-Angabe (Kartentyp aus der Kennung im Hauptplatinen-ROM). Fehler zeigen Adresse,
  Soll- und Ist-Wert und die Bitmaske und warten auf CR oder etwa 10 s.
- **„M“ während des Tests** springt danach in den Monitor, **„S“** bricht
  die Musterprüfung ab. In beiden Fällen wird der Rest des Speichers noch
  gezählt und gelöscht, `0:FE06` stimmt also.
- **„L“ während des Tests** (nur /1M) begrenzt auf 512 KB (`0:FE06` = 7) bis zum
  nächsten Einschalten oder Reset. Damit laufen Systeme, die mit 1 MB nicht
  zurechtkommen, unverändert auf der K235+ mit K0815, z. B. NCR MS-DOS 2.11
  und CP/M-86 mit GSX-86 (DR-Draw).
- **Monitor ohne Passwort**, Groß- und Kleinbuchstaben, mit Speichertest
  `Z`, Intel-HEX-Laden `L`, Einzelschritt und Haltepunkt.
- **Terminalbedienung**: Steckt eine K211 auf IFSEL 1A, laufen Test und
  Monitor zusätzlich seriell mit 9600 8N1. Vor dem Booten schaltet die
  Firmware die K211 wieder ab, wie das Betriebssystem sie erwartet.

| Ausbau | K235 (/512) | K235+ (/512) | K235+ (/1M) |
|---|---|---|---|
| nur Hauptplatine, 64 KB | 64 KB | 64 KB | hängt (8203) |
| K200, 128 KB | 128 KB | 128 KB | hängt (8203) |
| K202, 256 KB | 256 KB | 256 KB | hängt (8203) |
| K208, 512 KB | 512 KB | 512 KB | hängt (8203) |
| K0815 „-512“, 8203 gesteckt oder nicht | 512 KB | 512 KB | — |
| K0815 „+4“, 8203 gesteckt | — | 512 KB | hängt; mit „L“ 512 KB |
| K0815 „+4“, 8203 ausgebaut | — | 512 KB | 1020 KB |

„Hängt (8203)“: Die /1M tastet über 512 KB ab, und der gesteckte 8203
antwortet dort nicht. Mit „L“ rechtzeitig gedrückt läuft sie bis 512 KB,
gedacht ist sie dafür aber nicht. Die alte K235 braucht an der K0815 die
GAL „-512“; mit „+4“ blenden Karte und EPROM oben beide ein.

Die alte K235 blendet ihr EPROM in den oberen 512 KB ein, deshalb bleibt es
dort bei 512 KB. In `0:FE06` steht wie bisher die Zahl der Bänke über
Bank 0; eine angebrochene letzte Bank zählt mit (15 bei 1020 KB).
Betriebssysteme müssen auf der K235+ unterhalb von FF000h bleiben.

Unverändert aus dem NCR-ROM 33473 übernommen: die Einsprünge FF00:0000 und
FF00:0003, das Postfach-Protokoll zum Z80, der 8259-Test sowie die Treiber
für Bildschirm und Tastatur. FF00:0632 führt weiter in den Monitor.

### Monitor

Einstieg: „M“ während des Speichertests, oder von außen über FF00:0632
bzw. das Kommando 0 im Postfach (so springt z. B. DMVMON hinein). Prompt `*`, alle Zahlen hexadezimal, Adresse `a` =
`seg:off` oder nur `off`. Ctrl-C bricht ab, Ctrl-S hält die Ausgabe an.

| Befehl | Wirkung |
|---|---|
| `D [a [n]]` | Speicher zeigen (Hex und ASCII), `D` allein macht weiter |
| `E a b b …` | Bytes schreiben; `E a` allein: Byte für Byte ändern, `.` beendet |
| `F a n b` | Füllen |
| `M a n a2` | Kopieren |
| `C a n a2` | Vergleichen |
| `S a n b …` | Suchen (bis 16 Byte) |
| `I p` / `O p b` | Port lesen / schreiben |
| `R` / `R rr v` | Register zeigen / setzen |
| `G [a [bp]]` | Starten, wahlweise mit Haltepunkt |
| `T [n]` | Einzelschritte |
| `Z [s1 [s2]]` | RAM-Test der Segmente s1 bis s2 (zerstört den Inhalt) |
| `L` | Intel-HEX laden (über die K211) |
| `X` | Firmware, RAM, Postfach FE00–FE0F, K211, 8087 |
| `Q` | nach „M“: Selbsttest neu, danach bootet der Z80; nach einem Einstieg von außen: Kaltstart des Z80 wie nach dem Einschalten (mit einem Selbsttest) |
| `?` | Kurzhilfe |

Der Monitor legt seinen Speicher in die Interruptvektoren C2h–DFh und
E1h–FFh (0:0308–03FF ohne INT E0h). NCR MS-DOS 2.11, MS-DOS 3.3 für die DMV,
CP/M-86 und das p-System stellen dort nur Platzhalter ab. Steigt man aus
einem laufenden System ein (DMVMON), bleibt dessen Speicher also unberührt
und lässt sich ansehen; die RAM-Größe in Kopfzeile und `X` misst der
Monitor dabei neu. Der Speichertest beim Einschalten prüft Bank 0 deshalb
erst ab 0:0400.

Für `Q` nach einem Einstieg von außen legt der Monitor einen Kaltstart
(`OUT (11h),A`, `RST 0`) dorthin, wo alle Hauptplatinen-ROMs den Z80 beim
Start eines 16-Bit-Systems parken (0:F110). Ein Programm kann denselben Weg
für einen Neustart aus DOS heraus gehen.

Am Ende des Selbsttests wählt die Firmware am Festplattencontroller
(K012, WD1001) Einheit 0 an. Das Z80-ROM fragt vor dem Start von Platte
„bereit“ ab, bevor es selbst eine Einheit wählt, und DOS hinterlässt
Einheit 3 angewählt. Ohne diesen Schritt endete ein Neustart aus dem
Monitor bei „WAITING FOR FIX-DISK“; nur das Einschalten setzt den
Controller zurück.

### Einbau

- **K235:** an Stelle des EPROMs 33473 (2732), Fassung /512.
- **K235+:** EPROM 2732 in E2, J1 auf 2-3, J2 und J3 offen, S3 alle ON
  (4-KB-Fenster FF000h–FFFFFh). /512 bis 512 KB, /1M nur mit K0815 „+4“
  und ausgebautem 8203 (Pin 29 XACK/ an Pin 20 GND).
- **MAME:** in [rfka01/mame](https://github.com/rfka01/mame) (`master`)
  als BIOS-Optionen `fw25_512` (K235 und K235+, für die K235+ Vorgabe) und
  `fw25_1m` (nur K235+), z. B. `dmv -slot7a k235,bios=fw25_512` oder
  `dmv -slot7a k235p,bios=fw25_1m -slot3 k0815`. Den 8203 nimmt man dort
  unter „Machine Configuration“ → „DRAM controller 8203“ heraus.
  Für die Terminalbedienung zusätzlich `-slot4 k211 -bitb socket.127.0.0.1:2323`
  und vorher ein Programm, das auf diesem Port lauscht (z. B. `ncat -l -C 127.0.0.1 2323`).

Für K230 und K231 (ROM 32167, ohne 8259) ist die Firmware nicht geeignet.

### Dateien

| | |
|---|---|
| `k235_fw25_512.bin` | Fassung /512 |
| `k235_fw25_1m.bin` | Fassung /1M |
| `Sourcen/K235FW.ASM` | Quelle (nasm), nur der neue Code |
| `Sourcen/MKROM.PY` | baut die Firmware aus dem Original-ROM 33473: `python MKROM.PY dmv_int_8088_pic_33473.bin k235_fw25_512.bin 512` bzw. `… k235_fw25_1m.bin 1m` |

## English

New firmware for the 16-bit processor modules with interrupt controller of
the NCR Decision Mate V: the original NCR **K235** and the **K235+**. It was
written for the two new developments from the
[VzEkC e.V.](https://forum.classic-computing.de/forum/index.php?thread/35252-ncr-dmv-neue-erweiterungen/)
forum: the **K0815** memory card (1 MB SRAM) and the **K235+** 16-bit module
(1 MB address space, EPROM only at the top).

**Status: tested in MAME, a test on real hardware is still pending.**

### Which build?

Since 2.5 there are two builds from the same source:

| File | for | CRC32 |
|---|---|---|
| [`k235_fw25_512.bin`](k235_fw25_512.bin) | **K235 and K235+ up to 512 KB**: mainboard only, K200, K202, K208 or K0815 with the "-512" GAL. The 8203 may stay. No "L". | `2affa4b7` |
| [`k235_fw25_1m.bin`](k235_fw25_1m.bin) | **K235+ with K0815** ("+4" GAL, S3 all ON) **and the 8203 removed**: 1020 KB, "L" limits to 512 KB | `bebd156a` |

Both 4 KB, 2732. The reason for the split: the **8203** DRAM controller on
the mainboard has PCS/ on **BA19**. It never answers a bus cycle above
512 KB (no XACK/), and the processor waits forever, whatever memory card is
fitted. 2.4 probed the banks above 512 KB on the K235+ and hung with the
8203 fitted. The **/512** build never accesses anything above 512 KB,
neither in the memory test nor in the monitor. The **/1M** build needs the
8203 removed (XACK/ bridged to ground), which only works with the K0815:
K200–K208 and the 64 KB on the mainboard are plain DRAM driven by the 8203.
Details: `docs/DMV-Module-und-Anschluesse.md`, section 3.

### What is new

- **Memory test** in 4 KB blocks with three patterns (address, 55AAh,
  AA55h), about twice as fast as the original. It stops at the first block
  that is no RAM or only mirrors the bank 512 KB below, so it is right for
  every configuration. Afterwards the RAM is zeroed like the original
  leaves it.
- **Display** centred: "NCR" in white block letters in a red box (mono:
  lit box, dark letters), below it "Decision Mate V", "[L] limit 1MB card to
  512KB - [S] skip RAM test - [M] enter ROM monitor" and a "RAM test" bar
  with a KB counter (board type from the
  id in the mainboard ROM). Errors show address, written and read value and
  the bit mask, then wait for CR or about 10 s.
- **"M" during the test** enters the monitor afterwards, **"S"** skips the
  pattern test. In both cases the rest of the RAM is still sized and
  cleared, so `0:FE06` is right.
- **"L" during the test** (/1M only) limits the RAM to 512 KB (`0:FE06` = 7) until
  the next power-on or reset. Systems that cannot cope with 1 MB then run
  unchanged on a K235+ with K0815, e.g. NCR MS-DOS 2.11 and CP/M-86 with
  GSX-86 (DR-Draw).
- **Monitor without password**, upper and lower case, with RAM test `Z`,
  Intel HEX loader `L`, single step and breakpoint.
- **Terminal operation**: with a K211 on IFSEL 1A the test and the monitor
  also run on the serial port at 9600 8N1. Before booting the firmware
  switches the K211 off again, as the operating system expects it.

| Configuration | K235 (/512) | K235+ (/512) | K235+ (/1M) |
|---|---|---|---|
| mainboard only, 64 KB | 64 KB | 64 KB | hangs (8203) |
| K200, 128 KB | 128 KB | 128 KB | hangs (8203) |
| K202, 256 KB | 256 KB | 256 KB | hangs (8203) |
| K208, 512 KB | 512 KB | 512 KB | hangs (8203) |
| K0815 "-512", 8203 fitted or not | 512 KB | 512 KB | — |
| K0815 "+4", 8203 fitted | — | 512 KB | hangs; with "L" 512 KB |
| K0815 "+4", 8203 removed | — | 512 KB | 1020 KB |

"Hangs (8203)": /1M probes above 512 KB, and the fitted 8203 does not
answer there. With "L" pressed in time it runs up to 512 KB, but it is not
meant for that. The old K235 needs the "-512" GAL on the K0815; with "+4"
card and EPROM both answer at the top.

The old K235 maps its EPROM into the upper 512 KB, so it stays at 512 KB.
`0:FE06` holds the number of banks above bank 0 as before; a partial last
bank counts (15 for 1020 KB). Operating systems must stay below FF000h on
the K235+.

Kept unchanged from the NCR ROM 33473: the entries FF00:0000 and
FF00:0003, the mailbox protocol with the Z80, the 8259 test and the screen
and keyboard drivers. FF00:0632 still enters the monitor.

### Monitor

Entry: "M" during the memory test, or from outside via FF00:0632 or
command 0 in the mailbox (that is how DMVMON gets in). Prompt `*`, all numbers hexadecimal, address `a` = `seg:off` or just
`off`. Ctrl-C aborts, Ctrl-S pauses the output.

| Command | Action |
|---|---|
| `D [a [n]]` | dump memory (hex and ASCII), `D` alone continues |
| `E a b b …` | write bytes; `E a` alone: edit byte by byte, `.` ends |
| `F a n b` | fill |
| `M a n a2` | move |
| `C a n a2` | compare |
| `S a n b …` | search (up to 16 bytes) |
| `I p` / `O p b` | read / write port |
| `R` / `R rr v` | show / set registers |
| `G [a [bp]]` | go, optionally with breakpoint |
| `T [n]` | single steps |
| `Z [s1 [s2]]` | RAM test of segments s1 to s2 (destroys the contents) |
| `L` | load Intel HEX (via the K211) |
| `X` | firmware, RAM, mailbox FE00–FE0F, K211, 8087 |
| `Q` | after "M": self test again, then the Z80 boots; after an entry from outside: cold start of the Z80 as at power-on (with one self test) |
| `?` | short help |

The monitor keeps its RAM in the interrupt vectors C2h–DFh and E1h–FFh
(0:0308–03FF without INT E0h). NCR MS-DOS 2.11, MS-DOS 3.3 for the DMV,
CP/M-86 and the p-System only park dummy vectors there. Entering from a
running system (DMVMON) therefore leaves its memory untouched for
inspection; the monitor measures the RAM size for its header line and `X`
again. For that reason the memory test at power-on checks bank 0 from
0:0400 on.

For `Q` after an entry from outside the monitor puts a cold start
(`OUT (11h),A`, `RST 0`) where every mainboard ROM parks the Z80 when it
starts a 16-bit system (0:F110). A program can use the same way to reboot
from DOS.

At the end of the self test the firmware selects unit 0 on the hard disk
controller (K012, WD1001). The Z80 ROM asks for READY before it selects a
unit itself when booting from disk, and DOS leaves unit 3 selected.
Without this step a reboot from the monitor ended at "WAITING FOR
FIX-DISK"; only power-on resets the controller.

### Installation

- **K235:** in place of EPROM 33473 (2732), build /512.
- **K235+:** EPROM 2732 in E2, J1 on 2-3, J2 and J3 open, S3 all ON (4 KB
  window FF000h–FFFFFh). /512 up to 512 KB, /1M only with K0815 "+4" and
  the 8203 removed (pin 29 XACK/ to pin 20 GND).
- **MAME:** in [rfka01/mame](https://github.com/rfka01/mame) (`master`) as
  BIOS options `fw25_512` (K235 and K235+, default for the K235+) and
  `fw25_1m` (K235+ only), e.g. `dmv -slot7a k235,bios=fw25_512` or
  `dmv -slot7a k235p,bios=fw25_1m -slot3 k0815`. The 8203 is removed under
  "Machine Configuration" → "DRAM controller 8203". For terminal operation add
  `-slot4 k211 -bitb socket.127.0.0.1:2323` and start a program listening on
  that port first (e.g. `ncat -l -C 127.0.0.1 2323`).

Not suitable for the K230 and K231 (ROM 32167, no 8259).

### Files

| | |
|---|---|
| `k235_fw25_512.bin` | build /512 |
| `k235_fw25_1m.bin` | build /1M |
| `Sourcen/K235FW.ASM` | source (nasm), new code only |
| `Sourcen/MKROM.PY` | builds the firmware from the original ROM 33473: `python MKROM.PY dmv_int_8088_pic_33473.bin k235_fw25_512.bin 512` or `… k235_fw25_1m.bin 1m` |
