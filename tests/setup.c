/* Pretends to be an installer: notes its arguments, then exits with the code given first. */
#include <stdio.h>
#include <stdlib.h>
int main(int c, char **v) { FILE *f = fopen("C:\\setup.txt", "a"); for (int i = 1; i < c; i++) fprintf(f, "[%s]", v[i]); fputs("\n", f); fclose(f); return c > 1 ? atoi(v[1]) : 0; }
