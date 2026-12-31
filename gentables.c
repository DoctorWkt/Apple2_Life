/* Generates the big Life lookup table used by life.asm:
 *   TABLELO  20K, loads at $4000-$8FFF
 *   TABLEHI  12K, ends up at $D000-$FFFF (load at $2000, then CALL 2051)
 * Both are raw bytes with no header.
 *
 * Build and run:  cc -O2 -Wall -o gentables gentables.c && ./gentables
 */
#include <stdio.h>
#include <stdlib.h>

#define LO_PIECES 20            /* 1K pieces at $4000-$8FFF */
#define HI_PIECES 12            /* 1K pieces at $D000-$FFFF */
#define PIECES    (LO_PIECES + HI_PIECES)

static unsigned char table[PIECES][1024];

static int count3(unsigned v)   /* number of 1s in the low 3 bits */
{
    return (v & 1) + ((v >> 1) & 1) + ((v >> 2) & 1);
}

/* t, m, b are 5-bit windows of the rows above, at and below */
static unsigned char entry(unsigned t, unsigned m, unsigned b)
{
    unsigned r = 0;

    for (int i = 0; i < 3; i++) {       /* window cells 1, 2, 3 */
        /* total includes the cell itself */
        int total = count3(t >> i) + count3(m >> i) + count3(b >> i);
        int alive = (m >> (i + 1)) & 1;

        if (total == 3 || (total == 4 && alive))
            r |= 1u << i;
    }
    return (unsigned char)((r << 1) | (r << 4));
}

static void save(const char *name, int first, int pieces)
{
    FILE *f = fopen(name, "wb");

    if (!f || fwrite(table[first], 1024, pieces, f) != (size_t)pieces
           || fclose(f) != 0) {
        perror(name);
        exit(EXIT_FAILURE);
    }
    printf("%s: %d bytes\n", name, pieces * 1024);
}

int main(void)
{
    /* b picks the 1K piece; t and m pick the byte within it */
    for (unsigned b = 0; b < PIECES; b++)
        for (unsigned t = 0; t < 32; t++)
            for (unsigned m = 0; m < 32; m++) {
                unsigned offset = ((t >> 3) << 8) | ((t & 7) << 5) | m;
                table[b][offset] = entry(t, m, b);
            }

    save("TABLELO", 0, LO_PIECES);
    save("TABLEHI", LO_PIECES, HI_PIECES);
    return 0;
}
