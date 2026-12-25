BERZERK FOR THE ZX SPECTRUM NEXT

The Berzerk arcade board with its speech, for KS1, KS2 and KS3. There is no game in it. You make a game file from your own ROMs.

1. MAKE THE GAME FILE

On a computer, open www.stalepixels.com/fpga/ncrmaker and choose Berzerk. Open your ROMs, which are MAME's "berzerka" set, and the two speech ROMs of its parent set "berzerk". Save BERZERK.NCR and copy it to /machines/berzerk on the SD card.

2. START THE CORE

SPUN puts the core in /machines/berzerk. Hold C during a hard reset. Choose a free slot, press SPACE, choose Berzerk and press ENTER. Then press ENTER on the slot to start it.

The game loads by itself. The board tests itself first, for about 13 seconds, with a black screen and some beeps.

If the menu shows CRC error, run .defrag on BERZERK.NCR.

3. CONTROLS

Left pad, or the arrow keys: move
B or C, or SPACE: fire. Hold it and push a direction to shoot that way
A on either pad, or 5: coin
Start, or 1: 1 player start
Start on the right pad, or 2: 2 players start

DRIVE opens the menu, and DRIVE again closes it. Games loads a game file. DIP switches has the bonus life, coins and the language of the text.
RESET: a short press restarts the game. Hold it for a second and release it to go back to the Next.

High scores are gone when you leave the core or load the game again.

MORE

www.stalepixels.com/fpga/berzerk

SOURCE AND LICENCES

https://github.com/StalePixels/Berzerk-for-SpecNext

The core is MPL version 2.0. NOTICES.TXT in /machines/berzerk names everyone.
