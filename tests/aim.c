/* Aiming: a game hides the mouse and puts it back on one spot after every move. Moving sideways must not creep up or down, and
   clicks and the wheel must not move it. tests/aim.sh moves the mouse; a middle click ends each step. */
#include <windows.h>
#include <stdio.h>
#include <stdlib.h>
static const char *names[] = {"left", "right", "up", "down", "clicks and wheel", "slow left", "slow right"};
static int step, bad; static long sx, sy; static int first[7];
static BOOL raw; static POINT spot;
static void finish(void) {
    static BOOL begun; if (!begun) { begun = TRUE; sx = sy = 0; return; } /* the first middle click starts */
    if (step >= 7) return;
    long side = step < 2 || step > 4 ? sy : sx, along = step < 2 || step > 4 ? sx : sy; int ok = labs(side) <= 2;
    if (step == 4) ok = labs(sx) <= 1 && labs(sy) <= 1; else ok = ok && labs(along) > 50;
    if (step == 1 || step == 3 || step == 6) { int a = first[step - 1]; ok = ok && labs(labs(along) - labs(a)) <= labs(a) / 8; }
    first[step] = along;
    printf("%s spot %ld,%ld %s%s: x %ld, y %ld\n", ok ? "ok  " : "FAIL", spot.x, spot.y, names[step], raw ? " (raw input)" : "", sx, sy); fflush(stdout);
    bad |= !ok; step++; sx = sy = 0;
}
static LRESULT CALLBACK proc(HWND w, UINT m, WPARAM a, LPARAM l) {
    if (m == WM_SETCURSOR) { SetCursor(0); return TRUE; }
    if (m == WM_MBUTTONDOWN) { finish(); return 0; }
    if (m == WM_INPUT && raw) { RAWINPUT r; UINT n = sizeof r; if (GetRawInputData((HRAWINPUT)l, RID_INPUT, &r, &n, sizeof(RAWINPUTHEADER)) != (UINT)-1 && r.header.dwType == RIM_TYPEMOUSE && !(r.data.mouse.usFlags & MOUSE_MOVE_ABSOLUTE)) sx += r.data.mouse.lLastX, sy += r.data.mouse.lLastY; }
    return DefWindowProcA(w, m, a, l);
}
int main(int argc, char **argv) {
    SetProcessDPIAware(); int w = GetSystemMetrics(SM_CXSCREEN), h = GetSystemMetrics(SM_CYSCREEN);
    spot.x = argc > 1 ? atoi(argv[1]) : w / 2; spot.y = argc > 2 ? atoi(argv[2]) : 611; raw = argc > 3;
    WNDCLASSA c = {.lpfnWndProc = proc, .lpszClassName = "aim", .hbrBackground = (HBRUSH)GetStockObject(BLACK_BRUSH)}; RegisterClassA(&c);
    HWND a = CreateWindowExA(WS_EX_TOPMOST, "aim", "aim", WS_POPUP | WS_VISIBLE, 0, 0, w, h, 0, 0, 0, 0); SetForegroundWindow(a);
    if (raw) { RAWINPUTDEVICE d = {1, 2, 0, a}; RegisterRawInputDevices(&d, 1, sizeof d); }
    SetCursorPos(spot.x, spot.y); DWORD end = GetTickCount() + 25000; printf("ready %dx%d\n", w, h); fflush(stdout);
    while (step < 7 && GetTickCount() < end) {
        MSG m; while (PeekMessageA(&m, 0, 0, 0, PM_REMOVE)) DispatchMessageA(&m);
        POINT p; GetCursorPos(&p);
        if (p.x != spot.x || p.y != spot.y) { if (!raw) sx += p.x - spot.x, sy += p.y - spot.y; SetCursorPos(spot.x, spot.y); }
        Sleep(4); /* a frame */
    }
    if (step < 7) printf("FAIL only %d of 7 steps arrived\n", step), bad = 1;
    printf("%s\n", bad ? "FAIL" : "PASS"); return bad;
}
