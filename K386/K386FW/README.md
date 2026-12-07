# K386FW – Firmware 0.2 für die K386

*English below.*

## Deutsch

Firmware für die fiktive 386SX-Karte **K386** (siehe [`../README.md`](../README.md)). Sie baut auf der Firmware 2.5/1M der K235+ auf ([`../../K235FW`](../../K235FW)) und ergänzt, was der 386 braucht.

**Stand: in MAME noch nicht bestätigt.** 0.1 scheiterte dort am 8259/8253-Test des Kerns (siehe unten). Die Erweiterung ist in einem x86-Emulator geprüft (`Sourcen/TEST386.PY`, Unicorn): Reset-Pfad bis zum Sprung in den Kern, Speichertest über 1 MB, INT 15h AH=87h/88h und die Konfiguration gegen ein nachgebildetes FRAM.

### Aufbau

| Datei | |
|---|---|
| [`k386_fw02.bin`](k386_fw02.bin) | 128 KB, das Abbild der Flash (FE0000h–FFFFFFh), CRC32 `b41dfcc7` |

| Flash | 386 im Real Mode | Inhalt |
|---|---|---|
| 00000h–0FFFFh | – | Reserve (FFh), nur im Protected Mode erreichbar |
| 10000h–1EFFFh | F000:0000–EFFF | K386-Erweiterung (`K386EXT.ASM`), letztes Byte = Prüfsumme der 60 KB |
| 1F000h–1FFFFh | FF00:0000–0FFF | K235-Kern: Firmware 2.5/1M, mit `-dK386` gebaut (Unterschiede siehe unten) |

Ablauf nach dem Reset: Der Reset-Vektor des Kerns springt nach F000:0010. Die Erweiterung erkennt den 387 und setzt CR0, liest die Konfiguration aus dem FRAM, schreibt RUN und A20 nach Port 94h und springt dann nach FF00:0003 – ab da läuft alles wie mit der K235+. Der Speichertest des Kerns hört am Firmwarefenster F0000h auf und meldet 960 KB; danach ruft der Kern F000:0013 auf, und die Erweiterung prüft 100000h–FDFFFFh im Protected Mode. Zeile 18 zeigt dann `EXT test [##############+] 15232 KB`, ein `#` je MB.

Der Kern unterscheidet sich von der 2.5/1M in drei Punkten:

- Reset-Vektor nach F000:0010, Aufruf von F000:0013 nach dem Speichertest
- **DELAY (0522h)**: NCRs Schleife aus 33473 zählt 12820 Durchläufe je CX, auf dem 8088 etwa 0,1 s, auf dem 386 mit 25 MHz nur etwa 6 ms. Der 8259/8253-Test (PICTEST, 023Ch) wartet ein DELAY auf Kanal 2 des PIT (16,7 ms) und meldete den 16-Bit-Prozessor deshalb als defekt; die Z80 zeigte `16 BIT NOT IMPLEMENTED`. Für den 386 zählt DELAY jetzt 4 × 65536 Durchläufe je CX, wieder etwa 0,1 s.
- FF00:0FE8 und FF00:0FECh sind Far-Einsprünge in `putc` und `putdec` des Kerns für die Ausgaben der Erweiterung

### Schnittstelle für Betriebssystem und Werkzeuge

Kopf bei **F000:0000**: `'K386FW'`, Version (Haupt-, Nebennummer), Far-Zeiger auf den INT-15h-Dienst (+8), Far-Zeiger auf den Konfigurationsdienst KFN (+0Ch); bei +10h und +13h stehen die Einsprünge für den Reset und den Speichertest. Daran erkennt ein Betriebssystem die K386; auf einer K230/K235 steht dort das gespiegelte 8088-ROM.

**INT 15h** setzt das Betriebssystem selbst auf den Zeiger aus dem Kopf (IO.SYS und DRBIOS füllen die Vektortabelle beim Start neu):

| AH | |
|---|---|
| 88h | Extended Memory in KB: 15232 (100000h–FDFFFFh) abzüglich der Reserve aus der Konfiguration |
| 87h | Blockverschiebung wie beim PC/AT: ES:SI auf die Deskriptortabelle (Quelle +10h, Ziel +18h), CX Worte bis 8000h. Im Protected Mode, A20 für die Dauer frei, Interrupts gesperrt. Erfolg: AH=0, CF=0, ZF=1 |
| sonst | AH=86h, CF=1 |

**KFN** (Far-Call, CF=1 bei Fehler):

| AH | |
|---|---|
| 0 | aktuellen Konfigurationssatz nach ES:DI (64 Byte), AL = 0 Vorgaben, 1 Kopie A, 2 Kopie B |
| 1 | Konfiguration speichern: Datenbytes ab DS:SI+4 (wie im Satz); Folgenummer, Länge, Format und CRC setzt die Firmware, geschrieben wird die ältere Kopie |
| 2 | FRAM lesen: BX Adresse, CX Anzahl (ab 1), ES:DI Puffer |
| 3 | FRAM schreiben: BX Adresse, CX Anzahl (ab 1), DS:SI Daten |

### Konfiguration im FRAM

| Adresse | |
|---|---|
| 0000h | Kopf `'K386'`, Format, Platinenrevision |
| 0100h | Kopie A |
| 0200h | Kopie B |

Satz: +0 Folgenummer (Wort), +2 Länge der Daten (8), +3 Format (1), +4 Daten, danach CRC-16/CCITT-FALSE über alles davor. Die Kopie mit der höheren Folgenummer gilt; ein leeres FRAM ergibt die Vorgaben (alles 0).

| Daten | |
|---|---|
| +0 | Bit 0 RUN, Bit 1 A20 frei, Bit 2 kurzer Speichertest, Bit 3 Monitor beim Start, Bit 4 serielle Konsole, Bit 5 Grenze 512 KB |
| +1 | 387: 0 erkennen, 1 vorhanden, 2 nicht vorhanden |
| +2 | Wartezustände, +3 frei |
| +4 | RAM-Disk in KB (Wort) |
| +6 | Reserve in KB (Wort), wird von INT 15h AH=88h abgezogen |

0.2 wertet RUN, A20, „kurzer Speichertest" (nur erstes und letztes Doppelwort je 64 KB über 1 MB), 387 und die Reserve aus.

### Bauen und prüfen

```
python Sourcen/MKROM.PY dmv_int_8088_pic_33473.bin k386_fw02.bin
pip install unicorn
python Sourcen/TEST386.PY k386_fw02.bin
```

Wie bei K235FW braucht der Bau das Original-ROM 33473 (CRC32 `104195dc`) und NASM. Der Test braucht einige Minuten, fast alles davon für den Speichertest über 15 MB im Emulator.

### Noch offen

- Setup-Befehl im Monitor (Konfiguration ändern)
- „Monitor beim Start", „serielle Konsole" und „Grenze 512 KB" aus der Konfiguration in den Kern übernehmen
- Ergebnis des Speichertests über 1 MB an INT 15h AH=88h weitergeben
- INT 15h in IO.SYS (MS-DOS 3.3) und DRBIOS (DR DOS 3.41) einhängen, Werkzeug zum Einstellen in `dmv_os`
- Flash aus dem laufenden System beschreiben

## English

Firmware for the fictional 386SX card **K386**. It builds on the K235+ firmware 2.5/1M and adds what the 386 needs. **Status: not yet confirmed in MAME** (0.1 failed the 8259/8253 test of the core there); the extension is checked in an x86 emulator (`Sourcen/TEST386.PY`).

- `k386_fw02.bin`: the 128 KB flash image (FE0000h–FFFFFFh). 00000h–0FFFFh reserve, 10000h–1EFFFh the K386 extension (F000:0000 in real mode), 1F000h–1FFFFh the K235 core built with `-dK386`: reset vector into the extension, a call of the memory test above 1 MB, far entries to putc/putdec, and a DELAY stretched for the 386 (NCR's loop is ~6 ms there, too short for the PIT test, which then reported the 16-bit processor as faulty).
- After reset the extension detects the 387 and sets CR0, reads the configuration from the FRAM, writes RUN and A20 to port 94h and enters FF00:0003, so everything after that is the K235+ firmware. Its memory test stops at the firmware window (960 KB), then the extension tests 100000h–FDFFFFh in protected mode and shows `EXT test [...] 15232 KB`.
- Header at F000:0000: `'K386FW'`, version, far pointers to the INT 15h service (+8) and the configuration service KFN (+0Ch). The operating system installs INT 15h itself.
- INT 15h AH=88h (15232 KB less the configured reserve), AH=87h (PC/AT block move, done in protected mode). KFN: AH=0 get, AH=1 save the configuration, AH=2/3 raw FRAM read/write.
- Build: `python Sourcen/MKROM.PY dmv_int_8088_pic_33473.bin k386_fw02.bin` (needs ROM 33473 and NASM). Test: `python Sourcen/TEST386.PY k386_fw02.bin` (needs `pip install unicorn`, takes some minutes).
