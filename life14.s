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
;  - Runs of blank columns go through a short loop of their own.
;  - If only the middle byte is non-zero, MIDONLY gives cells 1 to 6.
;  - Y is the column throughout, and TOPBUF and BOTBUF are read where
;    they are needed instead of being copied to zero page. LUT1 is not
;    used: AND #$1F does the same job faster.
;  - If the rows above, at and below are all blank, the whole row is
;    skipped. Each row is checked for blankness before it is read ahead.
;
; Zero Page Locations
; -------------------
MID	equ $07		; Row being updated: bits 0-6, bit 7 = next byte bit 0
VAL	equ $09		; The next state of the cells in MID
CARRY	equ $FA		; Bit 0 = bit 0 of the last byte read ahead
; Blank row flags, zero if the old row had no live cells
FLAGT	equ $EB		; Row above (ROW-1)
FLAGM	equ $EC		; Row being updated
FLAGB	equ $ED		; Row below (ROW+1)
FLAGN	equ $EE		; Row being read ahead (ROW+2)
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

START	; jsr SEED	; Draw an r-pentonimo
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
	lda #$40
	sta CPSRC+2
	lda #$D0
	sta CPDST+2
	ldx #0
	ldy #$30	; 48 pages
CPSRC	lda $4000,x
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

PROCESS
; Patch the screen addresses for this row. Each half of an address is loaded
; once and stored into every instruction that needs it.
; The row being updated:
	lda ROWLO,x
	sta MIDT+1
	sta MIDB+1
	sta MIDS+1
	sta RUNT1+1
	sta RUNT2+1
	sta BIRTHT+1
	sta MIDM+1
	sta MIDSM+1
	sta MIDT0+1
	sta MIDB0+1
	sta MIDS0+1
	ora #1		; BIRTHS is one byte to the right (row addresses are even)
	sta BIRTHS+1
	lda ROWHI,x
	sta MIDT+2
	sta MIDB+2
	sta MIDS+2
	sta RUNT1+2
	sta RUNT2+2
	sta BIRTHT+2
	sta MIDM+2
	sta MIDSM+2
	sta MIDT0+2
	sta MIDB0+2
	sta MIDS0+2
	sta BIRTHS+2
; One byte lower, to reach the byte to the left
	lda ROWLO,x
	sec
	sbc #1
	sta LEFTB+1
	sta LEFTM+1
	lda ROWHI,x
	sbc #0
	sta LEFTB+2
	sta LEFTM+2
; Two rows ahead
	lda ROWLO+2,x
	sta AHEADF+1
	sta AHEADR+1
	sta AHEADRS+1
	sta AHEADL+1
	sta AHEADS+1
	sta AHEAD0L+1
	sta AHEAD0S+1
	lda ROWHI+2,x
	sta AHEADF+2
	sta AHEADR+2
	sta AHEADRS+2
	sta AHEADL+2
	sta AHEADS+2
	sta AHEAD0L+2
	sta AHEAD0S+2

	lda #0
	sta CARRY	; nothing to the right of column 39
	ldy #COLS-1
	bne LOOP	; always

; -------- top and bottom bytes are both zero
TBZERO
MIDT	lda HGR,y
	beq RUN
	jmp MIDONE

; -------- a run of blank columns
; Column Y is blank. If the byte two rows ahead is also zero, and there is no
; bit to carry into it, then BOTBUF is already right and there is nothing to
; do. A birth in cell 0 needs a live byte to the left, so it is only checked
; where the run ends.
RUN	lda CARRY
	lsr		; anything to carry into this byte?
	bcs RUNSLOW
RUNFAST
AHEADF	lda HGR,y	; two rows ahead
	bne RUNSLOW
	dey
	beq RUNEND
	lda TOPBUF,y
RUNT1	ora HGR,y
	ora BOTBUF,y
	beq RUNFAST
	bne RUNEND	; always

RUNSLOW	READAHEAD AHEADR,AHEADRS
	dey
	beq RUNEND
	lda TOPBUF,y
RUNT2	ora HGR,y
	ora BOTBUF,y
	beq RUN

; Column Y ends the run. Is cell 0 born in the blank column to its right?
RUNEND	lda TOPBUF,y
BIRTHT	and HGR,y
	and BOTBUF,y
	and #$40
	beq NOBIRTH
	lda #1
BIRTHS	sta HGR+1,y
NOBIRTH	cpy #0
	bne LOOP
	jmp LASTCOL

; -------- move left one byte
ADVANCE	READAHEAD AHEADL,AHEADS
	dey
	bne LOOP
	jmp LASTCOL

; -------- columns 39 to 1
LOOP	lda TOPBUF,y
	ora BOTBUF,y
	beq TBZERO
MIDB	lda HGR,y
	sta MID
	and #$03	; cells 0 and 1
	ldx TOPBUF,y
	ora TOPBIT,x	; top cells 0,1 into bits 2,3
	ldx BOTBUF,y
	ora BOTBIT,x	; bottom cells 0,1 into bits 4,5
	ldx TOPBUF-1,y
	ora LEFT7,x	; top left into bit 7
LEFTB	ldx HGR,y	; middle left byte
	ora LEFT6,x	; into bit 6
	lsr		; carry = cell 0
	ldx BOTBUF-1,y
	ora LEFT7,x	; bottom left into bit 7
	tax
	bcs ALIVEF
	lda CELLOFF,x
	bcc GOTF	; always
ALIVEF	lda CELLON,x
GOTF	sta VAL

; Cells 1, 2 and 3: build the big table address
	lda MID
	and #$1F	; 5 bits from MID
	ldx TOPBUF,y
	ora LUT2,x	; 3 bits from TOP
	sta LOF+1
	lda LUT4,x	; 2 more bits from TOP
	ldx BOTBUF,y
	ora LUT3,x	; 5 bits from BOT
	sta LOF+2
; Cells 4, 5 and 6. X still holds BOT
	lda LUT5,x
	ldx TOPBUF,y
	ora LUT6,x
	sta HIF+2
	lda LUT8,x
	ldx MID
	ora LUT7,x
	sta HIF+1
	txa
	sta TOPBUF,y	; old value, for the row below
LOF	lda $4000
	and #$0E
	ora VAL
	sta VAL
HIF	lda $4000
	and #$70
	ora VAL
MIDS	sta HGR,y	; write the new cells
	jmp ADVANCE

; -------- only the middle byte has live cells (apart from the left side)
MIDONE
MIDM	lda HGR,y
	sta MID
	and #$03	; cells 0 and 1
	ldx TOPBUF-1,y
	ora LEFT7,x	; top left into bit 7
LEFTM	ldx HGR,y	; middle left byte
	ora LEFT6,x	; into bit 6
	lsr		; carry = cell 0
	ldx BOTBUF-1,y
	ora LEFT7,x	; bottom left into bit 7
	tax
	bcs ALIVEM
	lda CELLOFF,x
	bcc GOTM	; always
ALIVEM	lda CELLON,x
GOTM	sta VAL
	ldx MID
	txa
	sta TOPBUF,y
	lda VAL
	ora MIDONLY,x	; cells 1 to 6
MIDSM	sta HGR,y
	jmp ADVANCE

; -------- column 0: Y is 0, and there is nothing to the left
LASTCOL	lda TOPBUF
MIDT0	ora HGR
	ora BOTBUF
	beq DONE0
MIDB0	lda HGR,y
	sta MID
	and #$03	; cells 0 and 1
	ldx TOPBUF,y
	ora TOPBIT,x	; top cells 0,1 into bits 2,3
	ldx BOTBUF,y
	ora BOTBIT,x	; bottom cells 0,1 into bits 4,5
	lsr		; carry = cell 0
	tax
	bcs ALIVEZ
	lda CELLOFF,x
	bcc GOTZ	; always
ALIVEZ	lda CELLON,x
GOTZ	sta VAL

; Cells 1, 2 and 3: build the big table address
	lda MID
	and #$1F	; 5 bits from MID
	ldx TOPBUF,y
	ora LUT2,x	; 3 bits from TOP
	sta LOZ+1
	lda LUT4,x	; 2 more bits from TOP
	ldx BOTBUF,y
	ora LUT3,x	; 5 bits from BOT
	sta LOZ+2
; Cells 4, 5 and 6. X still holds BOT
	lda LUT5,x
	ldx TOPBUF,y
	ora LUT6,x
	sta HIZ+2
	lda LUT8,x
	ldx MID
	ora LUT7,x
	sta HIZ+1
	txa
	sta TOPBUF,y	; old value, for the row below
LOZ	lda $4000
	and #$0E
	ora VAL
	sta VAL
HIZ	lda $4000
	and #$70
	ora VAL
MIDS0	sta HGR,y	; write the new cells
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
; Cells 1 to 6 when the rows above and below are blank: a cell stays alive
; only if both of its neighbours are alive
MIDONLY
I	set 0
	repeat 256
	.byte I & (I<<1) & (I>>1) & $7E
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
