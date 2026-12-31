	processor 6502		; DASM

; Warren's 14th Game of Life for the Apple ][e.
; Written with help from Claude.
; (c) 2026 GPL3.
;
; Entry points:	 $800 (CALL 2048)  run; space pauses, other keys quit
;		 $803 (CALL 2051)  copy 12K at $2000 to $D000-$FFFF, bank 2
;
; Hi-res page 1, 280 x 192 cells, dead edges. The big lookup table and
; tables.s (LUT1 to LUT8) are the same as for life13.
;
; How it differs from life13:
;  - Rows are done top to bottom, and each row right to left. Screen
;    addresses are patched into the code once per row, and Y is the column.
;  - Each row is read once, two rows ahead. Bit 0 of the byte to the right
;    is put into bit 7, both on the screen and in BOTBUF. So the row being
;    updated can be read straight from the screen.
;  - TOPBUF holds the old row above, BOTBUF the row below.
;  - If the top, middle and bottom bytes are all zero, only a birth in
;    cell 0 is possible, and everything else is skipped.
;  - If the rows above, at and below are all blank, the whole row is
;    skipped. Each row is checked for blankness before it is read ahead.
;
; Zero Page Locations
; -------------------
TOP	equ $06		; Row above: bits 0-6 current, bit 7 = next byte bit 0
MID	equ $07		; Row being updated
BOT	equ $08		; Row below
VAL	equ $09		; The next state of the cells in MID
CARRY	equ $FA		; Bit 0 = bit 0 of the last byte read ahead
; Blank row flags, zero if the old row had no live cells
FLAGT	equ $EB		; Row above (ROW-1)
FLAGM	equ $EC		; Row being updated
FLAGB	equ $ED		; Row below (ROW+1)
FLAGN	equ $EE		; Row being read ahead (ROW+2)
COL	equ $FD		; 39 down to 0
ROW	equ $FE		; Row being updated, 0 to 191

HGR	equ $2000
ROW1	equ $2400	; Address of screen row 1
ROWS	equ 192
COLS	equ 40

; Point the instruction at label {1} at screen row X + {2}
	mac PATCH
	lda ROWLO+{2},x
	sta {1}+1
	lda ROWHI+{2},x
	sta {1}+2
	endm

; The same, but one byte lower, to reach the byte to the left
	mac PATCHL
	lda ROWLO,x
	sec
	sbc #1
	sta {1}+1
	lda ROWHI,x
	sbc #0
	sta {1}+2
	endm

; Read the byte two rows ahead, at column Y. Add bit 7 and keep it in BOTBUF.
; {1} labels the load and {2} the store, so that both can be patched.
	mac READAHEAD
{1}	lda HGR,y
	lsr CARRY	; carry = bit 0 of the byte to the right
	sta CARRY
	bcc .nobit
	ora #$80
{2}	sta HGR,y
.nobit	sta BOTBUF,y
	endm

	seg program
	org $800

	jmp START
	jmp COPYLC

START	jsr SEED	; Draw an r-pentonimo
	lda $C050	; Turn on graphics
	lda $C052	; Full screen
	lda $C054	; Page 1
	lda $C057	; and Hi-res
	jsr CLRBIT7
MAIN	jsr GENERATE
	lda $C000	; Has a key been pressed?
	bpl MAIN
	bit $C010
	cmp #$A0	; Space?
	bne QUIT
PAUSE	lda $C000
	bpl PAUSE
	bit $C010
	cmp #$A0
	bne QUIT
	jmp MAIN
QUIT	lda $C051
	rts

; GENERATE needs bit 7 of every screen byte to be clear to begin with
CLRBIT7	ldx #0
	ldy #$20	; 32 pages
CB7PG	sty CB7L+2
	sty CB7S+2
CB7L	lda HGR,x
	and #$7F
CB7S	sta HGR,x
	inx
	bne CB7L
	iny
	cpy #$40
	bne CB7PG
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

; ------------------------------------------------ one generation
GENERATE
	php
	sei		; the vectors are part of the table
	lda $C080	; read language card RAM, bank 2

	lda #0		; The row above the screen is dead
	ldy #COLS-1
CLRTOP	sta TOPBUF,y
	dey
	bpl CLRTOP
	sta ROW
	sta FLAGT	; the row above the screen is blank
	ldx #0
	jsr SCAN
	sta FLAGM
	ldx #1
	jsr SCAN
	sta FLAGB

; Get rows 0 and 1 ready: add bit 7, and put row 1 in BOTBUF
	lda #0
	sta CARRY
	ldy #COLS-1
PRE0	lda HGR,y
	lsr CARRY
	sta CARRY
	bcc PRE0NB
	ora #$80
	sta HGR,y
PRE0NB	dey
	bpl PRE0

	lda #0
	sta CARRY
	ldy #COLS-1
PRE1	lda ROW1,y
	lsr CARRY
	sta CARRY
	bcc PRE1NB
	ora #$80
	sta ROW1,y
PRE1NB	sta BOTBUF,y
	dey
	bpl PRE1

; -------- one row
NEXTROW	ldx ROW
	inx
	inx
	jsr SCAN	; is the row two ahead blank?
	sta FLAGN
	ldx ROW
	lda FLAGT
	ora FLAGM
	ora FLAGB
	bne PROCESS

; Three blank rows: nothing can change, and BOTBUF is already all zero.
; Only a non-blank row two ahead still has to be read.
	lda FLAGN
	beq SKIPPED
	PATCH SKIPL,2
	PATCH SKIPS,2
	lda #0
	sta CARRY
	ldy #COLS-1
SKIPRD	READAHEAD SKIPL,SKIPS
	dey
	bpl SKIPRD
SKIPPED	jmp ROWEND

PROCESS	PATCH MIDT,0	; the row being updated
	PATCH MIDB,0
	PATCH MIDS,0
	PATCH MIDS2,0
	PATCH MIDT0,0
	PATCH MIDB0,0
	PATCH MIDS0,0
	PATCHL LEFTB
	PATCHL LEFTK
	PATCH AHEADL,2	; two rows ahead
	PATCH AHEADS,2
	PATCH AHEAD0L,2
	PATCH AHEAD0S,2

	lda #0
	sta CARRY	; nothing to the right of column 39
	ldy #COLS-1
	bne LOOP	; always

; -------- move left one byte
ADVANCE	READAHEAD AHEADL,AHEADS
	dey
	bne LOOP
	jmp LASTCOL

; -------- columns 39 to 1
LOOP	lda TOPBUF,y
MIDT	ora HGR,y
	ora BOTBUF,y
	bne BUSY
; All blank: cell 0 is born if the three bytes to the left have bit 6 set
	lda TOPBUF-1,y
LEFTK	and HGR,y
	and BOTBUF-1,y
	and #$40
	beq ADVANCE
	lda #1
MIDS2	sta HGR,y
	bne ADVANCE	; always

BUSY	sty COL
	lda TOPBUF,y
	sta TOP
	lda BOTBUF,y
	sta BOT
MIDB	lda HGR,y
	sta MID

; Cell 0: pack its eight neighbours into one byte, with the cell itself
; going into the carry flag to choose between two tables
	and #$03	; cell 0 and cell 1
	ldx TOP
	ora TOPBIT,x	; top cells 0,1 into bits 2,3
	ldx BOT
	ora BOTBIT,x	; bottom cells 0,1 into bits 4,5
	ldx TOPBUF-1,y
	ora LEFT7,x	; top left into bit 7
LEFTB	ldx HGR,y	; middle left byte
	ora LEFT6,x	; into bit 6
	lsr		; carry = cell 0
	ldx BOTBUF-1,y
	ora LEFT7,x	; bottom left into bit 7
	tax
	bcs ALIVE
	lda CELLOFF,x
	bcc GOTC0	; always
ALIVE	lda CELLON,x
GOTC0	sta VAL

; Calculate the next state of cells
; 1, 2 and 3 in the MID byte
;
	ldx MID		; Get 5 bits from MID
	lda LUT1,x
	ldy TOP		; and 3 bits from TOP
	ora LUT2,y
	sta ADDRLO+1	; Save as low address byte
	ldx BOT		; Get 5 bits from BOT
	lda LUT3,x
	ora LUT4,y	; and 2 more bits from TOP
	sta ADDRLO+2	; Save as high address byte
			; *** Self-modifying code below ***
ADDRLO	lda $4000	; Get the next cells' states
	and #$0E	; Remove the duplicate states
	ora VAL		; add cell 0
	sta VAL

; Calculate the next state of cells
; 4, 5 and 6 in the MID byte.
; X still holds BOT, Y still holds TOP
;
	lda LUT5,x	; Get 5 bits from BOT
	ora LUT6,y	; and 2 bits from TOP
	sta ADDRHI+2	; Save as high address byte
	ldx MID		; Get 5 bits from MID
	lda LUT7,x
	ora LUT8,y	; and 3 more bits from TOP
	sta ADDRHI+1	; Save as low address byte
ADDRHI	lda $4000	; Get the next cells' states
	and #$70	; Remove the duplicate states
	ora VAL		; and add cells 0 to 3


	ldy COL
MIDS	sta HGR,y	; write the new cells
	lda MID
	sta TOPBUF,y	; old value, for the row below
	jmp ADVANCE

; -------- column 0: there is nothing to the left
LASTCOL	lda TOPBUF
MIDT0	ora HGR
	ora BOTBUF
	beq DONE0
MIDB0	lda HGR
	sta MID
	lda TOPBUF
	sta TOP
	lda BOTBUF
	sta BOT
	lda MID
	and #$03
	ldx TOP
	ora TOPBIT,x
	ldx BOT
	ora BOTBIT,x
	lsr
	tax
	bcs ALIVE0
	lda CELLOFF,x
	bcc GOTC00
ALIVE0	lda CELLON,x
GOTC00	sta VAL

; Calculate the next state of cells
; 1, 2 and 3 in the MID byte
;
	ldx MID		; Get 5 bits from MID
	lda LUT1,x
	ldy TOP		; and 3 bits from TOP
	ora LUT2,y
	sta ADDRLO0+1	; Save as low address byte
	ldx BOT		; Get 5 bits from BOT
	lda LUT3,x
	ora LUT4,y	; and 2 more bits from TOP
	sta ADDRLO0+2	; Save as high address byte
			; *** Self-modifying code below ***
ADDRLO0	lda $4000	; Get the next cells' states
	and #$0E	; Remove the duplicate states
	ora VAL		; add cell 0
	sta VAL

; Calculate the next state of cells
; 4, 5 and 6 in the MID byte.
; X still holds BOT, Y still holds TOP
;
	lda LUT5,x	; Get 5 bits from BOT
	ora LUT6,y	; and 2 bits from TOP
	sta ADDRHI0+2	; Save as high address byte
	ldx MID		; Get 5 bits from MID
	lda LUT7,x
	ora LUT8,y	; and 3 more bits from TOP
	sta ADDRHI0+1	; Save as low address byte
ADDRHI0	lda $4000	; Get the next cells' states
	and #$70	; Remove the duplicate states
	ora VAL		; and add cells 0 to 3


MIDS0	sta HGR
	lda MID
	sta TOPBUF
DONE0	ldy #0
	READAHEAD AHEAD0L,AHEAD0S

ROWEND	lda FLAGM	; move the flags up a row
	sta FLAGT
	lda FLAGB
	sta FLAGM
	lda FLAGN
	sta FLAGB
	inc ROW
	lda ROW
	cmp #ROWS
	beq DONE
	jmp NEXTROW
DONE	lda $C082	; ROM back
	plp
	rts

; -------- is screen row X blank?
; Returns A = 0 if it is, non-zero as soon as a live cell is found.
; Rows 192 and 193 are the dead rows. Changes Y.
SCAN	lda ROWLO,x
	sta SCAN1+1
	sta SCAN2+1
	sta SCAN3+1
	sta SCAN4+1
	lda ROWHI,x
	sta SCAN1+2
	sta SCAN2+2
	sta SCAN3+2
	sta SCAN4+2
	ldy #COLS-1
SCANLP
SCAN1	lda HGR,y
	bne SCANRT
	dey
SCAN2	lda HGR,y
	bne SCANRT
	dey
SCAN3	lda HGR,y
	bne SCANRT
	dey
SCAN4	lda HGR,y
	bne SCANRT
	dey
	bpl SCANLP	; if not taken, A is still 0
SCANRT	rts

; ------------------------------------------------ tables
	include "tables.s"	; LUT1..LUT8

; Screen row addresses. Rows 192 and 193 are dead rows below the screen.
	align 256
ROWLO
Y	set 0
	repeat ROWS
	.byte <(HGR + (Y&7)*$400 + ((Y>>3)&7)*$80 + (Y>>6)*$28)
Y	set Y+1
	repend
	.byte <DEADROW,<DEADROW
	align 256
ROWHI
Y	set 0
	repeat ROWS
	.byte >(HGR + (Y&7)*$400 + ((Y>>3)&7)*$80 + (Y>>6)*$28)
Y	set Y+1
	repend
	.byte >DEADROW,>DEADROW

	align 256
TOPBIT			; bits 0,1 moved to bits 2,3
I	set 0
	repeat 256
	.byte (I&3)<<2
I	set I+1
	repend
BOTBIT			; bits 0,1 moved to bits 4,5
I	set 0
	repeat 256
	.byte (I&3)<<4
I	set I+1
	repend
LEFT6			; bit 6 kept where it is
I	set 0
	repeat 256
	.byte I&$40
I	set I+1
	repend
LEFT7			; bit 6 moved to bit 7
I	set 0
	repeat 256
	.byte (I&$40)<<1
I	set I+1
	repend
; New state of cell 0, indexed by its eight neighbours
CELLOFF
I	set 0
	repeat 256
N	set (I&1)+((I>>1)&1)+((I>>2)&1)+((I>>3)&1)+((I>>4)&1)+((I>>5)&1)+((I>>6)&1)+((I>>7)&1)
	.byte [N == 3]
I	set I+1
	repend
CELLON
I	set 0
	repeat 256
N	set (I&1)+((I>>1)&1)+((I>>2)&1)+((I>>3)&1)+((I>>4)&1)+((I>>5)&1)+((I>>6)&1)+((I>>7)&1)
	.byte [N == 2] | [N == 3]
I	set I+1
	repend

DEADROW	ds COLS,0	; must not cross a page
	ds 1,0		; dead byte left of TOPBUF
TOPBUF	ds COLS,0
	ds 1,0		; dead byte left of BOTBUF
BOTBUF	ds COLS,0
THEEND
	echo "program ends at", THEEND
