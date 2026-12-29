/* Acts like a Steam game: finds steamclient through the registry, connects, then hands over to
 * a second process and exits early, like many launchers do. */
#include <windows.h>
#include <stdio.h>
#ifdef __i386__
#define METHOD __attribute__((thiscall))
#define DLL "SteamClientDll"
#else
#define METHOD
#define DLL "SteamClientDll64"
#endif
struct client { void **vt; };
int main(int argc, char **argv) {
    char path[MAX_PATH] = "", cwd[MAX_PATH], self[MAX_PATH], line[MAX_PATH + 16]; DWORD n = sizeof path, pid = 0, user = 0, four = 4;
    setvbuf(stdout, NULL, _IONBF, 0);
    if (argc > 1 && !strcmp(argv[1], "--child")) { Sleep(2000); puts("child done"); return 0; }
    #define AP "Software\\Valve\\Steam\\ActiveProcess"
    RegGetValueA(HKEY_CURRENT_USER, AP, DLL, RRF_RT_REG_SZ, NULL, path, &n);
    RegGetValueA(HKEY_CURRENT_USER, AP, "pid", RRF_RT_DWORD, NULL, &pid, &four);
    RegGetValueA(HKEY_CURRENT_USER, AP, "ActiveUser", RRF_RT_DWORD, NULL, &user, &four);
    HANDLE steam = OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, FALSE, pid);
    GetCurrentDirectoryA(sizeof cwd, cwd);
    printf("%d-bit steam-process=%d user=%d cwd=%s\n", (int)sizeof(void *) * 8, steam != NULL, user != 0, cwd);
    for (int i = 1; i < argc; i++) printf("arg=%s\n", argv[i]);
    HMODULE m = LoadLibraryExA(path, NULL, LOAD_WITH_ALTERED_SEARCH_PATH);
    void *(__cdecl *create)(const char *, int *) = m ? (void *)GetProcAddress(m, "CreateInterface") : NULL;
    struct client *c = create ? create("SteamClient020", NULL) : NULL;
    MEMORY_BASIC_INFORMATION mi = {0}; if (c) VirtualQuery(c, &mi, sizeof mi);
    int pipe = c ? ((int (METHOD *)(struct client *))c->vt[0])(c) : 0;
    if (pipe) ((char (METHOD *)(struct client *, int))c->vt[1])(c, pipe);
    printf("pipe=%d inside-steamclient=%d\n", pipe != 0, c && mi.AllocationBase == m);
    /* Steam's startup wrapper: announce, then wait for Steam's answer. */
    char ack[64]; snprintf(ack, sizeof ack, "STEAM_START_ACK_EVENT_%lu_1", GetCurrentProcessId());
    HANDLE consume = CreateSemaphoreA(NULL, 0, 512, "STEAM_DIPC_CONSUME"), ready = CreateEventA(NULL, FALSE, FALSE, ack); HKEY root;
    ReleaseSemaphore(consume, 1, NULL);
    printf("startup-answer=%d\n", WaitForSingleObject(ready, 10000) == WAIT_OBJECT_0);
    /* Seen the same from 32-bit and 64-bit games. */
    printf("steam-api-root=%d\n", !RegOpenKeyExA(HKEY_LOCAL_MACHINE, "Software\\Microsoft\\SystemCertificates\\Root\\Certificates\\"
           "4EB6D578499B1CCF5F581EAD56BE3D9B6744A5E5", 0, KEY_READ, &root));
    STARTUPINFOA si = {.cb = sizeof si}; PROCESS_INFORMATION pi;
    GetModuleFileNameA(NULL, self, sizeof self); snprintf(line, sizeof line, "\"%s\" --child", self);
    CreateProcessA(NULL, line, NULL, NULL, FALSE, 0, NULL, NULL, &si, &pi);
    puts(pipe && steam ? "GAME PASS" : "GAME FAIL"); return pipe && steam ? 5 : 1;
}
