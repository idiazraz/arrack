/* ARRACK_SCREEN: the game must see the size it was promised, and the mouse and windows must land where it puts them. */
#include <windows.h>
#include <stdio.h>
#include <stdlib.h>
static int bad, monitors;
static void check(int ok, const char *what, int a, int b) { printf("%s %s: %d %d\n", ok ? "ok" : "BAD", what, a, b); bad |= !ok; }
static BOOL CALLBACK one(HMONITOR m, HDC dc, LPRECT r, LPARAM p) {
    MONITORINFOEXA i = {.cbSize = sizeof i}; DEVMODEA d = {.dmSize = sizeof d};
    GetMonitorInfoA(m, (MONITORINFO *)&i); EnumDisplaySettingsA(i.szDevice, ENUM_CURRENT_SETTINGS, &d);
    int w = i.rcMonitor.right - i.rcMonitor.left, h = i.rcMonitor.bottom - i.rcMonitor.top;
    printf("monitor %s at %ld,%ld %dx%d %luHz\n", i.szDevice, i.rcMonitor.left, i.rcMonitor.top, w, h, d.dmDisplayFrequency);
    check(w == (int)d.dmPelsWidth && h == (int)d.dmPelsHeight, "monitor size matches its mode", w, h);
    monitors++; return TRUE;
}
static void pump(int ms) { MSG m; DWORD end = GetTickCount() + ms; while (GetTickCount() < end) { while (PeekMessageA(&m, 0, 0, 0, PM_REMOVE)) DispatchMessageA(&m); Sleep(5); } }
int main(int argc, char **argv) {
    int want_w = argc > 1 ? atoi(argv[1]) : 2560, want_h = argc > 2 ? atoi(argv[2]) : 1440;
    SetProcessDPIAware();
    int w = GetSystemMetrics(SM_CXSCREEN), h = GetSystemMetrics(SM_CYSCREEN);
    check(w == want_w && h == want_h, "screen size", w, h);
    EnumDisplayMonitors(0, 0, one, 0);
    POINT keep, p; GetCursorPos(&keep);
    static const POINT at[] = {{0, 0}, {1, 1}, {3, 3}, {777, 333}, {1281, 719}, {2047, 1151}, {-1, -1}};
    SetCursorPos(9, 9); /* a new Windows session already believes it is at 0,0 */
    for (unsigned i = 0; i < sizeof at / sizeof *at; i++) {
        POINT q = at[i]; if (q.x < 0) q.x = w - 2, q.y = h - 2;
        SetCursorPos(q.x, q.y); Sleep(150); GetCursorPos(&p); /* after 100 ms Wine asks macOS */
        check(p.x == q.x && p.y == q.y, "mouse stays where it was put", p.x - q.x, p.y - q.y);
    }
    SetCursorPos(keep.x, keep.y);
    WNDCLASSA c = {.lpfnWndProc = DefWindowProcA, .lpszClassName = "screen", .hbrBackground = (HBRUSH)(COLOR_WINDOW + 1)}; RegisterClassA(&c);
    HWND a = CreateWindowA("screen", "screen", WS_POPUP | WS_VISIBLE, 0, 0, w, h, 0, 0, 0, 0); pump(500);
    RECT r; GetWindowRect(a, &r); check(r.left == 0 && r.top == 0 && r.right == w && r.bottom == h, "borderless window fills the screen", r.right, r.bottom);
    GetClientRect(a, &r); check(r.right == w && r.bottom == h, "borderless picture size", r.right, r.bottom);
    for (int i = 0; i < 8; i++) {
        int x = 101 + i * 7, y = 103 + i * 3; SetWindowPos(a, 0, x, y, 641 + i, 363 + i, SWP_NOZORDER); pump(120); GetWindowRect(a, &r);
        check(r.left == x && r.top == y && r.right - r.left == 641 + i && r.bottom - r.top == 363 + i, "window stays where it was put", r.left - x, r.top - y);
    }
    DestroyWindow(a);
    DEVMODEA d = {.dmSize = sizeof d}; EnumDisplaySettingsA(0, ENUM_CURRENT_SETTINGS, &d);
    d.dmFields = DM_PELSWIDTH | DM_PELSHEIGHT | DM_DISPLAYFREQUENCY;
    LONG rc = ChangeDisplaySettingsA(&d, CDS_FULLSCREEN); check(rc == 0, "full screen at that size", rc, 0);
    printf("holding\n"); fflush(stdout); pump(1500); ChangeDisplaySettingsA(0, 0);
    check(GetSystemMetrics(SM_CXSCREEN) == w, "size after full screen", GetSystemMetrics(SM_CXSCREEN), 0);
    printf("%d monitors\n%s\n", monitors, bad ? "FAIL" : "PASS"); return bad;
}
