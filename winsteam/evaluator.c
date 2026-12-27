/* Runs a game's Steam install script: registry entries and installers such as DirectX or a
 * publisher's launcher. Steam for Mac asks for Valve's iscriptevaluator.exe but doesn't ship it.
 *   iscriptevaluator.exe SCRIPT.vdf        %INSTALLDIR% comes from ARRACK_INSTALLDIR
 * Built 32-bit, so HKLM\Software means the 32-bit view, as in Windows Steam. */
#include <windows.h>
#include <stdio.h>
typedef struct node { char *key, *value; struct node *child, *next; } node;
static int steps, failed, depth_guard;

static void say(const char *fmt, ...) { va_list ap; va_start(ap, fmt); printf("setup: "); vprintf(fmt, ap); putchar('\n'); fflush(stdout); va_end(ap); }

static char *token(char **p, int *quoted) {
    char *s = *p, *out, *w; *quoted = 0;
    for (;;) { while (*s && (unsigned char)*s <= ' ') s++; if (s[0] == '/' && s[1] == '/') { while (*s && *s != '\n') s++; continue; } break; }
    if (!*s) { *p = s; return NULL; }
    if (*s == '{' || *s == '}') { out = calloc(1, 2); *out = *s; *p = s + 1; return out; }
    out = w = malloc(strlen(s) + 1);
    if (*s == '"') { *quoted = 1; for (s++; *s && *s != '"'; s++) { if (*s == '\\' && (s[1] == '\\' || s[1] == '"')) s++; *w++ = *s; } if (*s) s++; }
    else while ((unsigned char)*s > ' ' && *s != '{' && *s != '}' && *s != '"') *w++ = *s++;
    *w = 0; *p = s; return out;
}
static node *parse(char **p, int depth) {
    node *first = NULL, **end = &first; int q; char *k, *v;
    while (depth < 32 && (k = token(p, &q)) && (q || *k != '}')) {
        if (!q && *k == '{') continue;
        if (!(v = token(p, &q))) break;
        node *n = calloc(1, sizeof *n); n->key = k;
        if (!q && *v == '{') n->child = parse(p, depth + 1); else n->value = v;
        *end = n; end = &n->next;
    }
    return first;
}
static node *load(const char *path) {
    FILE *f = fopen(path, "rb"); long n; char *b, *p; if (!f) return NULL;
    fseek(f, 0, SEEK_END); n = ftell(f); rewind(f); b = p = calloc(1, n + 1); fread(b, 1, n, f); fclose(f); return parse(&p, 0);
}
static node *find(node *n, const char *k) { for (; n; n = n->next) if (!_stricmp(n->key, k)) return n; return NULL; }
static const char *get(node *n, const char *k, const char *d) { n = find(n, k); return n && n->value ? n->value : d; }

static void expand(const char *in, const char *dir, char *out, size_t room) {
    size_t n = 0; char tmp[4096];
    while (*in && n + 1 < sizeof tmp) {
        if (!_strnicmp(in, "%INSTALLDIR%", 12)) { n += snprintf(tmp + n, sizeof tmp - n, "%s", dir); if (n >= sizeof tmp) n = sizeof tmp - 1; in += 12; }
        else tmp[n++] = *in++;
    }
    tmp[n] = 0; if (!ExpandEnvironmentStringsA(tmp, out, room)) *out = 0;
}
static HKEY root_of(const char *path, const char **rest) {
    static const struct { const char *name; HKEY key; } r[] = {{"HKEY_LOCAL_MACHINE", HKEY_LOCAL_MACHINE}, {"HKLM", HKEY_LOCAL_MACHINE},
        {"HKEY_CURRENT_USER", HKEY_CURRENT_USER}, {"HKCU", HKEY_CURRENT_USER}, {"HKEY_CLASSES_ROOT", HKEY_CLASSES_ROOT}, {"HKCR", HKEY_CLASSES_ROOT}};
    for (int i = 0; i < 6; i++) { size_t n = strlen(r[i].name); if (!_strnicmp(path, r[i].name, n) && path[n] == '\\') { *rest = path + n + 1; return r[i].key; } }
    return NULL;
}
static int unix_or_dos(const char *in, char *out, size_t room) {      /* Mac paths live on Z: */
    snprintf(out, room, *in == '/' ? "Z:%s" : "%s", in); for (char *c = out; *c; c++) if (*c == '/') *c = '\\';
    return GetFileAttributesA(out) != INVALID_FILE_ATTRIBUTES;
}

static void run_step(node *step, const char *dir) {
    node *b = step->child, *need = find(b, "Requirement_OS"); const char *rest = NULL, *mark = get(b, "HasRunKey", NULL);
    DWORD want = strtoul(get(b, "MinimumHasRunValue", "1"), NULL, 0), have = 0, size = sizeof have; HKEY root = mark ? root_of(mark, &rest) : NULL;
    if (need && !strcmp(get(need->child, "Is64BitWindows", "1"), "0")) return;
    steps++;
    if (root && !RegGetValueA(root, rest, step->key, RRF_RT_REG_DWORD, NULL, &have, &size) && have >= want) { say("%s: already done", step->key); return; }
    for (int i = 1; i < 32; i++) {
        char key[16], exe[4096], path[4096], args[4096], line[8300]; DWORD rc = 1; STARTUPINFOA si = {.cb = sizeof si}; PROCESS_INFORMATION pi;
        snprintf(key, sizeof key, "process %d", i); const char *p = get(b, key, NULL); if (!p) break;
        snprintf(key, sizeof key, "command %d", i); expand(get(b, key, ""), dir, args, sizeof args); expand(p, dir, exe, sizeof exe);
        unix_or_dos(exe, path, sizeof path); size_t n = strlen(path); int msi = n > 4 && !_stricmp(path + n - 4, ".msi");
        snprintf(line, sizeof line, msi ? "msiexec.exe /i \"%s\" %s" : "\"%s\" %s", path, args); say("%s: running %s", step->key, line);
        char cwd[4096], *cut; strcpy(cwd, path); if ((cut = strrchr(cwd, '\\'))) *cut = 0;
        if (!CreateProcessA(NULL, line, NULL, NULL, FALSE, 0, NULL, cut ? cwd : NULL, &si, &pi)) { say("%s: couldn't start (error %lu)", step->key, GetLastError()); failed++; return; }
        WaitForSingleObject(pi.hProcess, INFINITE); GetExitCodeProcess(pi.hProcess, &rc); CloseHandle(pi.hProcess); CloseHandle(pi.hThread);
        say("%s: exit code %lu", step->key, rc);
        /* 1638: a newer version is there. 1641, 3010: done, wants a restart. */
        if (rc && rc != 1638 && rc != 1641 && rc != 3010 && strcmp(get(b, "IgnoreExitCode", "0"), "1")) { failed++; return; }
    }
    if (root) RegSetKeyValueA(root, rest, step->key, REG_DWORD, &want, sizeof want);
}
static void registry(node *keys, const char *dir) {
    for (; keys; keys = keys->next) {
        const char *rest, *lang = getenv("SteamAppLanguage"); HKEY root = root_of(keys->key, &rest); if (!root) continue;
        for (node *t = keys->child; t; t = t->next) for (node *v = t->child; v; v = v->next) {
            node *one = v, *stop = v->next;
            if (v->child) { if (_stricmp(t->key, lang ? lang : "english")) continue; one = v->child; stop = NULL; }  /* language { string { ... } } */
            const char *type = v->child ? v->key : t->key;
            for (; one && one != stop; one = one->next) {
                char text[4096]; if (!one->value) continue; expand(one->value, dir, text, sizeof text); DWORD num = strtoul(text, NULL, 0);
                if (!_stricmp(type, "dword")) RegSetKeyValueA(root, rest, one->key, REG_DWORD, &num, sizeof num);
                else RegSetKeyValueA(root, rest, one->key, REG_SZ, text, strlen(text) + 1);
            }
        }
        steps++; say("registry: %s", keys->key);
    }
}
/* Steam's wrapper format isn't documented, so look for the known parts anywhere, including in
 * other scripts it names. */
static void walk(node *list, const char *dir) {
    char own[4096], path[4096]; const char *d = NULL; static const char *names[] = {"installdir", "install_dir", "installpath", "install_path", "apppath", "path"};
    for (int i = 0; i < 6 && !d; i++) d = get(list, names[i], NULL);
    if (d && unix_or_dos(d, own, sizeof own) && (GetFileAttributesA(own) & FILE_ATTRIBUTE_DIRECTORY)) dir = own;
    for (node *n = list; n; n = n->next) {
        if (!_stricmp(n->key, "Run Process On Uninstall") || !_stricmp(n->key, "kvsignatures")) continue;
        if (n->value) {
            size_t len = strlen(n->value); if (len < 5 || _stricmp(n->value + len - 4, ".vdf") || depth_guard > 4) continue;
            char full[4096]; snprintf(full, sizeof full, "%s\\%s", dir, n->value);
            if (unix_or_dos(n->value, path, sizeof path) || unix_or_dos(full, path, sizeof path)) {
                char sub[4096]; strcpy(sub, path); char *cut = strrchr(sub, '\\'); if (cut) *cut = 0; depth_guard++; walk(load(path), sub); depth_guard--;
            }
        } else if (!_stricmp(n->key, "Registry")) registry(n->child, dir);
        else if (find(n->child, "process 1")) run_step(n, dir);
        else walk(n->child, dir);
    }
}
int main(int argc, char **argv) {
    char dir[4096] = "", path[4096]; const char *d = getenv("ARRACK_INSTALLDIR"); if (d) unix_or_dos(d, dir, sizeof dir);
    if (argc < 2) return 2;
    if (unix_or_dos(argv[1], path, sizeof path)) walk(load(path), dir); else say("script not found: %s", path);
    if (!steps && *dir) { say("no steps recognised, using the game's own script"); snprintf(path, sizeof path, "%s\\installscript.vdf", dir); walk(load(path), dir); }
    say("%d step(s), %d failed", steps, failed); return failed ? 1 : 0;
}
