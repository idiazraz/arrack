/* ClipCursor on a scaled desktop: pushed into both corners, the mouse must reach the last pixel of the area and never leave it.
   edge.exe LEFT TOP RIGHT BOTTOM, moved by "aim edge" from tests/aim.sh. */
#include <windows.h>
#include <stdio.h>
#include <stdlib.h>
static int step;
static LRESULT CALLBACK proc(HWND w, UINT m, WPARAM a, LPARAM l) { if (m == WM_MBUTTONDOWN) { step++; return 0; } return DefWindowProcA(w, m, a, l); }
static void pump(void) { MSG m; while (PeekMessageA(&m, 0, 0, 0, PM_REMOVE)) DispatchMessageA(&m); }
int main(int argc, char **argv) {
    if (argc < 5) return 2;
    SetProcessDPIAware(); RECT r = {atoi(argv[1]), atoi(argv[2]), atoi(argv[3]), atoi(argv[4])};
    WNDCLASSA c = {.lpfnWndProc = proc, .lpszClassName = "aim", .hbrBackground = (HBRUSH)GetStockObject(BLACK_BRUSH)}; RegisterClassA(&c);
    HWND a = CreateWindowExA(WS_EX_TOPMOST, "aim", "aim", WS_POPUP | WS_VISIBLE, 0, 0, GetSystemMetrics(SM_CXSCREEN), GetSystemMetrics(SM_CYSCREEN), 0, 0, 0, 0);
    SetForegroundWindow(a); DWORD t = GetTickCount(); while (GetTickCount() - t < 400) pump(), Sleep(4);
    SetCursorPos((r.left + r.right) / 2, (r.top + r.bottom) / 2); printf("ready\n"); fflush(stdout);
    POINT p, lo = {99999, 99999}, hi = {-99999, -99999}; int on = 0; t = GetTickCount();
    while (step < 2 && GetTickCount() - t < 15000) {
        pump(); if (step == 1 && !on) on = ClipCursor(&r) && GetForegroundWindow() == a;
        GetCursorPos(&p); if (on && step == 1) lo.x = min(lo.x, p.x), lo.y = min(lo.y, p.y), hi.x = max(hi.x, p.x), hi.y = max(hi.y, p.y);
        Sleep(2);
    }
    int ok = lo.x == r.left && lo.y == r.top && hi.x == r.right - 1 && hi.y == r.bottom - 1;
    printf("%s limit %ld,%ld-%ld,%ld reached %ld,%ld to %ld,%ld\n", ok ? "ok  " : "FAIL", r.left, r.top, r.right, r.bottom, lo.x, lo.y, hi.x, hi.y);
    ClipCursor(0); return !ok;
}
