// Turns on Steam Play in the x86_64 Mac Steam client. Inserted into steam_osx.
//
// Two changes, both in memory, made before Steam runs any of this code:
//   1. CCompatManager's "enabled" virtual answers yes and sets the flag it reads.
//   2. FindToolForTargetApp falls back to Arrack for Windows games without a usable Mac build.
// Every offset below is checked against the loaded code first. If anything differs, for example
// after a Steam update, Steam is left alone.
#include "finder.h"
#include <CoreServices/CoreServices.h>
#include <mach-o/dyld.h>
#include <mach-o/getsect.h>
#include <mach/mach.h>
#include <stdarg.h>
#include <stdbool.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <unistd.h>

#define TOOL_NAME        "arrack_proton"
#define LEGACY_TOOL_NAME "arrack"
#define ENABLED_OFF  0x810
#define TOOLS_OFF    0x320
#define COUNT_OFF    0x330
#define TOOL_SIZE    0x140
#define TOOL_NAME_OFF 0x48
#define OS_WINDOWS   1u
#define OS_MAC       2u

typedef void *(*find_tool_fn)(void *, uint32_t);
typedef const void *(*find_mapping_fn)(void *, uint32_t);
typedef uint32_t (*platforms_fn)(void *, uint32_t);
static find_tool_fn orig_find_tool; static find_mapping_fn find_mapping; static platforms_fn valid_platforms;
static uintptr_t manager_vtable;

static void note(const char *fmt, ...) {
    const char *path = getenv("ARRACK_LOG"); FILE *f = path ? fopen(path, "a") : stderr;
    if (!f) return;
    time_t t = time(NULL); struct tm tm; char when[32]; strftime(when, sizeof when, "%F %T", localtime_r(&t, &tm));
    fprintf(f, "%s arrack[%d]: ", when, getpid());
    va_list ap; va_start(ap, fmt); vfprintf(f, fmt, ap); va_end(ap); fputc('\n', f);
    if (path) fclose(f);
}

static uint64_t enabled(uint8_t *self) {
    if (*(uintptr_t *)self != manager_vtable) return self[ENABLED_OFF];
    if (!self[ENABLED_OFF]) { self[ENABLED_OFF] = 1; note("Steam Play switched on"); }
    return 1;
}

static void *our_tool(uint8_t *mgr) {
    uint8_t *t = *(uint8_t **)(mgr + TOOLS_OFF); int n = *(int *)(mgr + COUNT_OFF);
    void *legacy = NULL;
    for (int i = 0; t && i < n && i < 4096; i++, t += TOOL_SIZE) {
        const char *name = *(const char **)(t + TOOL_NAME_OFF);
        if (!name) continue;
        if (!strcmp(name, TOOL_NAME)) return t;
        if (!strcmp(name, LEGACY_TOOL_NAME)) legacy = t;
    }
    return legacy;
}

static bool use_windows_build(uint32_t app, uint32_t os) {
    if (os == ~0u || !(os & OS_WINDOWS)) return false;
    // Metal Gear Rising ships an i386 Mac launcher that fails with OS error 86.
    return !(os & OS_MAC) || app == 235460;
}

static void *find_tool(void *mgr, uint32_t app) {
    void *tool = orig_find_tool(mgr, app);
    if (tool || !app || !((uint8_t *)mgr)[ENABLED_OFF]) return tool;
    if (find_mapping(mgr, app)) return NULL;            // the user made a choice for this game
    uint32_t os = valid_platforms(mgr, app);
    if (!use_windows_build(app, os)) return NULL;
    static bool told; void *ours = our_tool(mgr);
    if (!told) { told = true; note("first Windows fallback %u: %s", app, ours ? "using Arrack" : "Arrack tool not registered"); }
    return ours;
}

#ifdef ARRACK_TESTING
int arrack_fail_protect;
#endif
static int protect(uintptr_t page, size_t len, vm_prot_t flags) {
#ifdef ARRACK_TESTING
    if (arrack_fail_protect && !--arrack_fail_protect) return 0;
#endif
    return vm_protect(mach_task_self(), page, len, 0, flags) == KERN_SUCCESS;
}

// Zero means untouched. Negative means the copy succeeded but restoring protection failed.
static int write_mem(uintptr_t at, const void *data, size_t n, vm_prot_t after) {
    uintptr_t page = at & ~(uintptr_t)(vm_page_size - 1); size_t len = at + n - page;
    if (!protect(page, len, VM_PROT_READ | VM_PROT_WRITE | VM_PROT_COPY)) return 0;
    memcpy((void *)at, data, n);
    return protect(page, len, after) ? 1 : -1;
}

static int contains(uintptr_t fn, uintptr_t end, const char *bytes, size_t n) {
    return fn && end > fn && memmem((void *)fn, end - fn, bytes, n);
}
#define HAS(fn, end, s) contains(fn, end, s, sizeof(s) - 1)

// First virtual of the C++ class with this mangled name.
static uintptr_t vtable_of(const ark_image *im, const char *type) {
    static const char *segs[] = {"__TEXT", "__TEXT", "__DATA_CONST", "__DATA"}, *sects[] = {"__const", "__cstring", "__const", "__const"};
    uintptr_t name = 0, info = 0, vt = 0; size_t n = strlen(type) + 1; unsigned long size;
    for (int i = 0; i < 2 && !name; i++) {
        uint8_t *p = getsectiondata(im->mh, segs[i], sects[i], &size), *q = p ? memmem(p, size, type, n) : NULL;
        name = (uintptr_t)q;
    }
    for (int pass = 0; pass < 2 && name; pass++) for (int i = 2; i < 4; i++) {
        uintptr_t *p = (void *)getsectiondata(im->mh, segs[i], sects[i], &size);
        for (size_t k = 1; p && k + 1 < size / 8; k++) {
            if (!pass && p[k] == name) { if (info) return 0; info = (uintptr_t)&p[k - 1]; }
            if (pass && info && p[k] == info && !p[k - 1]) { if (vt) return 0; vt = (uintptr_t)&p[k + 1]; }
        }
    }
    return vt;
}

// Returns 1 when both changes are in, 0 when Steam was left alone.
int arrack_patch(const struct mach_header_64 *mh, intptr_t slide) {
    ark_image im;
    if (!ark_open(&im, mh, slide)) { note("not an x86_64 image, left alone"); return 0; }
    uintptr_t e_en, e_find, e_map, e_plat, e_wild;
    uintptr_t en = ark_func_by_string(&im, "CCompatManager::BIsCompatibilityToolEnabled");
    uintptr_t find = ark_func_by_string(&im, "FindToolForTargetApp matched with itself - ignoring: %u %s");
    uintptr_t map = ark_func_by_string(&im, "FindMapping: Invalid unAppID == k_nAppIdAll, use GetWildcardMapping().");
    uintptr_t plat = ark_func_by_string(&im, "AppID %u does not advertise linux as a supported platform, but a linux specific depot is present.\n");
    uintptr_t wild = ark_func_by_string(&im, "GetWildcardMapping: Invalid unAppID k_nAppIdAll");
    uintptr_t vt = vtable_of(&im, "14CCompatManager");
    ark_func(&im, en, &e_en); ark_func(&im, find, &e_find); ark_func(&im, map, &e_map); ark_func(&im, plat, &e_plat); ark_func(&im, wild, &e_wild);
    free(im.funcs);

    static const uint8_t prologue[15] = {0x55, 0x48,0x89,0xE5, 0x41,0x57, 0x41,0x56, 0x41,0x54, 0x53, 0x48,0x83,0xEC,0x10};
    uintptr_t text = (uintptr_t)im.text, getter = vt ? *(uintptr_t *)vt : 0;
    const char *bad =
        !en || !find || !map || !plat || !wild ? "a function is missing" :
        !vt || getter < text || getter + 16 > text + im.text_size ? "the manager class is missing" :
        !HAS(getter, getter + 16, "\x87\x10\x08\x00\x00") ? "the enabled query changed" :
        !HAS(en, e_en, "\x80\xBB\x10\x08\x00\x00\x01") ? "the enabled flag moved" :
        memcmp((void *)find, prologue, sizeof prologue) ? "the tool lookup changed" :
        !HAS(find, e_find, "\x80\xBF\x10\x08\x00\x00\x01") || !HAS(find, e_find, "\x48\x8B\x43\x48") ? "the tool lookup's fields moved" :
        !HAS(wild, e_wild, "\x49\x63\x87\x30\x03\x00\x00") || !HAS(wild, e_wild, "\x49\x8B\x97\x20\x03\x00\x00") ||
        !HAS(wild, e_wild, "\x48\x81\xC2\x40\x01\x00\x00") ? "the tool list layout changed" : NULL;
    if (bad) { note("Steam left alone: %s", bad); return 0; }

    // Trampoline: the 15 displaced bytes, which don't depend on their address, then a jump back.
    uint8_t jmp[14] = {0xFF, 0x25, 0, 0, 0, 0}; vm_address_t tramp = 0;
    if (vm_allocate(mach_task_self(), &tramp, vm_page_size, VM_FLAGS_ANYWHERE)) { note("Steam left alone: no memory"); return 0; }
    uintptr_t back = find + sizeof prologue;
    memcpy((void *)tramp, prologue, sizeof prologue); memcpy(jmp + 6, &back, 8); memcpy((char *)tramp + sizeof prologue, jmp, sizeof jmp);
    if (vm_protect(mach_task_self(), tramp, vm_page_size, 0, VM_PROT_READ | VM_PROT_EXECUTE)) { vm_deallocate(mach_task_self(), tramp, vm_page_size); note("Steam left alone: no executable memory"); return 0; }
    orig_find_tool = (find_tool_fn)tramp; find_mapping = (find_mapping_fn)map; valid_platforms = (platforms_fn)plat; manager_vtable = vt;

    uint8_t entry[15]; uintptr_t to = (uintptr_t)find_tool; memcpy(jmp + 6, &to, 8); memcpy(entry, jmp, 14); entry[14] = 0x90;
    uintptr_t yes = (uintptr_t)enabled;
    const vm_prot_t rx = VM_PROT_READ | VM_PROT_EXECUTE;
    int first = write_mem(find, entry, sizeof entry, rx);
    int second = first == 1 ? write_mem(vt, &yes, sizeof yes, VM_PROT_READ) : 0;
    if (second != 1) {
        // Roll back even when a copy succeeded and its final protection change failed.
        int table_ok = !second || write_mem(vt, &getter, sizeof getter, VM_PROT_READ) == 1;
        int code_ok = !first || write_mem(find, prologue, sizeof prologue, rx) == 1;
        if (!table_ok || !code_ok) {
            note("rollback incomplete; quit Steam and restart without Arrack");
            return 0; // keep any still-referenced trampoline alive
        }
        orig_find_tool = NULL; find_mapping = NULL; valid_platforms = NULL; manager_vtable = 0;
        vm_deallocate(mach_task_self(), tramp, vm_page_size);
        note("Steam unchanged after a protection failure");
        return 0;
    }
    note("ready: enabled query at 0x%lx, tool lookup at 0x%lx", getter - slide, find - slide);
    return 1;
}

#ifdef ARRACK_TESTING
bool arrack_test_windows(uint32_t app, uint32_t os) { return use_windows_build(app, os); }
void *arrack_test_our_tool(void *mgr) { return our_tool(mgr); }
uintptr_t arrack_test_vtable(void) { return manager_vtable; }
#endif

static void image_added(const struct mach_header *mh, intptr_t slide) {
    static bool done; const char *path = NULL;
    if (done) return;
    for (uint32_t i = _dyld_image_count(); i-- > 0;) if (_dyld_get_image_header(i) == mh) { path = _dyld_get_image_name(i); break; }
    const char *base = path ? strrchr(path, '/') : NULL;
    if (!base || strcmp(base, "/steamclient.dylib")) return;
    done = true; arrack_patch((const void *)mh, slide);
}

// Steam makes Valve's app the handler for steam:// links on every start. With our app installed,
// keep the links there, so shortcuts open Steam with Arrack.
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
static OSStatus set_handler(CFStringRef scheme, CFStringRef bundle) {
    if (getenv("ARRACK_KEEP_LINKS") && scheme && (CFEqual(scheme, CFSTR("steam")) || CFEqual(scheme, CFSTR("steamlink")))) return noErr;
    return LSSetDefaultHandlerForURLScheme(scheme, bundle);
}
__attribute__((used, section("__DATA,__interpose"))) static const struct { const void *new, *old; } links[] = {
    {(const void *)set_handler, (const void *)LSSetDefaultHandlerForURLScheme}};
#pragma clang diagnostic pop

__attribute__((constructor)) static void start(void) {
    const char *me = getprogname();
    // Games and helpers inherit the environment. Only the client itself is changed.
    if (!me || (strcmp(me, "steam_osx") && !getenv("ARRACK_TEST"))) return;
    _dyld_register_func_for_add_image(image_added);
}
