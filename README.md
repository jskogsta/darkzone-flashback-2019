# DarkZone Flashback 2019

C64 demo/concept submitted by [DarkZone](https://darkzone.no/) to the Flashback retro 8-bit competition in June 2019, Melbourne, Australia.

![Screenshot](screenshot.png)

- **Download PRG:** [`release/Darkzone_V7.prg`](release/Darkzone_V7.prg)

> "This little 'demo' was put together early 2019 as a concept to get back into a bit of 6502 asm,
> but was in the end used for a submission to the Flashback retro 8-bit comp in June 2019.
> It was never finished and is not optimised, so 'approach with caution'." — Agnostic

## About

A rotating DarkZone logo rendered using 6502 assembly — the logo rotates around the X axis using a polar coordinate / vector approach. Implements the Cohen-Sutherland line clipping algorithm for screen boundary clipping.

Line drawing code based on Robert Huehn's "Graphics V1.0" high speed graphic routines
(*Transactor*, Jan 1988 — http://csbruce.com/cbm/transactor/pdfs/trans_v9_i02.pdf, page 18).

Code by Agnostic (TerraCom).

## Repository layout

```
Darkzone_V7.asm         Main source file (monolithic)
math.asm                Fixed-point math / trig tables
macros/macros.asm       KickAssembler macro library
bitmaps/                C64 graphics data (.bin/.raw)
resources/              SID tune (.sid)
build.sh                Build script
```

## Building

Requires [KickAssembler 5.x](https://theweb.dk/KickAssembler/) and Java 8+.

```bash
# With KickAss.jar in the current directory:
./build.sh

# Or point to your local KickAss.jar:
KICKASS=/path/to/KickAss.jar ./build.sh
```

Output: `Darkzone_V7.prg` — load into VICE or any C64 emulator.

## Tools used

- [KickAssembler](https://theweb.dk/KickAssembler/) — 6502 assembler
- [VICE](https://vice-emu.sourceforge.io/) — C64 emulator for testing

## Group

[DarkZone](https://darkzone.no/) is a Norwegian demogroup founded in 1992.
