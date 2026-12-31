	processor 6502		; DASM

; Warren's 13th Game of Life for the Apple ][e.
; Written with help from Claude.
; (c) 2026 GPL3.
;
; Entry points:	 $800 (CALL 2048)  run; press a key to stop
;		 $803 (CALL 2051)  copy 12K at $2000 to $D000-$FFFF, bank 2
;
; Runs on hi-res page 1, with dead edges (not wraparound). Uses one big
; lookup table (32K in size) and several smaller (256 byte) lookup tables
; to quickly determine the state of the innermost six cells in a group of
; three vertically aligned bytes (that hold eight cells).
;
; This is done by taking five bits from the top, middle and bottom byte,
; converting these into a memory address (2^15 is 32K) and looking up
; the state of the innermost three cells, i.e.
;
; ...TTTTT	Calculate mmm from the five T bits,
; ...MmmmM	the five B bits and the five M bits
; ...BBBBB
;
; The procedure is then repeated for the next three middle cells:
;
; TTTTT...
; MmmmM...
; BBBBB...
;
; The bit shifting and the mapping of the upper five bit into the
; 32K lookup table is done by lookup tables LUT1 to LUT8. The 32K
; table is broken into 32 1K "pages" at these locations:
;
;   page[0..31] = $40, $44, ..., $8C, $D0, $D4, ..., $FC
;
; i.e. 20K from $4000 up to just below DOS3.3,
; and 12K in the language card starting at $D000.
;
; LUT1 to LUT4 transform the low five bits in each byte.
; LUT5 to LUT8 transform the high five bits in each byte:
;
;   LUT1[x] = x & $1F		   LUT5[x] = page[x >> 3]
;   LUT2[x] = (x << 5) & $E0	   LUT6[x] = x >> 6
;   LUT3[x] = page[x & $1F]	   LUT7[x] = x >> 3
;   LUT4[x] = (x >> 3) & 3	   LUT8[x] = (x << 2) & $E0
;
; LUT1 transforms the low MID bits.
; LUT2 and LUT4 transforms the low TOP bits.
; LUT3 transforms the low BOT bits.
; LUT5 transforms the high BOT bits.
; LUT6 and LUT8 transforms the high TOP bits.
; LUT7 transforms the high MID bits.
;
; Each byte in the 32K big lookup table has the next Life states
; for three cells, repeated so that we can use the same byte for
; both pairs of inner cell triplets (we AND out the unwanted bits):
;
; 0mmm mmm0
;
;
; Zero Page Locations
; -------------------
;
TOP	equ $06		; Row above: bits 0-6 current, bit 7 = next byte bit 0
MID	equ $07		; Row being updated
BOT	equ $08		; Row below
VAL	equ $09		; The next state of the cells in MID
WTOP	equ $FA		; WTOP, WMID and WBOT hold 3 bits from
WMID	equ $FB		; adjacent bytes, used to calculate
WBOT	equ $FC		; the next state of MID cell 0. See CELLZERO below
			; Bits 0-2 = left byte bit 6, this byte bits 0 and 1
COL	equ $FD		; Holds the current column: 0 to 39
ROW	equ $FE		; Row being updated, 191 down to 0

HGR	equ $2000	; Base address of the HGR1 screen
ROWS	equ 192		; which has 192 rows and
COLS	equ 40		; 40 byte columns (40*7 is 280 pixel columns)

	seg program
	org $800

; Main Program
; ------------

	jmp START	; Entrypoint: start Life running
	jmp COPYLC	; Entrypoint: copy 12K into language card

START	jsr SEED	; Draw an r-pentonimo
	lda $C050	; Turn on graphics
	lda $C052	; Full screen
	lda $C054	; Page 1
	lda $C057	; and Hi-res

MAIN	jsr GENERATE	; Update the screen
	lda $C000	; Has a key been pressed?
	bpl MAIN	; No, loop back
	bit $C010	; Yes, clear the keypress (A is unchanged)
	cmp #$A0	; Was it a space? (keys have bit 7 set)
	bne QUIT	; No, quit
PAUSE	lda $C000	; Yes, wait for another key
	bpl PAUSE
	bit $C010	; Clear that keypress too
	cmp #$A0	; Another space?
	bne QUIT	; No, quit
	jmp MAIN	; Yes, carry on
QUIT	lda $C051	; Back to text mode
	rts

; Move 12K of the big lookup
; table to the language card
; --------------------------
COPYLC	php
	sei
	lda $C083	; twice: read/write RAM, bank 2
	lda $C083
	lda #$20
	sta CPSRC+2
	lda #$D0
	sta CPDST+2
	ldx #0
	ldy #$30	; 48 pages
CPSRC	lda $2000,x
CPDST	sta $D000,x
	inx
	bne CPSRC
	inc CPSRC+2
	inc CPDST+2
	dey
	bne CPSRC
	lda $C082	; ROM back
	plp
	rts

; Draw an r-pentonimo
; -------------------

					; Clear the HGR screen: $2000 to $3FFF
SEED	lda #0				; Get a zero byte
	tax
	ldy #$20			; Start at $2000
SEEDPG	sty SEEDST+2
SEEDST	sta HGR,x			; Clear one byte
	inx				; Move up
	bne SEEDST			; Look if on same page
	iny				; Move to next page
	cpy #$40			; Stop when we hit $4000
	bne SEEDPG

					; Now draw the r-pentonimo
	lda #%00001100			; . . X X on row 95
	sta $2000+$1C00+$180+$28+20
	lda #%00000110			; . X X . on row 96
	sta $2000+$200+$28+20
	lda #%00000100			; . . X . on row 97
	sta $2000+$600+$28+20
	rts

; The LOADROW macro reads one screen byte from the current column and
; prepares it for the Life calculation. On entry, Y is the row table
; index (row + 1, where 0 is the dead row above the screen).
;
; It leaves:
;   TOP	 - the byte's 7 cells in bits 0-6, plus the cell to their right
;	   (bit 0 of the next byte) in bit 7
;   WTOP - bits 0-2 = left byte bit 6, this byte bits 0 and 1
;   BUF	 - this byte's old value, saved for the next column
;
; It uses self-modifying code to set the screen addresses, and changes
; A, X and Y. The argument {1} is a label for the BIT7 lookup, so that
; its table can be switched to zeros at the right edge of the screen.
;
; LOADROW also builds a "window" for cell 0, which needs the column to
; its left. Shifting the old left byte twice puts its bit 6 into carry,
; and ROL then shifts that into bit 0 of the current byte:
;
;   bit:       2       1       0
;	     cur 1   cur 0   left 6
;
; Bit 1 is cell 0's own column. The higher bits are ignored. The left byte
; comes from BUF because the screen already holds its new generation.
;
	mac LOADROW	; Y = table index of the row to load into TOP/WTOP
	lda ROWLO,y
	sta .cur+1
	ora #1		; row addresses are even
	sta .next+1
	lda ROWHI,y
	sta .cur+2
	sta .next+2
	ldx COL
	lda BUF,y	; old byte from the column to the left
	asl
	asl		; carry = its bit 6
.cur	lda HGR,x
	sta BUF,y	; keep the old value for the next column
	sta TOP
	rol		; bits 0-2 = left6, cur0, cur1
	sta WTOP
.next	ldy HGR+1,x	; byte to the right
{1}	lda BIT7,y	; page is patched at the right edge
	ora TOP
	sta TOP
	endm

GENERATE
	php
	sei		; Disable interrupts and
	lda $C080	; enable the language card RAM, bank 2

; Fill the column buffer with zeroes to set up a dead left edge.
;
	lda #0
	ldx #ROWS
CLRBUF	sta BUF,x
	dex
	cpx #$FF
	bne CLRBUF

; Start at column 0 (A is still zero). Point both right-neighbour
; lookups at BIT7, as the last column of the previous generation
; changed them to use DEAD.
;
	sta COL
	lda #>BIT7
	sta NB1+2
	sta NB2+2

; Outer loop: calculate the new cell states for column COL (0 to 39),
; working from the bottom row to the top.
COLUMN	ldy COL
	cpy #COLS-1	; Are we on the last column?
	bne NOTLAST	; No, skip
	lda #>DEAD	; Yes, so replace the BIT7 table with zeroes,
	sta NB1+2	; making the cells to the right dead
	sta NB2+2

; Start at the bottom of this column and work upwards to the top.
; The row below the screen is dead.
NOTLAST lda #0
	sta BOT		; The row below the screen is dead
	sta WBOT

	ldy #ROWS	; Load row 191, then make it MID
	LOADROW NB1
	lda TOP
	sta MID
	lda WTOP
	sta WMID
	lda #ROWS-1
	sta ROW

; Inner loop: work up the current column, one row (byte) at a time,
; from row 191 down to row 0.
;
ROWLOOP ldy ROW
	lda ROWLO+1,y	; where this row's result goes
	sta STORE+1
	lda ROWHI+1,y
	sta STORE+2

	LOADROW NB2	; TOP = row above (dead when ROW=0)

; Calculate the next state of cells
; 1, 2 and 3 in the MID byte
;
LOTHREE
	ldx MID		; Get 5 bits from MID
	lda LUT1,x
	ldy TOP		; and 3 bits from TOP
	ora LUT2,y
	sta ADDR+1	; Save as low address byte
	ldx BOT		; Get 5 bits from BOT
	lda LUT3,x
	ora LUT4,y	; and 2 more bits from TOP
	sta ADDR+2	; Save as high address byte
			; *** Self-modifying code below ***
ADDR	lda $4000	; Get the next cells' states
	and #$0E	; Remove the duplicate states
	sta VAL		; and save in VAL

; Calculate the next state of cells
; 4, 5 and 6 in the MID byte.
; X still holds BOT, Y still holds TOP
;
HITHREE
	lda LUT5,x	; Get 5 bits from BOT
	ora LUT6,y	; and 2 bits from TOP
	sta ADDR2+2	; Save as high address byte
	ldx MID		; Get 5 bits from MID
	lda LUT7,x
	ora LUT8,y	; and 3 more bits from TOP
	sta ADDR2+1	; Save as low address byte
ADDR2	lda $4000	; Get the next cells' states
	and #$70	; Remove the duplicate states
	ora VAL		; and add them to VAL
	sta VAL

; Calculate the next state of cell 0 in the MID byte.
;
; The three windows (WTOP, WMID, WBOT) give three bits each,
; making a 9-bit index into the 512 byte table BIT0TAB:
;
;   index bit:	8 7 6	 5 4 3	  2 1 0
;		WBOT	 WMID	  WTOP
;
; X is only 8 bits, so index bit 8 (bit 2 of WBOT) goes into the high
; byte of the table address, using self-modifying code. The B0 tables
; move each window's bits into place. The result is 0 or 1, in bit 0.
;
CELLZERO
	ldx WBOT
	lda B0HI,x	; Table page, chosen by WBOT bit 2
	sta ADDR0+2
	lda B0BOT,x	; WBOT bits 0-1, moved to index bits 6-7
	ldx WMID
	ora B0MID,x	; WMID bits 0-2, moved to index bits 3-5
	ldx WTOP
	ora B0TOP,x	; WTOP bits 0-2
	tax

ADDR0	lda BIT0TAB,x	; Get the next state of cell 0
	ora VAL		; and add next state of cells 1 to 6

	ldx COL		; Write the new cells' states
STORE	sta HGR,x	; back to the HGR screen

; Move up a row
;
	lda MID
	sta BOT
	lda TOP
	sta MID
	lda WMID
	sta WBOT
	lda WTOP
	sta WMID

	lda ROW		; Are we done with this column?
	beq COLDONE	; Yes
	dec ROW		; No, so move up a row
	jmp ROWLOOP	; and loop

COLDONE inc COL		; Move to the next column
	lda COL
	cmp #COLS	; Have we done all the columns?
	beq DONE	; Yes
	jmp COLUMN	; No, loop back

DONE	lda $C082	; Bring the BASIC ROM back
	plp
	rts

; Lookup Tables
;--------------
	include "tables.s"	      ; LUT1 to LUT8 are here

; Screen row addresses. Index = row+1; entry 0 is the dead row.
	align 256
ROWLO	.byte <DEAD
Y	set 0
	repeat ROWS
	.byte <(HGR + (Y&7)*$400 + ((Y>>3)&7)*$80 + (Y>>6)*$28)
Y	set Y+1
	repend
	align 256
ROWHI	.byte >DEAD
Y	set 0
	repeat ROWS
	.byte >(HGR + (Y&7)*$400 + ((Y>>3)&7)*$80 + (Y>>6)*$28)
Y	set Y+1
	repend

; Cell 0: index bits 0-2 = WTOP, 3-5 = WMID, 6-8 = WBOT (low 3 bits of each).
; In each window, bit 1 is the column of the cell itself.
;
; DASM works out all 512 entries at assembly time. N counts the 1 bits,
; including the cell itself (index bit 4, which is WMID bit 1). The cell
; is alive next if N is 3 (a birth, or survival with two neighbours), or
; if N is 4 and it is already alive (survival with three neighbours).
; e.g. WTOP=110, WMID=001, WBOT=000: N=3, so a cell is born.
	align 256
BIT0TAB
I	set 0
	repeat 512
N	set (I&1)+((I>>1)&1)+((I>>2)&1)+((I>>3)&1)+((I>>4)&1)+((I>>5)&1)+((I>>6)&1)+((I>>7)&1)+((I>>8)&1)
	.byte [N == 3] | [[N == 4] & [[I>>4]&1]]
I	set I+1
	repend

; index helpers (only the low 3 bits of a window matter)
B0TOP
I	set 0
	repeat 256
	.byte I&7
I	set I+1
	repend
B0MID
I	set 0
	repeat 256
	.byte (I&7)<<3
I	set I+1
	repend
B0BOT
I	set 0
	repeat 256
	.byte (I&3)<<6
I	set I+1
	repend
B0HI
I	set 0
	repeat 256
	.byte >BIT0TAB + ((I>>2)&1)
I	set I+1
	repend

BIT7				; $80 if the index is odd
	repeat 128
	.byte 0,$80
	repend
DEAD	ds 256,0		; dead row, and "no right neighbour"
BUF	ds ROWS+1,0		; previous column, old values
THEEND
	echo "program ends at", THEEND
