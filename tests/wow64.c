// 32-bit program that makes many Windows system calls from several threads and checks that the stack
// selector is still right after each one. Uses no graphics.
#include <stdio.h>
#include <windows.h>

#define THREADS 4
#define CALLS 200000
typedef LONG (WINAPI *query_t)(HANDLE, const void *, int, void *, ULONG, ULONG *);
static query_t query;
static unsigned short want;
static volatile LONG bad, done;

static DWORD WINAPI work(void *arg) {
    MEMORY_BASIC_INFORMATION info;
    unsigned key = 0x1234567u * ((unsigned)(ULONG_PTR)arg + 1);
    for (unsigned i = 0; i < CALLS; i++) {
        unsigned short ss;
        unsigned before = key + i, after;
        LONG status = query((HANDLE)-1, &key, 0, &info, sizeof info, NULL);
        asm volatile("movw %%ss, %0\n\tpushl %1\n\tpopl %2" : "=r"(ss), "=&r"(before), "=r"(after) : "1"(before));
        if (status || ss != want || after != before || info.State != MEM_COMMIT) InterlockedIncrement(&bad);
        InterlockedIncrement(&done);
    }
    return 0;
}

int main(void) {
    HANDLE t[THREADS];
    LARGE_INTEGER a, b, f;
    asm volatile("movw %%ss, %0" : "=r"(want));
    query = (query_t)(void *)GetProcAddress(GetModuleHandleA("ntdll.dll"), "NtQueryVirtualMemory");
    if (!query) return 2;
    QueryPerformanceFrequency(&f);
    QueryPerformanceCounter(&a);
    for (int i = 0; i < THREADS; i++) t[i] = CreateThread(NULL, 0, work, (void *)(ULONG_PTR)i, 0, NULL);
    DWORD wait = WaitForMultipleObjects(THREADS, t, TRUE, 60000);
    QueryPerformanceCounter(&b);
    printf("%ld calls, %ld wrong, %.0f ns each per thread\n", done, bad,
           (b.QuadPart - a.QuadPart) * 1e9 / f.QuadPart / CALLS);
    return wait || bad || done != THREADS * CALLS;
}
