# Revisiting Conway's Game of Life on the Apple ][

I was reading
[this discussion](https://retrocomputingforum.com/t/retro-things-we-made-did-fixed-in-2026-unassisted/6847)
on the Retro Computing Forum and saw that Ethan Blanton was working on a
hi-res version of Conway's Game of Life for the Apple ][e.

I had a go at this way back in 1987 with a friend,
Anthony Wesley, and we were able to achieve an average of 0.73s/screen
on this test image, [MOIRE](moire.png):

![Alt text](moire.png) -> ![Alt text](moire.gif)

Our early versions, Life 1 to Life 12 can be found on these disk images:

 + [Assembly source code](https://minnie.tuhs.org/ftp/pub/apple2/wktimages/White/disk_32a.dsk.gz)
 + [Executable versions](https://minnie.tuhs.org/ftp/pub/apple2/wktimages/White/disk_32b.dsk.gz)
 + [Lisa 2.5 assembler disk](https://minnie.tuhs.org/ftp/pub/apple2/wktimages/White/disk_10b.dsk.gz)

I was wondering if I could improve on this, and I started with the idea
of using a 32K lookup table to calculate the next state of three cells
(_mmm_ below) given three bytes holding three rows of eight cells:

```
   TOP: TTTTTTTT
   MID: MMMMmmmM
   BOT: BBBBBBBB
```

The same lookup table, with some different bit shifting, could calculate
the next state of three other cells:

```
   TOP: TTTTTTTT
   MID: MmmmMMMM
   BOT: BBBBBBBB
```

The Apple ][ only uses seven bits per byte to store pixels, so I could
bring in a pixel from an adjacent byte on each row to make eight cells
per row.

With the above done, there is only one more cell per Apple ][ byte to
calculate its next state.

After writing some proof of concept code to count cycles, I realised
that I then had to write all the other code: move along rows, move
down to next rows, load the lanuage card with the lookup tables etc.

I decided it was time to try Claude Code out and, after a couple of
hours of work, we fleshed out the above idea and came up with
[life13.s](life13.s) which had no optimisations apart from the 3-cell
lookup table described above.

Claude ran a timing comparison against my old Life 12 version(s) and
the new version, and gave me this table (seconds/screen):

```
Starting screen                         Life12  Life12.2        Life13
MOIRE                                   not run   0.73          1.90
R-pentomino (100 generations)           0.54      0.37          1.90
15% random soup (10 generations)        1.21      1.14          1.90
50% random soup (10 generations)        1.70      1.62          1.90
```

Now that I could work with Claude, I asked if it could incorporate
some of the optimisations in my old Life12 (actually Life12.2) into
Life13 and create [life14.s](life14.s), which it did.

The new timing table is:

```
Starting screen         Life14  Life12.2
MOIRE                   0.745   0.727
R-pentomino             0.117   0.37
15% random soup         1.17    1.14
50% random soup         1.51    1.62
```

So, after all that, the new version is only slightly faster than the
one that Anthony and I wrote back in the 1980s.

I'd love to see if anybody else can improve upon Life12.2 and Life14.

## Running Life14

Boot the 360K [life14.dsk](life14.dsk) image on your favourite Apple ][
machine or emulator. You should see this disk catalog:

```
  B 050 TABLEHI
  B 082 TABLELO
  B 023 LIFE
  A 003 HELLO
  A 002 RPENT
  B 034 MOIRE
  A 002 SOUP
  T 002 GO
```

You can load your own starting screen to hi-res page one, or you can
`BLOAD MOIRE` to load an example screen, or `RUN RPENT` to put an
r-pentomino on the screen.

To run Life14, do an `EXEC GO`. This loads `TABLEHI`, `TABLELO` and the
`LIFE` binaries into memory, moves `TABLEHI` into the language card
and should start Life14.

If Life14 doesn't start, just `CALL 2048` to start it by hand.

Hit `<space>` on the keyboard to pause the program, or any other key to stop.

## Building Life14

You need the [Dasm assembler](https://dasm-assembler.github.io/) installed
as well as the [Apple Commander](https://applecommander.github.io/)
command-line tool _ac_ installed. Then you can do `make` to build
the Life14 binary, the two lookup table sections, and add them to the
`life14.dsk` disk image.

The source code files are:

 + life12.s: My old 1987 version of Life, Life12
 + life13.s: Life13, the new version without several optimisations
 + life14.s: Life14, the new version with several optimisations
 + life14a.s: Intermediate stages between life13.s and life14.s
 + life14b.s
 + life14c.s
 + life14d.s
 + genluts.c: Programs to create the small and big lookup tables
 + gentables.c
