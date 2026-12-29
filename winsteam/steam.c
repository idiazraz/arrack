/* Stand-in steam.exe. Games look for a running Steam: a process, registry entries and a few
 * named objects. This provides them, starts the game and stays until everything it started
 * has exited. Behaviour follows Valve's steam_helper in Proton.
 *   steam.exe GAME [args...]     GAME may be a Mac path */
#include <windows.h>
#include <winternl.h>
#include <wincrypt.h>
#include <stdio.h>
#include "verisign-g5.h"
#define DIR "C:\\Program Files (x86)\\Steam"
#define KEY "Software\\Valve\\Steam"

static void say(const char *fmt, ...) {
    va_list ap; va_start(ap, fmt); fputs("steam.exe: ", stderr); vfprintf(stderr, fmt, ap); fputc('\n', stderr); fflush(stderr); va_end(ap);
}
static void text(HKEY root, const char *key, const char *name, const char *v) { RegSetKeyValueA(root, key, name, REG_SZ, v, strlen(v) + 1); }
static void number(HKEY root, const char *key, const char *name, DWORD v) { RegSetKeyValueA(root, key, name, REG_DWORD, &v, sizeof v); }

/* The signed-in account, or 0. x64 only: methods take "this" first, structs come back by pointer. */
static DWORD account(void) {
    typedef struct { void **vt; } obj;
    HMODULE m = LoadLibraryA(DIR "\\steamclient64.dll");
    void *(*create)(const char *, int *) = m ? (void *)GetProcAddress(m, "CreateInterface") : NULL;
    obj *c = create ? create("SteamClient020", NULL) : NULL, *u; unsigned long long id = 0; int pipe, user = 0;
    if (!c) { say("the Steam bridge didn't load (error %lu)", GetLastError()); return 0; }
    if (!(pipe = ((int (*)(obj *))c->vt[0])(c))) { say("Steam isn't answering, is it running?"); return 0; }
    if ((user = ((int (*)(obj *, int))c->vt[2])(c, pipe))) {
        u = ((obj *(*)(obj *, int, int, const char *))c->vt[5])(c, user, pipe, "SteamUser021");
        if (u) ((unsigned long long *(*)(obj *, unsigned long long *))u->vt[2])(u, &id);
        ((void (*)(obj *, int, int))c->vt[4])(c, pipe, user);
    }
    ((char (*)(obj *, int))c->vt[1])(c, pipe);
    return (DWORD)id;
}

static DWORD WINAPI window(void *unused) {
    WNDCLASSA wc = {.lpfnWndProc = DefWindowProcA, .hInstance = GetModuleHandleA(NULL), .lpszClassName = "vguiPopupWindow"}; MSG msg;
    (void)unused; RegisterClassA(&wc);
    if (!CreateWindowA("vguiPopupWindow", "Steam", WS_POPUP, 40, 40, 400, 300, NULL, NULL, wc.hInstance, NULL)) return 1;
    while (GetMessageA(&msg, NULL, 0, 0) > 0) DispatchMessageA(&msg);
    return 0;
}

/* Some games check that steam_api is really signed by Valve. Windows trusts the root behind the older
 * signatures and macOS no longer ships it, so genuine files looked forged. Once per prefix; the Mac's
 * own trust settings aren't touched. */
static void trust_steam_api(void) {
    HKEY k; HCERTSTORE s;
    if (!RegOpenKeyExA(HKEY_LOCAL_MACHINE, "Software\\Microsoft\\SystemCertificates\\Root\\Certificates\\"
                       "4EB6D578499B1CCF5F581EAD56BE3D9B6744A5E5", 0, KEY_READ, &k)) { RegCloseKey(k); return; }
    s = CertOpenStore(CERT_STORE_PROV_SYSTEM_W, 0, 0, CERT_SYSTEM_STORE_LOCAL_MACHINE, L"Root");
    BOOL ok = s && CertAddEncodedCertificateToStore(s, X509_ASN_ENCODING, verisign_g5, sizeof verisign_g5,
                                                    CERT_STORE_ADD_USE_EXISTING, NULL);
    if (s) CertCloseStore(s, 0);
    say(ok ? "added the certificate that signed older steam_api files" : "couldn't add a certificate (error %lu)", GetLastError());
}

/* Games with Steam's startup wrapper announce themselves and wait for Steam to say it is ready. The
 * wrapper then checks ownership with the real Steam itself; nothing is decided here. The protocol
 * follows steam_drm_thread in Valve's steam_helper (see THIRD_PARTY_LICENSES.md). */
static void answer_waiting_games(void) {
    NTSTATUS (WINAPI *open)(HANDLE *, ACCESS_MASK, OBJECT_ATTRIBUTES *) = (void *)GetProcAddress(GetModuleHandleA("ntdll"), "NtOpenDirectoryObject");
    NTSTATUS (WINAPI *query)(HANDLE, void *, ULONG, BOOLEAN, BOOLEAN, ULONG *, ULONG *) = (void *)GetProcAddress(GetModuleHandleA("ntdll"), "NtQueryDirectoryObject");
    static const WCHAR ack[] = L"STEAM_START_ACK_EVENT"; const size_t n = ARRAYSIZE(ack) - 1;
    WCHAR path[64]; DWORD session = 1; UNICODE_STRING name; OBJECT_ATTRIBUTES at; HANDLE dir; ULONG at_entry = 0, size;
    union { struct { UNICODE_STRING name, type; } entry; char room[2048]; } b;
    ProcessIdToSessionId(GetCurrentProcessId(), &session);
    _snwprintf(path, ARRAYSIZE(path), L"\\Sessions\\%lu\\BaseNamedObjects", session);
    RtlInitUnicodeString(&name, path); InitializeObjectAttributes(&at, &name, 0, NULL, NULL);
    if (!open || !query || open(&dir, 1 /* DIRECTORY_QUERY */, &at)) { say("can't look for waiting games"); return; }
    for (BOOLEAN first = TRUE; !query(dir, &b, sizeof b, TRUE, first, &at_entry, &size); first = FALSE) {
        if (b.entry.name.Length < n * sizeof *ack || wcsncmp(b.entry.name.Buffer, ack, n)) continue;
        HANDLE e = OpenEventW(EVENT_MODIFY_STATE, FALSE, b.entry.name.Buffer);
        if (e) { SetEvent(e); CloseHandle(e); }
    }
    CloseHandle(dir);
}
static DWORD WINAPI startup_wrapper(void *unused) {
    /* "SREAM" is how Steam spells it. */
    HANDLE consume = CreateSemaphoreA(NULL, 0, 512, "STEAM_DIPC_CONSUME"), produce = CreateSemaphoreA(NULL, 1, 512, "SREAM_DIPC_PRODUCE");
    (void)unused;
    while (consume && produce && WaitForSingleObject(consume, INFINITE) == WAIT_OBJECT_0) {
        say("answering the game's Steam startup check"); /* first, or it mixes with the game's own output */
        answer_waiting_games(); ReleaseSemaphore(produce, 1, NULL);
    }
    return 0;
}

/* Skips one argument of a raw command line, so the game gets its own arguments untouched. */
static WCHAR *skip(WCHAR *p) {
    int quoted = 0, slashes = 0;
    for (; *p && (quoted || (*p != ' ' && *p != '\t')); p++) {
        if (*p == '"' && !(slashes & 1)) quoted = !quoted;
        slashes = *p == '\\' ? slashes + 1 : 0;
    }
    while (*p == ' ' || *p == '\t') p++;
    return p;
}

/* Wine can start its desktop and console host inside the game's job. They
 * outlive the game. Never stop them or ignore unknown or inaccessible children. */
static int only_helpers(HANDLE job) {
    struct { DWORD assigned, count; ULONG_PTR ids[2]; } p;
    if (!QueryInformationJobObject(job, JobObjectBasicProcessIdList, &p, sizeof p, NULL)
        || p.assigned != p.count || p.count > 2) return 0;
    for (DWORD i = 0; i < p.count; i++) {
        HANDLE h = OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, FALSE, (DWORD)p.ids[i]);
        WCHAR path[MAX_PATH]; DWORD n = MAX_PATH;
        if (!h) return 0;
        BOOL ok = QueryFullProcessImageNameW(h, 0, path, &n);
        CloseHandle(h);
        if (!ok || (lstrcmpiW(path, L"C:\\windows\\system32\\conhost.exe") &&
                    lstrcmpiW(path, L"C:\\windows\\system32\\explorer.exe"))) return 0;
    }
    return 1;
}

int wmain(int argc, WCHAR **argv) {
    char id[32] = "", key[96]; DWORD user, rc = 1; WCHAR *game, *cut, dir[4096], *line; size_t n;
    if (argc < 2) { say("no game given"); return 1; }
    if (!_wcsnicmp(argv[1], L"steam://", 8)) { say("ignored a steam:// link"); return 0; }

    CreateEventA(NULL, FALSE, FALSE, "Steam3Master_SharedMemLock");
    CreateEventA(NULL, FALSE, FALSE, "Global\\Valve_SteamIPC_Class");
    GetEnvironmentVariableA("SteamAppId", id, sizeof id);
    SetEnvironmentVariableA("SteamPath", DIR);
    text(HKEY_CURRENT_USER, KEY, "SteamPath", "c:/program files (x86)/steam");
    text(HKEY_CURRENT_USER, KEY, "SteamExe", "c:/program files (x86)/steam/steam.exe");
    text(HKEY_LOCAL_MACHINE, KEY, "InstallPath", DIR);
    text(HKEY_LOCAL_MACHINE, "Software\\Wow6432Node\\Valve\\Steam", "InstallPath", DIR);
    text(HKEY_CURRENT_USER, KEY "\\ActiveProcess", "SteamClientDll", DIR "\\steamclient.dll");
    text(HKEY_CURRENT_USER, KEY "\\ActiveProcess", "SteamClientDll64", DIR "\\steamclient64.dll");
    text(HKEY_CURRENT_USER, KEY "\\ActiveProcess", "SteamPath", DIR);
    number(HKEY_CURRENT_USER, KEY "\\ActiveProcess", "pid", GetCurrentProcessId());
    /* Connecting makes Steam count this process as the game, so setup must not: Steam would then
     * refuse to start the real game with "already running". */
    if (getenv("ARRACK_SETUP")) *id = 0;
    else {
        trust_steam_api(); CreateThread(NULL, 0, startup_wrapper, NULL, 0, NULL);
        user = account(); number(HKEY_CURRENT_USER, KEY "\\ActiveProcess", "ActiveUser", user);
        say(user ? "connected to Steam, signed in" : "no signed-in Steam account");
    }
    snprintf(key, sizeof key, KEY "\\Apps\\%s", id);
    if (*id) { number(HKEY_CURRENT_USER, key, "Installed", 1); number(HKEY_CURRENT_USER, key, "Running", 1); }
    CreateThread(NULL, 0, window, NULL, 0, NULL);

    game = argv[1];
    if (*game == '/') {
        WCHAR *(CDECL *dos)(const char *) = (void *)GetProcAddress(GetModuleHandleA("kernel32"), "wine_get_dos_file_name");
        char mac[4096]; WideCharToMultiByte(CP_UTF8, 0, game, -1, mac, sizeof mac, NULL, NULL);
        if (!dos || !(game = dos(mac))) { say("can't find %s", mac); return 1; }
    }
    lstrcpynW(dir, game, 4096); if ((cut = wcsrchr(dir, '\\'))) cut[cut == dir + 2] = 0;
    WCHAR *rest = skip(skip(GetCommandLineW())); n = wcslen(game);
    int batch = n > 4 && (!_wcsicmp(game + n - 4, L".bat") || !_wcsicmp(game + n - 4, L".cmd"));
    size_t room = n + wcslen(rest) + 32; line = malloc(room * sizeof *line);
    _snwprintf(line, room, batch ? L"cmd.exe /c \"\"%ls\" %ls\"" : *rest ? L"\"%ls\" %ls" : L"\"%ls\"", game, rest);

    /* A job tells us when the last process is gone. Launchers often exit before their game. */
    HANDLE job = CreateJobObjectA(NULL, NULL), port = CreateIoCompletionPort(INVALID_HANDLE_VALUE, NULL, 0, 1);
    JOBOBJECT_ASSOCIATE_COMPLETION_PORT link = {job, port}; STARTUPINFOW si = {.cb = sizeof si}; PROCESS_INFORMATION pi;
    /* Hand on our output, so a game's messages reach the log. */
    HANDLE *std[] = {&si.hStdInput, &si.hStdOutput, &si.hStdError}; DWORD which[] = {STD_INPUT_HANDLE, STD_OUTPUT_HANDLE, STD_ERROR_HANDLE};
    si.dwFlags = STARTF_USESTDHANDLES;
    for (int i = 0; i < 3; i++) { *std[i] = GetStdHandle(which[i]); SetHandleInformation(*std[i], HANDLE_FLAG_INHERIT, HANDLE_FLAG_INHERIT); }
    SetInformationJobObject(job, JobObjectAssociateCompletionPortInformation, &link, sizeof link);
    /* Steam's working folder is kept when it's inside Windows' view, which Wine sets up for us. */
    if (!CreateProcessW(batch ? NULL : game, line, NULL, NULL, TRUE, CREATE_SUSPENDED, NULL, NULL, &si, &pi) &&
        !CreateProcessW(batch ? NULL : game, line, NULL, NULL, TRUE, CREATE_SUSPENDED, NULL, dir, &si, &pi)) {
        say("the game didn't start (error %lu)", GetLastError()); return 1;
    }
    /* Setup may leave a helper running on purpose, so only the setup itself is waited for. */
    int tracked = !getenv("ARRACK_SETUP") && AssignProcessToJobObject(job, pi.hProcess);
    ResumeThread(pi.hThread); say("game started");
    WaitForSingleObject(pi.hProcess, INFINITE);
    if (tracked) for (DWORD msg; ;) {
        ULONG_PTR k; OVERLAPPED *o;
        if (GetQueuedCompletionStatus(port, &msg, &k, &o, 1000)) {
            if (msg == JOB_OBJECT_MSG_ACTIVE_PROCESS_ZERO) break;
        } else if (GetLastError() != WAIT_TIMEOUT || only_helpers(job)) break;
    }
    GetExitCodeProcess(pi.hProcess, &rc);
    if (*id) number(HKEY_CURRENT_USER, key, "Running", 0);
    say("game finished, exit code %lu", rc);
    return rc;
}
