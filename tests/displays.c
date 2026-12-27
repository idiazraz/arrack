/* Asks Wine to read the screens again, over and over, from several threads, and checks nothing gets stuck.
 *   displays.exe [seconds] [threads] */
#include <windows.h>
#include <stdio.h>
#include <stdlib.h>
static ULONG_PTR (WINAPI *call)(ULONG); static volatile LONG rounds, stop, done, code;
static BOOL CALLBACK mon(HMONITOR m, HDC d, RECT *r, LPARAM p) { ++*(int *)p; return TRUE; }
static DWORD WINAPI refresh(void *a) { while (!stop) { ULONG_PTR r = call(code); if (r != 1) { printf("odd result %Ix\n", r); fflush(stdout); } InterlockedIncrement(&rounds); } InterlockedIncrement(&done); return 0; }
static DWORD WINAPI reader(void *a) { while (!stop) { int n = 0; EnumDisplayMonitors(0, 0, mon, (LPARAM)&n); DEVMODEW m = {.dmSize = sizeof m}; EnumDisplaySettingsW(0, ENUM_CURRENT_SETTINGS, &m); Sleep(1); } InterlockedIncrement(&done); return 0; }
int main(int c, char **v) {
    int secs = c > 1 ? atoi(v[1]) : 10, n = c > 2 ? atoi(v[2]) : 2; code = c > 3 ? atoi(v[3]) : 6; /* DisplayModeChanged */
    call = (void *)GetProcAddress(LoadLibraryA("win32u.dll"), "NtUserCallNoParam");
    if (!call) { puts("FAIL no NtUserCallNoParam"); return 1; }
    GetDesktopWindow();
    for (int i = 0; i < n; i++) CreateThread(0, 0, refresh, 0, 0, 0);
    CreateThread(0, 0, reader, 0, 0, 0);
    LONG last = 0; int still = 0;
    for (int t = 0; t < secs; t++) { Sleep(1000); if (rounds == last) { if (++still == 8) { printf("FAIL stuck after %ld rounds\n", rounds); fflush(stdout); ExitProcess(1); } } else still = 0; last = rounds; }
    stop = 1; for (int i = 0; i < 80 && done < n + 1; i++) Sleep(100);
    printf("%s %ld rounds\n", done == n + 1 ? "PASS" : "FAIL stuck", rounds); return done != n + 1;
}
