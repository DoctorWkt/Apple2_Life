VERSION=14

all:    img

img:    life.bin TABLELO
	ac -d life14.dsk TABLEHI
	ac -d life14.dsk TABLELO
	ac -d life14.dsk LIFE
	ac -d life14.dsk HELLO
	ac -d life14.dsk RPENT
	ac -d life14.dsk MOIRE
	ac -p life14.dsk TABLEHI B 0x2000 < TABLEHI
	ac -p life14.dsk TABLELO B 0x4000 < TABLELO
	ac -p life14.dsk LIFE B 0x800 < life.bin
	ac -bas life14.dsk HELLO < hello.bas
	ac -bas life14.dsk RPENT < rpent.bas
	ac -p life14.dsk MOIRE B 0x2000 < moire.bin

run:    img
	linapple -1 life14.dsk

RUN:    run

life.bin: life$(VERSION).s tables.s
	dasm life$(VERSION).s -f3 -olife.bin

gentables: gentables.c
	cc -O2 -Wall -o gentables gentables.c

TABLELO: gentables
	./gentables

genluts: genluts.c
	cc -O2 -Wall -o genluts genluts.c

tables.s: genluts
	./genluts > tables.s

clean:
	rm -f gentables TABLELO TABLEHI
	rm -f genluts tables.s
	rm -f life.bin
