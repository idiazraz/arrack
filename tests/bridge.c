/* Loads the Steam bridge and calls through it into the Mac steamclient library.
 *   bridge.exe        expects Steam to answer and prints the pipe and user
 *   bridge.exe none   expects a clean failure because Steam isn't there */
#include <windows.h>
#include <stdio.h>
#include <string.h>
#ifdef __i386__
#define METHOD __attribute__((thiscall))
#else
#define METHOD
#endif
struct client { void **vt; };
int main(int argc, char **argv) {
    int none = argc > 1 && !strcmp(argv[1], "none"), rc = -1;
    setvbuf(stdout, NULL, _IONBF, 0);
    HMODULE m = LoadLibraryA("lsteamclient.dll");
    if (!m) { printf("FAIL load error %lu\n", GetLastError()); return 1; }
    void *(__cdecl *create)(const char *, int *) = (void *)GetProcAddress(m, "CreateInterface");
    if (!create) { puts("FAIL no CreateInterface"); return 1; }
    struct client *c = create("SteamClient020", &rc);
    if (none) { puts(c ? "FAIL got a client without Steam" : "PASS clean failure without Steam"); return !!c; }
    if (!c) { puts("FAIL no SteamClient020"); return 1; }
    int pipe = ((int (METHOD *)(struct client *))c->vt[0])(c);
    int user = pipe ? ((int (METHOD *)(struct client *, int))c->vt[2])(c, pipe) : 0;
    int rel = pipe ? ((char (METHOD *)(struct client *, int))c->vt[1])(c, pipe) : 0;
    printf("%d-bit: pipe=%d user=%d released=%d\n", (int)sizeof(void *) * 8, pipe, user, rel);
    puts(pipe && user && rel ? "PASS" : "FAIL"); return !(pipe && user && rel);
}
