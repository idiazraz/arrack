/* Moves one window while another keeps changing shape, each on its own thread, and checks nothing gets stuck.
 *   shapes.exe [seconds] */
#include <windows.h>
#include <stdio.h>
#include <stdlib.h>
static volatile LONG rounds[2], stop, done;
static void pump(void) { MSG m; while (PeekMessageA(&m, 0, 0, 0, PM_REMOVE)) DispatchMessageA(&m); }
static HWND window(int x) { return CreateWindowA("shapes", "shapes", WS_POPUP | WS_VISIBLE, x, 200, 160, 120, 0, 0, 0, 0); }
static DWORD WINAPI mover(void *a) {
    HWND w = window(100);
    for (int i = 0; !stop; i++) { SetWindowPos(w, 0, 100 + i % 8, 200, 160, 120, SWP_NOACTIVATE | SWP_NOZORDER | SWP_FRAMECHANGED); pump(); InterlockedIncrement(&rounds[0]); }
    DestroyWindow(w); InterlockedIncrement(&done); return 0;
}
static DWORD WINAPI shaper(void *a) {
    HWND w = window(300);
    for (int i = 0; !stop; i++) {
        SetWindowRgn(w, CreateRoundRectRgn(0, 0, 160 - i % 16, 120, 20, 20), TRUE);
        SetWindowPos(w, 0, 300, 200 + i % 8, 160, 120 + i % 4, SWP_NOACTIVATE | SWP_NOZORDER | SWP_FRAMECHANGED);
        pump(); InterlockedIncrement(&rounds[1]);
    }
    DestroyWindow(w); InterlockedIncrement(&done); return 0;
}
int main(int c, char **v) {
    int secs = c > 1 ? atoi(v[1]) : 10; LONG last[2] = {0}; int still[2] = {0};
    WNDCLASSA k = {.lpfnWndProc = DefWindowProcA, .lpszClassName = "shapes", .hbrBackground = (HBRUSH)(COLOR_WINDOW + 1)}; RegisterClassA(&k);
    CreateThread(0, 0, mover, 0, 0, 0); CreateThread(0, 0, shaper, 0, 0, 0);
    for (int t = 0; t < secs; t++) { Sleep(1000); for (int i = 0; i < 2; i++) {
        still[i] = rounds[i] == last[i] ? still[i] + 1 : 0; last[i] = rounds[i];
        if (still[i] == 5) { printf("FAIL %s stuck after %ld rounds\n", i ? "shaper" : "mover", last[i]); fflush(stdout); TerminateProcess(GetCurrentProcess(), 1); }
    } }
    stop = 1; for (int i = 0; i < 50 && done < 2; i++) Sleep(100);
    printf("%s %ld moves, %ld shapes\n", done == 2 ? "PASS" : "FAIL stuck,", rounds[0], rounds[1]); fflush(stdout);
    TerminateProcess(GetCurrentProcess(), done != 2); return 1;
}
