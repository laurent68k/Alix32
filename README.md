# Alix-32

This project is the continuation of RedBoard-1, a 6809-based SBC. The difference between the both projects:

- Using GAL 22V10 instead of TTL circuits for address decoding
- 16 KB ROM vs 8KB to handle CocoBasic Microsoft (Comming from Grant's SBC project), my Monitor or any other.
- Fixed UART 115200 bauds communication via the CPU 7.3728 MHz crystal (removed 4060 frequency divider)
- MAX 232 removed for a modern FTDI232 UART-USB adapter.
- Optional second UART 68B50
- Optional PTM 68B40 
- Optional 74HCT4060 to add /NMI clock interrupt
- DIP Switch to select a divided frequency
- Optional second GAL 16V8 to generate a cartdridge /CSCARD
- 4 expansions slots

# Why this name ?

"Alix-32" is now the name of this project, drawn from the French language for "Appareil Léger d'Informatique eXpérimentale", a nod to the French clone computer of the Tandy Radio Shack MC-1 named "Alice".

See: https://en.wikipedia.org/wiki/Matra_Alice

## Status, Work in progress

- EKEmulator works (updated to the lastest Xcode and macOS)
- i6809asm works (updated to the lastest Xcode and macOS)
- CocoBasic can be assembled correctly. Tested and run on EKEmulator.
- Alix-Mon introduced in accordance to the new memory map. VT-52 Terminal commands in progress.
- Schematics drawed with EasyEDA: https://easyeda.com/
- First PCB produced bu JLCPCB and received on 2026/11/07

## Specification

- 16KB ROM. On the PCB I use a 28C256 and a jumper to have a 2x16KB bank select.
- 32KB RAM
- 68B09P Processor with a 7.3728MHz crystal (1.8432MHz clock inside the CPU)
- 68B50 UART used at 115200 Baud to communicate with a computer through a FTDI232. Fixed by the CPU crystal.
- 68B21 PIA
- 4 free Chip select
- 4 Expansion slots
- Optional second 68B50 UART. In my case, I would like to use it with a Commodore C64 keyboard/Arduino Micro pro.
- Optional 68B40 PTM and HCT4060 to generate a system time counter on /NMI
- Optional second GAL 16V8 to add a cardridge port chip select /CSCARD whithin a space of 4KB


## Memory map

|Addresses    |Size     |Signal    |Description                                               |
|-------------|---------|----------|----------------------------------------------------------|
|\$0000-\$7FFF|32 KB    | /CSRAM   | RAM                                                      |
|\$8000-\$BBFF|15 KB    |          | Not decoded (*)                                          |
|\$BC00-\$BC0F|16 bytes | /CSUSB   | UART-1 USB for Terminal connection                       |
|\$BC10-\$BC1F|16 bytes | /CSC64   | UART-2 Optionnal                                         |
|\$BC20-\$BC2F|16 bytes | /CSPIA   | PIA                                                      |
|\$BC30-\$BC3F|16 bytes | /CSPTM   | PTM Optionnal                                            |
|\$BC40-\$BEFF|704 bytes|          | Not decoded                                              |
|\$BF00-\$BF3F|64 bytes | /CSFREE0 | Not used, Free 0                                         |
|\$BF40-\$BF7F|64 bytes | /CSFREE1 | Not used, Free 1                                         |
|\$BF80-\$BFBF|64 bytes | /CSFREE2 | Not used, Free 2                                         |
|\$BFC0-\$BFFF|64 bytes | /CSFREE3 | Not used, Free 3                                         |
|\$C000-\$FFFF|16 KB    | /CSROM   | ROM                                                      |

(*) Will be partially decoded with a second GAL and a monitor ready to use a part of this space for cardridge.

## Glue logic

- A PLD 22V10 Logic is used to decode the address bus with a range of 12 bits A15...A4 and provide all necessary /CS.
- The second GAL 16V8 can be used to decode the cartdridge space optionnally. I you don't want that, do not install it and ignore in your monitor anything about this space.

## Extended memory map with cardridge

- The second optional GAL/PAL 16V8 allows to drive a new /CS for the cardridge port. In this case, I have chosen to add 4Kb.

|Addresses    |Size     |Signal    |Description                                               |
|-------------|---------|----------|----------------------------------------------------------|
|\$0000-\$7FFF|32 KB    | /CSRAM   | RAM                                                      |
|\$8000-\$8FFF|4 KB     | /CSCARD  | With second GAL 16V8: Cardridge                          |
|\$9000-\$BBFF|11 KB    |          | Not decoded                                              |
|\$BC00-\$BC0F|16 bytes | /CSUSB   | UART-1 USB for Terminal connection                       |
|\$BC10-\$BC1F|16 bytes | /CSC64   | UART-2 Optionnal                                         |
|\$BC20-\$BC2F|16 bytes | /CSPIA   | PIA                                                      |
|\$BC30-\$BC3F|16 bytes | /CSPTM   | PTM Optionnal                                            |
|\$BC40-\$BEFF|704 bytes|          | Not decoded (*)                                          |
|\$BF00-\$BF3F|64 bytes | /CSFREE0 | Not used, Free 0                                         |
|\$BF40-\$BF7F|64 bytes | /CSFREE1 | Not used, Free 1                                         |
|\$BF80-\$BFBF|64 bytes | /CSFREE2 | Not used, Free 2                                         |
|\$BFC0-\$BFFF|64 bytes | /CSFREE3 | Not used, Free 3                                         |
|\$C000-\$FFFF|16 KB    | /CSROM   | ROM                                                      |

## CocoBasic ROM

Make CocoBasic.bin :

- Open a BASH terminal 
- Enter to the folder CocoBasic
- Type: $ ./i6809asm CocoBasic.asm -bin
- This will produce a CocoBasic.bin file

CocoBasic.bin file produced is ready for your EEPROM burner with the correct size of 16384 bytes for a 16kB device.

## Alix32Mon ROM

Alix32Mon is my own monitor in 6809 assembly language. Currently, comming from my first project RedBoard-1.

Make EKMonitor.bin :

- Open a BASH terminal 
- Enter to the folder Alix32Mon
- Type: $ ./i6809asm Alix32Mon.asm -bin
- This will produce a Alix32Mon.bin file

Alix32Mon.bin file produced is ready for your EEPROM burner with the correct size of 16384 bytes for a 16KB chip.

## Schematics ALIX-REV-26-A

First schematic used to make the frist PCB
Errors in this design are:

- The BA/BS LEDs are oriented the wrong way and measure 5 mm.
- Resistors values for BA/BS should be at least 1 or 1.5 KOhms ( Not 470 Ohms) as BA/BS pins can accept 2mA.
- PCB printed Labels BA/BS are inverted due to a bad net naming.
- A naming error in the schematic about the net VCC from the FTDI module creates an permanently unintended link to the J2 connector. Consequently, the main power connector cannot be used unless the affected track is cut to isolate the FTDI’s power supply. Therefore, for the REV-A version, I have permanently isolated the FTDI’s power supply.

## Schematics ALIX-REV-27-B

Same as the previous schematic but with errors fixed

## i6809asm

This program is the 6809 assembler running on macOS used to assemble the source code of CocoBasic and EKMonitor. It is derivated from the AS9 of the Grant's page.

I put a copy of this i6809asm executable in each folder CocoBasic and EKMonitor. The i6809asm assembler source code is available in my Github. Currently it is adapted to Xcode 16.2. It's an enhanced version with new directives as

- SPACETO
- .ifdef, .ifndef, .else, .endif


## EKEmulator: Deprecated

EKEmulator was my own personnal emulator developed in Objective-C.

This emulator has been updated to Xcode 16.2 and macOS Sequoia (15.5).

## New Emulator: Alix32Emulator

Based on 6809 and 6502 C++ Core, using SwiftTerm, it can run my Alix32Mon.

See:

https://github.com/raybellis/usim
https://github.com/migueldeicaza/SwiftTerm


## Terminal with Screen and Putty

### macOS

Open a BASH terminal and type : 

$ screen /dev/my_usb_dev 115200

For example :

screen /dev/tty.PL2203 115200

Prolific adapter/RedBoard-1:    screen /dev/cu.usbserial-1440 9600
FTDI UART-USB:                  screen /dev/cu.usbserial-A5069RR4 115200

### Windows

I currently don't use Windows to communicate.


## Usefull links

Grant's 6-chip 6809 computer: Where I found CocoBasic and AS9. Very good page.
http://searle.x10host.com/6809/Simple6809.html


## Licence

This project is free and can be reused as you want without any restrictions.

2002/2026 FAVARD Laurent 6809 projects.
