// Generate the small LUTs
//
// LUT1[x] = x & $1F              LUT5[x] = page[x >> 3]
// LUT2[x] = (x << 5) & $E0       LUT6[x] = x >> 6
// LUT3[x] = page[x & $1F]        LUT7[x] = x >> 3
// LUT4[x] = (x >> 3) & 3         LUT8[x] = (x << 2) & $E0
// page[0..31] = $40,$44,...,$8C,$D0,$D4,...,$FC

#include <stdio.h>

int LUT1[256];
int LUT2[256];
int LUT3[256];
int LUT4[256];
int LUT5[256];
int LUT6[256];
int LUT7[256];
int LUT8[256];

int page[] = {
  0x40, 0x44, 0x48, 0x4c,
  0x50, 0x54, 0x58, 0x5c,
  0x60, 0x64, 0x68, 0x6c,
  0x70, 0x74, 0x78, 0x7c,
  0x80, 0x84, 0x88, 0x8c,
  0xd0, 0xd4, 0xd8, 0xdc,
  0xe0, 0xe4, 0xe8, 0xec,
  0xf0, 0xf4, 0xf8, 0xfc
};

int main() {
  int x;

  for (x=0; x < 256; x++) {
    LUT1[x] = x & 0x1F;
    LUT2[x] = (x << 5) & 0xE0;
    LUT3[x] = page[x & 0x1F];
    LUT4[x] = (x >> 3) & 3;
    LUT5[x] = page[x >> 3];
    LUT6[x] = x >> 6;
    LUT7[x] = x >> 3;
    LUT8[x] = (x << 2) & 0xE0;
  }

  // Print out LUT1
  printf("        align 256\nLUT1 dc.b ");
  for (x=0; x < 256; x++) {
    printf("0x%x", LUT1[x]);
    if (x == 255) { printf("\n\n"); break; }
    if ((x % 16) == 15) printf("\n     dc.b ");
    else printf(", ");
  }

  // Print out LUT2
  printf("        align 256\nLUT2 dc.b ");
  for (x=0; x < 256; x++) {
    printf("0x%x", LUT2[x]);
    if (x == 255) { printf("\n\n"); break; }
    if ((x % 16) == 15) printf("\n     dc.b ");
    else printf(", ");
  }

  // Print out LUT3
  printf("        align 256\nLUT3 dc.b ");
  for (x=0; x < 256; x++) {
    printf("0x%x", LUT3[x]);
    if (x == 255) { printf("\n\n"); break; }
    if ((x % 16) == 15) printf("\n     dc.b ");
    else printf(", ");
  }

  // Print out LUT4
  printf("        align 256\nLUT4 dc.b ");
  for (x=0; x < 256; x++) {
    printf("0x%x", LUT4[x]);
    if (x == 255) { printf("\n\n"); break; }
    if ((x % 16) == 15) printf("\n     dc.b ");
    else printf(", ");
  }

  // Print out LUT5
  printf("        align 256\nLUT5 dc.b ");
  for (x=0; x < 256; x++) {
    printf("0x%x", LUT5[x]);
    if (x == 255) { printf("\n\n"); break; }
    if ((x % 16) == 15) printf("\n     dc.b ");
    else printf(", ");
  }

  // Print out LUT6
  printf("        align 256\nLUT6 dc.b ");
  for (x=0; x < 256; x++) {
    printf("0x%x", LUT6[x]);
    if (x == 255) { printf("\n\n"); break; }
    if ((x % 16) == 15) printf("\n     dc.b ");
    else printf(", ");
  }

  // Print out LUT7
  printf("        align 256\nLUT7 dc.b ");
  for (x=0; x < 256; x++) {
    printf("0x%x", LUT7[x]);
    if (x == 255) { printf("\n\n"); break; }
    if ((x % 16) == 15) printf("\n     dc.b ");
    else printf(", ");
  }

  // Print out LUT8
  printf("        align 256\nLUT8 dc.b ");
  for (x=0; x < 256; x++) {
    printf("0x%x", LUT8[x]);
    if (x == 255) { printf("\n\n"); break; }
    if ((x % 16) == 15) printf("\n     dc.b ");
    else printf(", ");
  }

  return(0);
}
