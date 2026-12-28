# Berzerk for SpecNext

A Berzerk arcade core for the ZX Spectrum Next. One source tree builds it for all three boards.

| Board | FPGA | Toolchain | Bitstream |
|---|---|---|---|
| KS1 (Issue 2) | `xc6slx16` | Xilinx ISE 14.7 | `core.bit` |
| KS2 (Issue 4) | `xc7a15tcsg324-1` | Vivado 2022.2 | `core2.bit` |
| KS3 (Issue 5) | `xc7a35tcsg324-2` | Vivado 2022.2 | `core3.bit` |

The core is the Berzerk board: a Z80 at 2.5 MHz, a bitmap picture with a colour RAM, the "magic RAM" that shifts and combines what the program draws and detects the hits, the 6840 timer with its noise generator for the effects, and the S14001A speech chip. It runs at the game's own 59.6 Hz.

**[The core's page](https://www.stalepixels.com/fpga/berzerk/)** has the controls and how to set it up. On a Next with [SPUN](https://spun.nextbestnetwork.com/catalogue/h1lyhn):

```
.spun get h1lyhn
```

There is no game in the core. You make a game file from your own ROMs, with the [NCR Maker](https://www.stalepixels.com/fpga/ncrmaker/) in your browser, and the core loads it when it starts. The template is for revision RC31, which is MAME's `berzerka` set.

The core runs on the shell of the StalePixels FPGA Framework, which gives it VGA, HDMI with sound, the pads, the keyboards and the menu.

## Picture

The game's picture is 256 x 224 pixels and landscape, as in the cabinet.

On HDMI it is in a 720 x 480 picture at 59.6 Hz. It fills the width, and each line shows twice, with a narrow black border above and below. 256 pixels do not go evenly into 720, so some pixels are three wide and the others two.

On VGA the Next's `scandoubler` setting picks the line rate:

| `scandoubler` | Line rate | For |
|---|---|---|
| on | 31.25 kHz | any VGA monitor |
| off | 15.625 kHz | a 15 kHz arcade monitor or television |

## Install

1. Make the folder `/machines/berzerk/` on the Next's SD card.
2. Copy the contents of `core/build/out/` into it: `core.bit`, `core2.bit` and `core3.bit`, `core.cfg`, `shell.cfg` and `NOTICES.TXT`.
3. Make the game file and copy it into the same folder.
4. Start the core from the Next's core menu. It loads `BERZERK.NCR`, which the line `game=` in `core.cfg` names. Edit that line to start with another file.
5. To load a game file by hand, press DRIVE for the menu, and choose Games.

The board tests itself each time it starts. That takes about 13 seconds, with a black screen and some beeps, and then the high score table shows.

If the menu shows `CRC error` for the game file, run `.defrag` on that file.

## Make the game file

Use the [NCR Maker](https://www.stalepixels.com/fpga/ncrmaker/): choose Berzerk, open your ROM files or a zip of them, and save `BERZERK.NCR`. It runs in your browser, uploads nothing, and checks each ROM. The [file format](https://www.stalepixels.com/fpga/ncr/) is documented too.

The framework's own tool makes the same file. `games/berzerk.ini` is the template. It lists the ROM files with their sizes and CRC-32s.

1. Copy the template into a folder with your ROM files.
2. From the top of the repository, run the framework's tool on it:

```
python3 framework/tools/shelltool.py ncr <folder>/berzerk.ini BERZERK.NCR
```

The tool does not check the CRC-32s.

`berzerk_r_vo_1c.1c` and `berzerk_r_vo_2c.2c` are the speech ROMs. MAME keeps them in the parent set, `berzerk`.

## Controls

| | Left pad | Keyboard |
|---|---|---|
| Move | directions | arrow keys |
| Fire | B or C | Space |
| Insert a coin | A on either pad | `5` |
| 1 player start | Start | `1` |
| 2 players start | Start on the right pad | `2` |
| Free game, while the high scores show | | `9` |
| Bookkeeping | | `F1`, which is NMI with `1` on the Next's keyboard |

Hold fire and push a direction to shoot that way. You stand still while you hold it.

A joystick with one button moves and fires. Use the keyboard for coins and start.

Both keyboards work, the Next's own and PS/2. In a two-player game the players take turns with the left pad or the arrow keys, as on an upright cabinet.

Free game is the small button on the board itself. Bookkeeping goes through the operator's counts, one at each press, and fire clears the one that shows.

- DRIVE opens and closes the menu, with Games, DIP switches, Reset core and Exit to Next.
- A short press of RESET restarts the game. Hold RESET for a second and release it to go back to the Next.

## High scores

The board keeps its high scores, credits and bookkeeping in a RAM with a battery. The core has the RAM but does not save it to the SD card.

- They stay when you press RESET.
- They go when you load the game again, start another core or turn the Next off. The game then starts with an empty high score table.

If the game ever starts with nonsense in the table, load the game file again: that clears the RAM.

## DIP switches

These are in the menu.

| Switch | Choices |
|---|---|
| Bonus life | None, 5000 points, 10000 points, or both |
| Coins/games | Coins, then the games they buy: `2/3` is three games for two coins |
| Language | English, German, French, Spanish |
| Input test | The board's test of the controls |
| Crosshair | The board's test picture for the monitor |
| Colour test | The board's test of the colours |

The three tests restart the board when they change, because the program reads their switches only when it starts. The others work at once.

Turn the input test and the colour test on while the high scores or a game show. They use the colours that are on the screen, and just after a load there are none, so the test is black. The crosshair comes after the board's self-test.

Language changes the text on the screen. The voice speaks the language of the speech ROMs, which is English with the ones in the template.

### Switches that are not in the menu

| Switch | Why |
|---|---|
| Cabinet, upright or cocktail table | The core is always an upright cabinet. A cocktail table turns the picture for player 2, who sits on the other side. |
| Coin slots 2 and 3 | There is one coin button, for the first slot. |

## Sound

`berzerk_speech.vhd` is the S14001A, down to each step of its state machine: it reads the words, the syllables and the two-bit delta values from the speech ROMs, and puts out 4-bit samples. The program sets the volume and the clock of the chip, from 19.5 to 34.7 kHz, and so the pitch of the voice.

`berzerk_effects.vhd` has the 6840's three timers in the two modes that the board uses, the 128-bit noise generator, and the volume of each timer.

All of that is digital on the board too. The amplifier and its filters are not in the core. `berzerk_mixer.vhd` adds the speech and the effects in the proportion that MAME uses, and averages them over each 50 kHz sample, so that the noise and the high tones do not turn into other tones.

## Build

Get the source with its submodules:

```
git clone --recurse-submodules https://github.com/StalePixels/Berzerk-for-SpecNext.git
```

Run these from the top of the repository, the ones for a board with its vendor tool's environment loaded:

```
python3 framework/tools/shelltool.py prepare core
python3 tools/notices.py
xtclsh framework/shell/boards/issue2/build.tcl core
vivado -mode batch -source framework/shell/boards/issue4/build.tcl -tclargs core
vivado -mode batch -source framework/shell/boards/issue5/build.tcl -tclargs core
```

`core/build/out/` then has everything for the SD card but the game file. A build that misses timing ends with an error.

The tools give warnings for these and they stay:

- inputs of `core_top` that the shell gives every core and this one does not read: `keyb_col`, `nmi_press`, `settings` and the upper joystick bits
- in the T80: the flag inputs of `T80_MCode` that it does not read, the bus signals that this core does not use, and the second output of the register RAM in ISE
- in the shell's HDMI line buffer: the counters for a picture that it repeats or stretches

The framework's README has the shell's own.

### Simulation

`sim/run.py` runs `core_top` with a game file and writes frames as PNG and the sound as WAV. It needs GHDL and Verilator. The OSS CAD Suite has both.

```
sim/run.py BERZERK.NCR out 1500 900:key2e=1 906:key2e=0 960:key16=1 966:key16=0 shot:800 shot:1300
```

That puts in a coin at frame 900, starts a game at frame 960 and writes two frames. `sim/tb.cpp` lists the options. `save:` and `restore:` keep the state after the self-test, for runs that start there.

## Source

| Folder | Contents |
|---|---|
| `core/` | `core.ini`, the build description with the video timing and the source list |
| `rtl/` | The core. `core_top.vhd` is its top, and `berzerk_board.vhd` the arcade board with its memory map, interrupts and magic RAM |
| `games/` | The template for the game file |
| `sim/` | The simulation |
| `third_party/Arcade-Pacman_MiSTer/` | Submodule with the T80, the Z80, never edited here |
| `art/` | The core's picture in the Next's core menu, and the script that draws it (it needs Pillow) |
| `spun/` | The script that makes the package for SPUN, the Next's package manager, and its README |
| `tools/` | The script that adds the Z80's notice to `NOTICES.TXT` |
| `framework/` | Submodule with the shell, never edited here |

Everything is in block RAM. The core uses no SRAM.

`berzerk_loader.vhd` says how a game file is laid out. It starts a game only when the whole file came in order, so the core stays black and silent after a file that is broken or for another core.

## Licence

MPL-2.0, as the shell. See `LICENSE`.

The T80, the Z80 of this core, is by Daniel Wallner, with fixes by MikeJ. It comes from `rtl/cpu/` of [Arcade-Pacman_MiSTer](https://github.com/MiSTer-devel/Arcade-Pacman_MiSTer), a submodule in `third_party/Arcade-Pacman_MiSTer/`. The core compiles no other file of that repository. Each T80 file has the licence at its top: BSD 3-clause, in the wording of the OpenCores T80 project. A release of a bitstream carries the notice too, and `tools/notices.py` adds it to `NOTICES.TXT`.

The hardware facts come from MAME: the `berzerk` driver by Zsolt Vasvari and others, the Exidy sound board by Aaron Giles, and the S14001A by Ed Bernard, Jonathan Gevaryahu and hap. No code from it is here.
