# Life 13: An Attempt

This is attempt to write a faster hires life for the Apple ][
than my life 12 version. I'm using a bigger lookup table to
calculate the state of 3 cells based on the surrounding 5x3
cells.

We should be able to do this twice per byte, then do the
remaining cell in the byte.

My rough guess is this would take about 0.8s/screen with no
other optimisations. Possibly with empty byte/row/3-row
optimisations it could be as good as 2 frames/sec.

## Mon Dec 28 10:53:19 AEST 2026

Pixels are stored reversed and not using the top bit in each byte. So:

```
   L        M        R           L       M       R
76543210 76543210 76543210    0123456 0123456 0123456
76543210 76543210 76543210 -> 0123456 0123456 0123456
76543210 76543210 76543210    0123456 0123456 0123456
```

I'm thinking of taking five bits from three three
middle bytes to get the middle three cells:

```
43210
4XXX0
43210
```

We need 32K for a lookup table. We have HGR to DOS:
$4000 to $8FFF, and the language card: $D000
to $FFFF. That adds up to 32K.

Assume that we have TOP, MID and BOT bytes at fixed
locations (e.g. ZPG) and a 2-byte address somewhere else.

```
  lda TOP       ; Get the top byte
  and #$1F      ; Lose the top 3 bits
  ldy BOT       ; Get the bottom byte
  ora LUT1,Y    ; Add in 3 bits
  sta ADDR      ; Store 8 bits of look up address
  lda LUT2,Y    ; Get the top bits of the look up address
  sta ADDR+1
```

Now we need to get the low five bits from MID into Y. I could do:

```
  lda MID
  and #$1F
  tay
```

but would it be faster to look this up:

```
  ldx MOD
  ldy LUT3,X    ; Waste 256 bytes
```

Once we have the low five bits of MID in Y, we can do:

```
  lda (ADDR),Y
```

to get the middle three cell values. Or we could change this
to `lda ADDR,Y` and do some self-modifying code.

That retrieves a byte, so I could even store this in the byte:

```
  0YYY XXX0`
```

where YYY is the same as XXX. That way, we could apply
the same sort of code to look up the three cells
higher up.

That would leave just one cell to do in each screen byte.

Question: can we do anything with the remaining 2 bits
that we look up? Or will it be easier to have other
lookup tables?

## Mon Dec 28 14:24:22 AEST 2026

Going back to the byte/pixel layout, we only need the
current top/mid/bot and the next top/mid/bot:

```
    M        R           M       R
 76543210 76543210    0123456 0123456
 76543210 76543210 -> 0123456 0123456
 76543210 76543210    0123456 0123456
```

For the first byte on each row, we know the previous byte is empty,
so the 0 cell is simple to do. Then we do `123` with the above
lookup, then do `456` with some shuffling and the same lookup.
Then we a) cache the three '6' bits, move the three R bytes down to M,
get the three new R bytes and start again. 

## Tue Dec 29 10:30:19 AEST 2026

I got the original logic wrong. I'm going with this now:


```
  T4 T3 T2 T1 T0
  M4 M3 M2 M1 M0
  B4 B3 B2 B1 B0
```

We want to generate a 16-bit address such that
the low 5 bits are zero and will be filled in
by M4 .. M0. We want to avoid shifting. We will
need to look up the top byte as we have a
discontiguous big LUT to avoid destroying DOS.

So:

```
 X X X X  Y Y Y Y | Z Z Z M4  M3 M2 M1 M0
```

The five bits of TOP have to get split
across the two address bytes.

We can use a LUT1 on TOP to generate `Z Z Z`,
i.e. shift `T2 T1 T0`

```
        ldy TOP         ; Use low 3 bits of TOP
        lda LUT1,y      ; to get the top 3 bits
        sta ADDR        ; of the BLUT address

        lda LUT2,y      ; Use the top 2 TOP bits to
        ldx BOT         ; get the low 2 bits, then OR
        ora LUT3,x      ; in the BOT bits to get the
        sta ADDR+1      ; high BLUT address byte
```

## Tue Dec 29 10:52:30 AEST 2026

I've got a Perl script to build the LUT123 tables
and the big LUT. I've got the above code in an asm
file which damn can assemble, along with the LUT tables.

I just noticed I'd gotten the Life rules wrong:
neighbours does _not_ include the cell itself!

## Tue Dec 29 11:24:57 AEST 2026

Fixed. I've loaded it all into the `py65` emulator
and I can set TOP, MID, BOT to be a blinker in MID
and see that the new MID value is just the central
cell on.

## Tue Dec 29 11:27:26 AEST 2026

Let's do a really rough estimate of the number of
clock cycles to do a whole 280x120 screen.

Our 3-cell algorithm is:

```
        ldy TOP         ; Use low 3 bits of TOP 
        lda LUT1,y      ; to get the top 3 bits
        sta ADDR        ; of the BLUT address

        lda LUT2,y      ; Use the top 2 TOP bits to
        ldx BOT         ; get the low 2 bits, then OR
        ora LUT3,x      ; in the BOT bits to get the
        sta ADDR+1      ; high BLUT address byte

        lda MID         ; Keep the low 5 bits in MID
        and #$1F        ; The use the BLUT to look
        tay             ; up the new cells' state
        lda (ADDR),Y    
        and #$0E        ; Keep only bits 3, 2, 1
```

Let's add up the cycles just for this.

```
        ldy 3
        lda 4
        sta 4

        lda 4
        ldx 3
        ora 4
        sta 4

        lda 3
        and 3
        tay 2
        lda 5
        and 3
        -------
Total:     42
```

So, 42 cycles for 3 cells. We still have to save this
back to the hires screen, but we need to get the other
3 cells and calculate the remaining 1 cell. I'm going
to say 150 cycles for all of this, including incrementing
and moving rows etc. Could be even worse.

We have 192 rows of 40 bytes each, so that is
150 cycles * 192 rows * 40 bytes => 1,152,000 cycles.
That's roughly 1.15 seconds a screen if we calculate
every new cell value!

I'd love to know what the life12 value would be if
we stripped out the empty row/cell optimisation.

## Tue Dec 29 12:19:25 AEST 2026

Argh. if we could get away with only two LUTs it would
be faster. However, my idea below requires the discontiguous
BLUT to be broken into multiples of 8K, not 4K.

```
        ldy TOP         ; Put top 3 bits into ADDR
        lda LUT1,y      ; Y is still TOP
        sta ADDR

        lda BOT         ; Put five bits into ADDR+1
        and #$1f
        ora LUT2,y      ; Get another 2 bits from TOP
        sta ADDR+1

        lda MID         ; Get last 5 bits from MID
        and #$1f        
        tay
        lda (ADDR), y
        and #$e
```

I think the above is 39 cycles. We could self-modify
ADDR and save one cycle.

That's still not a great saving. What about this?

```
        lda MID         ; Combine 5 MID and     | 3
        and #$1f        ; 3 TOP into ADDR+1     | 3
        ldy TOP                                 | 3
        ora LUT1,y                              | 4
        sta ADDR+1                              | 3
                                                |
        lda BOT         ; Combine 5 BOT and     | 3
        and #$1f        ; 2 TOP into ADDR+2     | 3
        ora LUT2,y                              | 4
        sta ADDR+2                              | 3
                                                |
ADDR    lda $0000       ; Self modifying code   | 3
        and #$e                                 | 3
                                             ------
                                                 35
```

That's 35 cycles. 35 * 3 * 40 * 192 is about 0.8s/screen.
That's a 40% improvement over the 50 cycle version.

How much time and effort is all this?

Even with blank row optimisations, I can't see us hitting
more than 2 frames/second.

Why 8K not 4K for the discontiguous BLUT? It's because we LDA
five BOT bits into the top address byte, so we can't remap these
bits. We can remap the two TOP bits we get from the `ora LUT2,y`
instruction. This gives us:

```
       31
       2684 21
       7310 0052 1
       6899 4215 2631
       8426 8426 8426 8421
       -------------------
        TTB BBBB TTTM MMMM
```

so the lowest TOP bit in the high address byte is
at the 8K boundary. The problem is that we are
loading five BOT bits into A with no shifting,
for speed reasons, so we can't remap them.

If there was a way to get away with two LUTs and
be able to map more than two upper address bits
with a small LUT, that would be excellent!

## Tue Dec 29 16:14:54 AEST 2026

OK, what about this:

```
        ldx MID         ; Combine 5 MID and     | 3
        lda LUT1,x      ; 3 TOP into ADDR+1     | 4
        ldy TOP                                 | 3
        ora LUT2,y                              | 4
        sta ADDR+1                              | 3
                                                |
        ldx BOT         ; Combine 5 BOT and     | 3
        lda LUT3,x      ; 2 TOP into ADDR+2     | 4
        ora LUT4,y                              | 4
        sta ADDR+2                              | 3
                                                |
ADDR    lda $0000       ; Self modifying code   | 3
        and #$e                                 | 3
        sta VAL         ; Save the result       | 3
                                             ------
                                                 40
```

That's 40 cycles. We can use a separate set of four
LUTs for the three cells up above the ones we are doing
here, so it's more generic. 

But does it solve the 8K mapping problem? I think so.
The LUT4 could put the remaining two TOP bits as the
lowest bits, so then we get:

```
       31
       2684 21
       7310 0052 1
       6899 4215 2631
       8426 8426 8426 8421
       -------------------
        BBB BBTT TTTM MMMM
```

and so the LUT3 can remap the five BOT bits at a 1K
boundary.

So now we need eight 256-byte LUTs, that's 2K of
small LUTs. And we'll need a few more small LUTs
to do the remaining cell in the byte.

Now we add the code for the next three bits:

```
                        ; X still holds BOT
                        ; Y still holds TOP
                        ; Combine 5 BOT and
        lda LUT5,x      ; 2 TOP into ADDR2+2    | 4
        ora LUT6,y                              | 4
        sta ADDR2+2                             | 3

        ldx MID         ; Combine 5 MID and     | 3
        lda LUT7,x      ; 3 TOP into ADDR2+1    | 4
        ora LUT8,y                              | 4
        sta ADDR2+1                             | 3
                                                |
                                                |
ADDR2   lda $0000       ; Self modifying code   | 3
        and #$38                                | 3
        ora VAL                                 | 3
        sta VAL         ; Save the result       | 3
                                             ------
                                                 33 
```

That's 73 cycles for six cells.

## Tue Dec 29 17:33:34 AEST 2026

We have calculated the X bits in the following:

```
    M        R           M       R
 76543210 76543210    0123456 0123456
 7XXXXXX0 76543210 -> 0XXXXXX 0123456
 76543210 76543210    0123456 0123456
```

What we now need to do is calculate the NEXTMID 0 bit. This requires

```
   6 01
   6 01
   6 01
```

i.e. three bits from the TOP, MID, BOT plus bits from the next TOP, MID, BOT
bytes. This isn't going to as pleasant as the above code.
We do have MID and TOP in X and Y if that is of any help.

Even worse is that we have nine bits, so it won't fit into a byte.

## Tue Dec 29 17:49:53 AEST 2026

We are going to have to fetch all the bytes from video memory
and save them in TOP, MID, BOT and then shuffle them down to
OLDTOP, OLDMID, OLDBOT.

Well, we sort of don't need OLDTOP, OLDMID, OLDBOT. What we need is
the sum of the three '6' bits.

I haven't thought of a good approach yet.

## Wed Dec 30 06:39:45 AEST 2026

Idea while awake during the night. Assume we have the next-door bit in
bit 7 in TOP, MID and BOT.

For the last cell to do, the order of bits in TOP and BOT are irrelevant
as they are neighbours. So all we need is, essentially, knowledge of how
many cells are on/off for both. For both TOP and BOT, there are 3 cells
so there are 4 state: 0, 1, 2 and 3 cells on. That's 2 bits.

After the above code, we have MID and TOP in X and Y.

So, use a LUT to get 2 bits from TOP into A. Use another LUT to shuffle
the 3 MID bits into A. This is now the low address byte of a 1-page LUT. 
Shuffle the 3 BOT bits into X or Y and use this as an index into the
1-page LUT to get the new cell state.

Here's my idea at present:

```
        lda BOT         ; Get 3 bits
        and #$83        ; from BOT
        ora LUT9, x     ; Get 3 from MID
        ora LUT10, y    ; and 2 bits (count) from TOP
        sta ADDR3+2     ; Save as low address byte
ADDR3   lda $1234       ; Get the new cell value
        sta VAL
```

I think that's 26 cycles. Plus the 73 cycles for the other cells and
we are up to 99 cycles for each byte, not including all the row shuffling
and other data movement.

## Wed Dec 30 08:45:59 AEST 2026

Damn. I think I have a huge flaw in my thinking. Let's go back to the start:

```
   .0123456 .0123456 .0123456
   .0123456 .0123456 .0123456
   .0123456 .0123456 .0123456
```

where '.' is the non-cell bit in each Apple ][ byte. Now consider the
middle byte. For the 0 cell, we need the 6 neighbours from the left bytes.
And for the 6 cell, we need the 0 neighbours from the right bytes.

So we can't do all seven cells in each byte by pre-loading in over the '.'
bit, because we need to pre-load bits from the left and the right. Sigh.
With just the middle bytes as they are above, we can only do the '12345'
bits. And even if we pre-load one side, that would only get us either the
0 or the 6 cell, but not both.

Damn. We have seven cells to get new values for; we need three rows
of nine cells to do this. And nine doesn't fit into one byte.

## Wed Dec 30 08:55:44 AEST 2026

Now I'm trying to think of a way to "pre-mix" things so that we can
avoid doing a cell at each end.

Consider a row of nine cells, top and bottom:

```
    1 2345678 9
    -----------
    T TTTTTTT T  <-
    M MMMMMMM M
    B BBBBBBB B  <-
```

The bit positions are irrelevant, just the count of alive cells.
Each count of 3 adjacent cells can be represented in 2 bits.
We have B1B2B3, B2B3B4, B3B4B5, B4B5B6, B5B6B7, B6B7B8, B7B8B9.
That's seven counts, so we can store them in two bytes. Ditto for the
top counts.

Unfortunately, when we slide over to the next byte, we can't reuse these.
And now my thought process has given up ...

## Thu Dec 31 09:34:19 AEST 2026

I decided to bite the bullet and try Claude Code out, mainly to
solve the last cell problem, and also to add all the row handling.
I now have a program that runs on the Apple ][e!

Claude took the above code that I'd written, so we still have
the 32K BLUT and the eight smaller LUTs.

I'm now going back through the code and adding comments so I
can understand how it works.

Claude says that the current version gives 1.9 seconds per screen.
I'm running it in Linapple and that's about right. So we still
need to add other optimisations to beat my old Life 12.

I've saved this version as Life 13.

## Thu Dec 31 12:07:08 AEST 2026

I offered up my code for Life 12 to Claude, and it incorporated
several of the optimisations from that version into Life 13.
We now have Life 14, which is about as fast as I think it can go.
So, time to stop. It's been fun revisiting the problem and trying
to find a better/faster approach.
