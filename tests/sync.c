/* Windows sync objects: checks the results, then measures how fast threads can wake each other.
 *   sync.exe [speed]    speed: only the measurements */
#include <windows.h>
#include <stdio.h>
#include <string.h>
static int bad; static void ok(int c, const char *w) { if (!c) bad++; printf("%s %s\n", c ? "ok  " : "FAIL", w); }
static HANDLE a, b, sem, done, stop; static volatile LONG count, order_bad, inside; static LONG rounds;
static DWORD WINAPI pong(void *u) { (void)u; for (LONG i = 0; i < rounds; i++) { WaitForSingleObject(a, INFINITE); SetEvent(b); } return 0; }
static DWORD WINAPI worker(void *u) {
    HANDLE h[2] = {sem, stop}; (void)u;
    while (WaitForMultipleObjects(2, h, FALSE, INFINITE) == WAIT_OBJECT_0) if (InterlockedDecrement(&count) == 0) SetEvent(done);
    return 0;
}
static DWORD WINAPI locker(void *m) {
    for (int i = 0; i < 3000; i++) { WaitForSingleObject(m, INFINITE); if (InterlockedIncrement(&inside) != 1) order_bad++; InterlockedDecrement(&inside); ReleaseMutex(m); } return 0;
}
static DWORD WINAPI abandon(void *m) { WaitForSingleObject(m, INFINITE); return 0; }
static void CALLBACK apc(ULONG_PTR p) { *(volatile LONG *)p = 1; }
static DWORD WINAPI alertable(void *u) { (void)u; return SleepEx(3000, TRUE) == WAIT_IO_COMPLETION && WaitForSingleObjectEx(stop, 3000, TRUE) == WAIT_IO_COMPLETION ? 7 : 0; }
static double now(void) { LARGE_INTEGER c, f; QueryPerformanceCounter(&c); QueryPerformanceFrequency(&f); return (double)c.QuadPart / f.QuadPart; }
int main(int argc, char **argv) {
    SYSTEM_INFO si; GetSystemInfo(&si); setvbuf(stdout, NULL, _IONBF, 0);
    if (argc > 2) { HANDLE e = OpenEventA(EVENT_ALL_ACCESS, FALSE, argv[1]), f = OpenEventA(EVENT_ALL_ACCESS, FALSE, argv[2]); return WaitForSingleObject(e, 5000) == 0 && SetEvent(f) ? 0 : 1; }
    HANDLE t[64]; double s; LONG prev;
    if (argc < 2) {
        HANDLE m = CreateMutexA(NULL, FALSE, NULL), man = CreateEventA(NULL, TRUE, FALSE, NULL), au = CreateEventA(NULL, FALSE, TRUE, NULL), h[2] = {man, au};
        ok(WaitForSingleObject(au, 0) == 0 && WaitForSingleObject(au, 0) == WAIT_TIMEOUT, "auto-reset event resets");
        SetEvent(man); ok(!WaitForSingleObject(man, 0) && !WaitForSingleObject(man, 0), "manual event stays set");
        s = now(); ok(WaitForMultipleObjects(2, h, TRUE, 200) == WAIT_TIMEOUT && now() - s > .15 && now() - s < .5, "wait for all times out");
        SetEvent(au); ok(WaitForMultipleObjects(2, h, TRUE, 200) == 0 && WaitForSingleObject(au, 0) == WAIT_TIMEOUT, "wait for all takes both");
        sem = CreateSemaphoreA(NULL, 1, 2, NULL); ok(ReleaseSemaphore(sem, 1, &prev) && prev == 1 && !ReleaseSemaphore(sem, 1, NULL) && GetLastError() == ERROR_TOO_MANY_POSTS, "semaphore limit");
        for (int i = 0; i < 8; i++) t[i] = CreateThread(NULL, 0, locker, m, 0, NULL);
        ok(WaitForMultipleObjects(8, t, TRUE, 20000) == 0 && !order_bad, "mutex lets one thread in at a time");
        t[0] = CreateThread(NULL, 0, abandon, m, 0, NULL); WaitForSingleObject(t[0], 5000); ok(WaitForSingleObject(m, 2000) == WAIT_ABANDONED, "abandoned mutex is reported"); ReleaseMutex(m);
        ok(!ReleaseMutex(m) && GetLastError() == ERROR_NOT_OWNER, "releasing someone else's mutex fails");
        volatile LONG hit = 0; stop = CreateEventA(NULL, TRUE, FALSE, NULL); t[0] = CreateThread(NULL, 0, alertable, NULL, 0, NULL); Sleep(100);
        QueueUserAPC(apc, t[0], (ULONG_PTR)&hit); Sleep(200); QueueUserAPC(apc, t[0], (ULONG_PTR)&hit); DWORD rc = 0; WaitForSingleObject(t[0], 8000); GetExitCodeThread(t[0], &rc); ok(rc == 7 && hit, "alertable waits are interrupted");
        HANDLE x = CreateEventA(NULL, FALSE, FALSE, "ark-x"), y = CreateEventA(NULL, FALSE, FALSE, "ark-y"); char self[MAX_PATH], line[MAX_PATH + 32]; STARTUPINFOA st = {.cb = sizeof st}; PROCESS_INFORMATION pi;
        GetModuleFileNameA(NULL, self, sizeof self); snprintf(line, sizeof line, "\"%s\" ark-x ark-y", self); CreateProcessA(NULL, line, NULL, NULL, FALSE, 0, NULL, NULL, &st, &pi); Sleep(500); SetEvent(x);
        ok(WaitForSingleObject(y, 5000) == 0 && WaitForSingleObject(pi.hProcess, 5000) == 0, "events work between processes");
    }
    a = CreateEventA(NULL, FALSE, FALSE, NULL); b = CreateEventA(NULL, FALSE, FALSE, NULL); rounds = 30000;
    t[0] = CreateThread(NULL, 0, pong, NULL, 0, NULL); s = now(); for (LONG i = 0; i < rounds; i++) { SetEvent(a); WaitForSingleObject(b, INFINITE); } double pp = 2 * rounds / (now() - s);
    sem = CreateSemaphoreA(NULL, 0, 1 << 20, NULL); done = CreateEventA(NULL, FALSE, FALSE, NULL); stop = CreateEventA(NULL, TRUE, FALSE, NULL);
    int n = si.dwNumberOfProcessors > 60 ? 60 : si.dwNumberOfProcessors; for (int i = 0; i < n; i++) t[i] = CreateThread(NULL, 0, worker, NULL, 0, NULL);
    s = now(); int frames = 0; while (now() - s < 4) { count = 256; ReleaseSemaphore(sem, 256, NULL); if (WaitForSingleObject(done, 10000)) { ok(0, "worker batch finished"); break; } frames++; }
    double fps = frames / (now() - s); SetEvent(stop); ok(WaitForMultipleObjects(n, t, TRUE, 10000) == 0, "workers stop");
    printf("cpus=%lu ping-pong=%.0f/s job-batches=%.0f/s\n", si.dwNumberOfProcessors, pp, fps); return bad != 0;
}
