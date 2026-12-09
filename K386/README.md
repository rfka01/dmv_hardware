# K386 – 386-Prozessormodul für die NCR Decision Mate V

*English summary below.*

## Deutsch

Fiktive Karte (homebrew, kein NCR-Produkt): Was NCR hätte bauen können, wenn die DMV nicht zugunsten der IBM-Kompatibilität aufgegeben worden wäre – ein Gegenstück zum Intel Inboard 386 im Format der K235. Ausgelegt so, dass man sie heute tatsächlich fertigen könnte.

**Stand: Entwurf, nur als Gerät in MAME vorhanden (rfka01/mame, `src/devices/bus/dmv/k386.cpp`). Gebaut ist nichts.**

### Eckdaten

| | |
|---|---|
| Prozessor | 386SX, 25 MHz (CLK2 = 50 MHz), PQFP-100 |
| Coprozessor | 387SX optional, PLCC-68-Sockel |
| Speicher | 16 MB SRAM auf der Karte (4× IS61WV204816BLL-10, 2M×16, 3,3 V) |
| Firmware | Flash 16 Bit am SRAM-Bus (SST39VF401C, 256K×16), sichtbar bei FE0000–FFFFFF und im Real-Mode-Fenster F0000–FFFFF |
| Interrupts | 82C59A an 90h/91h, Belegung und DIP-Schalter S1/S2 wie K235 |
| Uhr | MM58167 an den Ports der K803, IFSEL per DIP-Schalter (Werkseinstellung 4B = C8h–CFh), Batterie CR2032 |
| Konfiguration | I²C-FRAM 32 KB (MB85RC256V), batterielos |
| Slot | J7A (Prozessorslot, Stecker P107) – Ersatz für K230/K235/K235+ |
| Mitspieler | K234 (68008) und K238 (Z8001) in J7 |

### Systemvoraussetzung (einzige unterstützte Konfiguration)

- **8203 entfernt, XACK/ (Pin 29) nach GND (Pin 20) gebrückt** (CONFIG „DRAM controller 8203" in MAME)
- **keine Speicherkarte** in J1 (K200/K202/K208), **keine K0815**
- **keine K803** (die Uhr sitzt auf der K386)

Die K386 ist dann der gesamte Speicher der Maschine: Sie hält TRAMD/ dauerhaft low und bedient den Busadressraum BA0–BA19 (1 MB) aus ihrem SRAM, für jeden Busmaster.

### Speicher

### Sicht der Busmaster (Z80, DMA, K234, K238)

| Busmaster | sieht |
|---|---|
| Z80, DMA | Bänke 0–7 (Bank-Latch auf BA16–BA18) = untere 512 KB des SRAM |
| K234 | 512 KB |
| K238 | 1 MB |

Das RAMDIS-Flipflop der Hauptplatine wird nachgebildet wie IC1 der K0815: gesetzt durch RESET und I/O auf 11h, gelöscht durch 10h (18h/19h als Spiegel, BA3 nicht dekodiert), DMA-Zyklen zählen nicht. Bei gesetztem RAMDIS bleibt die Karte in x0000–x1FFF jeder Bank vom Bus weg, damit das Boot-ROM der Hauptplatine sichtbar ist.

Ein EPROM-Loch auf dem Bus gibt es nicht: Die Flash liegt lokal.

### Sicht des 386

| Adresse | Inhalt |
|---|---|
| 000000–0FFFFF | DMV-Speicher, dieselben Bytes wie für die Busmaster; bei gesetztem RAMDIS gehen x0000–x1FFF über den Bus |
| 0F0000–0FFFFF | Firmwarefenster (oberste 64 KB der Flash), nur für den 386: F000:0000–EFFF die K386-Erweiterung, FF00:0000 der K235-Kern mit den Einsprüngen FF00:0000/0003. DOS bekommt 960 KB, die anderen Busmaster sehen dort RAM. |
| 100000–FDFFFF | SRAM, nur lokal (Extended Memory) |
| FE0000–FFFFFF | Flash, 128-KB-Fenster; Reset-Vektor FFFFF0 |

Kohärenz ist durch die Bauweise gegeben: DMA schreibt direkt in das SRAM, das der 386 liest. Fremde Buszyklen schiebt das CPLD per Cycle-Stealing zwischen 386-Zyklen.

### I/O

Alle I/O-Zugriffe des 386 gehen auf den DMV-Bus (BA0–BA7), außer den lokal dekodierten Ports:

| Port | Funktion |
|---|---|
| 90h/91h | 82C59A |
| 92h | Bit 0: Reset des 386 (wie PS/2-Port 92h); Bit 1: A20 freigeben |
| 94h CTRL | Bit 0: RUN (0 = K235-Verhalten, 1 = 386 läuft bei HOLD/SWITCH16 weiter); Bit 1: A20 (Spiegel von 92h Bit 1) |
| 97h STATUS | Bit 0: SWITCH16, Bit 1: HOLD, Bit 2: RAMDIS, Bit 3: 387 vorhanden (lesen) |
| 9Ah | I²C zum FRAM: Bit 0 SCL, Bit 1 SDA (1 = freigeben); lesen Bit 1 = SDA |
| 9Eh / 9Fh | Revision / Kennung 86h (lesen) |

D0h–D7h (SWITCH16) und D8h–DFh (Klingel der K234/K238) werden nie lokal abgefangen. Der PC-CMOS-Port 70h/71h wird ausdrücklich nicht belegt (IFSEL1 der DMV).

### Bus- und Prozessorsteuerung

- Das Bus-CPLD bildet die 8088/8288-Zyklen der K235 mit ihrem Timing nach (eigener 15-MHz-Takt für die Busdomäne). 16-Bit-Zugriffe werden in Bytezyklen zerlegt.
- RUN = 0 (Reset): Der 386 steht bei HOLD (DMA) oder inaktivem SWITCH16 vollständig, wie die K235.
- RUN = 1: HOLD, SWITCH16 und THOLD blockieren nur Buszyklen; der 386 rechnet aus dem SRAM weiter. Z80, K234 und K238 laufen echt parallel und teilen sich den Speicher.
- SWITCH16 wird wie bei der K235 nur auf D0h–D7h dekodiert (Voraussetzung der K238).
- Die K386 gibt HLDA16 auf P107-b13 aus wie die K235+.

Benutzte P107-Signale (laut K235+-Schaltplan): A03 RESET, A14 THOLD, C14 HOLDA, B10 READYP, B11 HOLD, B12 SWITCH16, B13 HOLDA16, B15 STDMARQ, B17 16BITSET, B20 MEMRQ, C31 INT, B2–B9/B31 Interrupts; zusätzlich BA0–BA19, BD0–BD7, MEMR/, MEMW/, IOR/, IOW/, HLDA, TRAMD/ (c16) und für die Uhr IFSEL0–4 und BA3.

### Konfigurationsspeicher (FRAM, 32 KB)

| Bereich | Inhalt |
|---|---|
| 0000–00FF | Kopf: Kennung „K386", Formatversion, Platinenrevision (einmal geschrieben) |
| 0100–01FF | Konfiguration, Kopie A |
| 0200–02FF | Konfiguration, Kopie B |
| 0300–0FFF | Erweiterungen als Einträge (Typ, Länge, Daten); unbekannte Typen werden übersprungen |
| 1000–7FFF | frei (Boot-Menü, Laufwerkstabellen, Tastaturbelegungen, Fehlerprotokoll …) |

Jede Kopie trägt Folgenummer, Länge und CRC16; gelesen wird die neuere gültige, geschrieben immer die andere.

Feste Felder der Formatversion 1: RUN nach Reset, A20-Vorgabe, Speichergrenze 512 KB (für MS-DOS 2.11 und CP/M-86), Größe einer RAM-Disk über 1 MB, Speichertest kurz/voll, Monitor beim Start, serielle Konsole, 387 automatisch/fest, Wartezustände.

### Hardware

### Maße und Einbau

- Platine etwa 180 × 110 mm (aus dem K235+-Layout über das Stiftraster von P107 vermessen)
- P107 liegt außermittig: etwa 70 mm zur schmalen, 110 mm zur breiten Kante (Mitte der Leiste). Reihe a zeigt zur schmalen, Reihe c zur breiten Seite.
- Die Bestückungsseite zeigt zur Lötseite der Hauptplatine, die Lötseite zum RFI-Käfig (ohne Isolierfolie, kein Platz für Bauteile).
- Folgen: einseitige Bestückung, nur SMD außer P107, Vias abgedeckt, keine offenen Kupferflächen auf der Lötseite, Sperrflächen unter den Lötstiften der Hauptplatine.

### Platzierung

- **Breite Seite:** 386SX, 387SX-Sockel, beide CPLDs, SRAM, Flash, 2× 74LVC16245, 82C59A (PLCC-28), S1/S2
- **Schmale Seite:** LDO 3,3 V, Oszillatoren (50 und 15 MHz), JTAG-Stecker, FRAM, Uhrenblock (MM58167, GAL 22V10, Quarz, CR2032-Halter, Spannungswächter, IFSEL-DIP-Schalter)
- Durch P107 laufen etwa 40 Netze (Reihe a und b) – Standardregeln reichen.

### Logik

- **Lokales CPLD:** 3,3 V mit 5-V-toleranten Eingängen (z. B. XC95144XL, TQFP-144; Verfügbarkeit prüfen). Dekodierung, SRAM-Steuerung, Adressumschaltung zwischen 386 und BA1–BA19, Register, A20, I²C.
- **Bus-CPLD:** ATF1508AS(L) in 5 V, TQFP-100. Buszyklen, Byte-Zerlegung, RAMDIS, TRAMD/, HOLD/SWITCH16/THOLD.
- **Uhr:** GAL 22V10 für IFSEL-Dekodierung, Latch und INT (das Bus-CPLD ist voll).

### Leiterplatte

- **Vier Lagen:** Signal / GND / Versorgung (5 V mit 3,3-V-Insel) / Signal. Die untere Lage ist reine Verdrahtungslage.
- Abschätzung: Bedarf etwa 9 m Leiterbahn, Kapazität gut 20 m.
- Zweilagig nicht empfohlen (CLK2 50 MHz, zwei Versorgungen, keine Massefläche).

### Leistung

Etwa 4–5 W ohne Luftstrom im Käfig. Deshalb 25 MHz ohne Kühlkörper und stromsparende CPLDs.

### Stückliste (Hauptteile)

| Teil | Bauform | Anmerkung |
|---|---|---|
| Am386SX-25 / Intel 386SX-25 | PQFP-100 | Restbestand/gebraucht |
| 387SX / IIT 3C87SX / Cyrix 83S87 | PLCC-68 im Sockel | optional |
| IS61WV204816BLL-10 ×4 | TSOP-48 | |
| SST39VF401C | TSOP-48 | Firmware |
| XC95144XL | TQFP-144 | lokales CPLD |
| ATF1508AS(L) | TQFP-100 | Bus-CPLD |
| 74LVC16245 ×2 | TSSOP-48 | Daten 386 ↔ SRAM, BD ↔ SRAM |
| 82C59A | PLCC-28 | |
| MM58167 | DIP-24 | Restbestand |
| ATF22V10C | SOIC-24 | Uhren-Dekodierung |
| MB85RC256V | SOIC-8 | Konfiguration |
| Oszillatoren 50 MHz, 15 MHz; Quarz 32,768 kHz | | |
| LDO 3,3 V, Spannungswächter, CR2032-Halter | | |
| DIN 41612, 96-polig, Buchse | | Position wie K235 |

### Software

- DOS (Real Mode) sieht das erste MB; ohne Bildspeicherloch sind bis zum Firmwarefenster 960 KB konventioneller Speicher nutzbar. MS-DOS 2.11 und CP/M-86 mit GSX brauchen die 512-KB-Grenze.
- Über 1 MB: RAM-Disk über INT 15h AH=87h, XMS (HIMEM.SYS mit /machine:PS2 dank Port 92h), DOS-Extender. EMS nur mit eigenem 386-Speichermanager.
- Windows nur mit einem vollständigen OEM-Port (Treiber für 8253, 8741-Tastatur, K806, 7220; im Enhanced Mode zusätzlich VxDs). Nicht vorgesehen.

### Offene Punkte

- Abstände messen: Bestückungsseite zur Lötseite der Hauptplatine; Lötseite zum Käfigdeckel
- IFSEL0–4 an J7A wirklich verdrahtet? (am Mainboard nachmessen)
- Ports 94h–9Fh gegen weitere Karten prüfen
- Mailbox Z80 ↔ 386 (Port, Interrupt) noch nicht festgelegt
- Firmware: siehe Abschnitt „Firmware"

### Firmware

Die Firmware liegt in [`K386FW/`](K386FW/) (Stand 0.2: Stufe 1 ohne Setup-Befehl, mit Speichertest bis 16 MB).

### Stufe 0: Inbetriebnahme mit der K235+-Firmware

Die Firmware 2.5/1M (oder 33473f) kommt unverändert in die obersten 4 KB der Flash. Der Reset-Vektor FFFFF0 und FF000–FFFFF im Real-Mode-Fenster treffen beide dieses Abbild. Damit bootet die DMV wie mit K235+ und K0815, der 386 im Real Mode als schneller 8088. Der Speichertest hört am Fenster auf und meldet 960 KB.

Risiken, auf die beim ersten Test zu achten ist (Unterschiede 8088 → 386 im Real Mode):

- Warteschleifen laufen etwa 20- bis 30-mal schneller (die 10-s-Wartezeit nach Fehlern)
- Ein Wortzugriff über Offset FFFFh löst auf dem 386 eine Ausnahme (INT 0Dh) aus statt umzubrechen
- Schiebezähler werden auf 5 Bit maskiert, PUSH SP legt den alten Wert ab
- Code, der den Prefetch-Queue des 8088 ausnutzt (selbstmodifizierender Code)
- **A20:** Nach dem Reset ist A20 frei (sonst würde der Reset-Vektor nicht getroffen). Die Firmware 2.5 kennt Port 92h nicht, A20 bleibt also frei. Programme, die den CP/M-artigen Einsprung CALL 5 nutzen oder auf den Umbruch bei 1 MB bauen, laufen dann ins Leere. Für den Test unerheblich, für den Alltag ein Grund für Stufe 1.

### Stufe 1: eigene K386-Firmware

Aufbau: Der 4-KB-Kern bei FF000 bleibt K235-kompatibel. Er enthält die Einsprünge FF00:0000 (Anzeige), FF00:0003, die Befehlstabelle bei 0010h, die Rückkehr zur Z80 bei 0018h und den Monitor bei FF00:0632; geändert ist nur der Reset-Vektor, der zuerst in die Erweiterung springt. Die Erweiterung liegt bei F000:0000–EFFF (60 KB) und ist auch aus dem Real Mode per Far-Call erreichbar, also auch für Dienste wie INT 15h. FE0000–FEFFFF (64 KB) bleibt als Reserve, nur im Protected Mode erreichbar.

Was hinzukommt:

| Teil | Inhalt |
|---|---|
| Reset | 386 erkennen, 387 erkennen (FNINIT/FNSTSW), CR0 passend setzen; A20 laut Konfiguration, für DOS standardmäßig gesperrt |
| Speichertest | erstes MB wie bisher; Extended Memory 100000–FDFFFF im Protected Mode oder Big Real Mode; Größe für INT 15h merken |
| Konfiguration | I²C-Routinen für Port 9Ah, Laden mit CRC und zwei Kopien, Vorgaben bei leerem FRAM, Setup als neuer Monitorbefehl |
| INT 15h | AH=87h Blockverschiebung über 1 MB (Protected Mode hin und zurück per CR0), AH=88h Größe des Extended Memory (fest 15232 KB abzüglich einer Reserve aus der Konfiguration); später eventuell AX=2400h–2402h (A20). Den Vektor setzt das Betriebssystem: IO.SYS und DRBIOS füllen die Vektortabelle beim Start neu. |
| Speichergrenze | 0:FE06 (Bankzahl) wie fw25; Grenze 512 KB aus der Konfiguration statt per Taste „L" |
| Übergabe | Rückkehr zur Z80 und SWITCH16-Ablauf unverändert |

Die Uhr braucht keine Firmware: Die vorhandenen K803-Treiber der Betriebssysteme greifen direkt auf die Ports zu.

Offene Fragen zur Firmware:

- Quelle und Werkzeuge: `dmv_hardware/K235FW` (NASM, MKROM.PY mit dem Original-ROM 33473). Die K386-Firmware liegt daneben in `dmv_hardware/K386`.
- Das Betriebssystem erkennt die K386 an einer Kennung am Anfang der Erweiterung (F000:0000) und setzt INT 15h auf den dort genannten Einsprung.

### Stufe 2: Software für DOS

- RAM-Disk über INT 15h AH=87h (Treiber in der Art von VDISK)
- XMS: HIMEM.SYS mit /machine:PS2, falls INT 15h AH=88h und Port 92h genügen; sonst ein kleiner eigener XMS-Treiber
  - Stand 9.12.2026: beides geht. HIMEM 3.07 `/M:PS2` läuft (A20 über 92h, Größe über INT 15h AH=88h aus der Firmware). Ohne PC-Konventionen gibt es `DMVXMS.SYS` in `dmv_os/tools/dmvxms/`: A20 über 94h, Größe aus dem Firmwaredienst bei F000:0008, Kopieren im eigenen Protected-Mode-Code. Wichtig für jeden XMS-Treiber: alle Register außer den Rückgabewerten erhalten, sonst baut der Lader von WIN386 seine Seitentabelle falsch.
- Flash-Programm zum Aktualisieren der Firmware. Dafür braucht es Schreibzugriff auf die Flash in Hardware und MAME (MAME kennt den SST_39VF400A, der zum 39VF401C passt).

### MAME

Gerät `dmv_k386` in `src/devices/bus/dmv/k386.cpp/.h`, Option `k386` in Slot 7A (`-slot7a k386`). Systemvoraussetzung in MAME: CONFIG „DRAM controller 8203" auf „Removed", Slot 1 leer, keine K0815 und keine K803.

| Teil | Umsetzung |
|---|---|
| CPU | I386SX mit 25 MHz; 387SX über `I387SX_SLOT` (Option `fpu`, standardmäßig leer) |
| Speicher | 16 MB; unteres MB als `memory_view`: ohne RAMDIS direkter RAM-Zugriff plus Firmwarefenster, mit RAMDIS Handler mit Boot-ROM-Bereich über den Bus |
| Bus | `mem_read`/`mem_write` beantworten BA0–BA19 immer (TRAMD/), RAMDIS-Tap auf 10h/11h wie K0815 |
| I/O | lokale Ports 90h–9Fh, Rest über `iospace()` auf den DMV-Bus |
| Uhr | `MM58167` mit Latch und IFSEL-Dekodierung aus der K803, Interrupt über `out_int()` |
| FRAM | `I2C_24C256`, Inhalt als NVRAM-Datei |
| Firmware | BIOS-Auswahl `fw25_1m` (Vorgabe) und `33473f`, jeweils in den obersten 4 KB der Flash; Fenster F0000–FFFFF auf die obersten 64 KB |

Nicht nachgebildet: Buszeiten und Wartezustände, Zurückhalten der Buszyklen bei RUN = 1, Flash-Programmierung, HLDA16, Mailbox.

## English

**K386** is a fictional 386 processor card for the NCR Decision Mate V: what NCR might have built instead of dropping the DMV for IBM compatibility, an Intel Inboard 386 counterpart on the footprint of the K235 (slot J7A, connector P107). It is laid out so that it could actually be made today. **Status: design only, available as a device in MAME (rfka01/mame, `src/devices/bus/dmv/k386.cpp`). Nothing has been built.**

- 386SX at 25 MHz, optional 387SX, 82C59A at 90h/91h with the K235 interrupt routing
- 16 MB SRAM on the card. With the 8203 removed (XACK/ bridged) and no memory card, no K0815 and no K803, the K386 is the memory of the whole machine: like the K0815 it holds TRAMD/ low and answers BA0–BA19 for every bus master (Z80, DMA, K234, K238).
- 386 view: 000000–0FFFFF machine memory, F0000–FFFFF a 64 KB firmware window for the 386 only (K235 core at FF00:0000, K386 extension at F000:0000), 100000–FDFFFF extended memory, flash at FE0000–FFFFFF. DOS gets 960 KB conventional memory.
- Local ports 92h (A20, reset), 94h CTRL (RUN, A20), 97h STATUS, 9Ah I²C, 9Eh/9Fh revision/ID; all other I/O goes to the DMV bus.
- MM58167 clock at the ports of the K803, 32 KB I²C FRAM for the configuration (no battery).
- Board about 180 × 110 mm, single-sided SMD (the component side faces the mainboard, the solder side the RFI cage), four layers.
- Firmware in [`K386FW/`](K386FW/): the K386 firmware keeps the K235 core and adds 386/387 setup, configuration in the FRAM and INT 15h (AH=87h/88h). The operating system installs INT 15h itself, as IO.SYS and DRBIOS rebuild the vector table.
