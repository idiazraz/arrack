// Checks the add-on against the installed steamclient.dylib in this process. Steam isn't touched.
//   addon-test steamclient.dylib
#include <dlfcn.h>
#include <mach-o/dyld.h>
#include <mach-o/loader.h>
#include <stdint.h>
#include <stdbool.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "../addon/finder.h"
extern int arrack_patch(const struct mach_header_64 *, intptr_t);
static int bad; static void ok(int c, const char *w) { printf("%s  %s\n", c ? "ok  " : "FAIL", w); bad += !c; }
int main(int c, char **v) {
    extern bool arrack_test_windows(uint32_t, uint32_t, bool);
    extern int arrack_test_mac64_ready(void);
    const uint32_t windows = 1, mac = 2, mgrr = 235460;
    ok(arrack_test_windows(mgrr, windows | mac, false), "obsolete 32-bit Mac port falls back to Windows");
    ok(arrack_test_windows(550, windows | mac, false), "Left 4 Dead 2 falls back to Windows when Mac build is obsolete");
    ok(!arrack_test_windows(mgrr, mac, false) && !arrack_test_windows(mgrr, 0, false) &&
       !arrack_test_windows(mgrr, UINT32_MAX, false), "require known Windows availability");
    ok(!arrack_test_windows(480, windows | mac, true), "usable 64-bit Mac games keep their native build");
    ok(arrack_test_windows(480, windows, false), "Windows-only fallback still works");
    extern void *arrack_test_our_tool(void *);
    uint8_t *tmgr = calloc(1, 0x1000), *tools = calloc(2, 0x140);
    *(uint8_t **)(tmgr + 0x320) = tools; *(int *)(tmgr + 0x330) = 2;
    *(const char **)(tools + 0x48) = "arrack";
    *(const char **)(tools + 0x140 + 0x48) = "arrack_proton";
    ok(arrack_test_our_tool(tmgr) == tools + 0x140, "prefers arrack_proton over legacy arrack");
    *(int *)(tmgr + 0x330) = 1;
    ok(arrack_test_our_tool(tmgr) == tools, "falls back to legacy arrack when arrack_proton is absent");
    free(tools); free(tmgr);
    FILE *vf = fopen("addon/tools/arrack/compatibilitytool.vdf", "r");
    char vbuf[512] = ""; if (vf) { fread(vbuf, 1, sizeof vbuf - 1, vf); fclose(vf); }
    ok(strstr(vbuf, "\"arrack_proton\"") != NULL, "compatibilitytool.vdf uses arrack_proton for Steam Cloud");
    void *lib = c > 1 ? dlopen(v[1], RTLD_NOW) : NULL; if (!lib) { puts(dlerror()); return 1; }
    const struct mach_header_64 *mh = NULL; intptr_t slide = 0;
    for (uint32_t i = 0; i < _dyld_image_count(); i++) if (strstr(_dyld_get_image_name(i), "/steamclient.dylib")) { mh = (void *)_dyld_get_image_header(i); slide = _dyld_get_image_vmaddr_slide(i); }
    ark_image im; ark_open(&im, mh, slide);
    uintptr_t find = ark_func_by_string(&im, "FindToolForTargetApp matched with itself - ignoring: %u %s");
    uint8_t before[15]; memcpy(before, (void *)find, 15);
    extern int arrack_fail_protect;
    for (int step = 1; step <= 4; step++) {
        arrack_fail_protect = step;
        ok(!arrack_patch(mh, slide) && !memcmp(before, (void *)find, sizeof before),
           "protection failure leaves original lookup intact");
    }
    // Successful revalidation also checks that the original enabled query was restored.
    ok(arrack_patch(mh, slide) == 1, "both changes applied");
    ok(arrack_test_mac64_ready(), "obsolete 32-bit Mac detector resolved against steamclient.dylib");
    ok(memcmp(before, (void *)find, 15) != 0, "tool lookup redirected");
    ok(arrack_patch(mh, slide) == 0, "a second attempt sees changed code and refuses");
    // The vtable address, as the add-on recorded it, comes from the exported test accessor.
    extern uintptr_t arrack_test_vtable(void); uintptr_t vt = arrack_test_vtable();
    uint8_t *mgr = calloc(1, 0x4000); *(uintptr_t *)mgr = vt;
    void *(*lookup)(void *, uint32_t) = (void *)find;
    ok(lookup(mgr, 480) == NULL, "Steam's own lookup still runs through the trampoline");
    ok(((uint64_t (*)(void *))*(uintptr_t *)vt)(mgr) == 1 && mgr[0x810] == 1, "enabled query says yes and sets the flag");
    uint8_t *other = calloc(1, 0x4000); uintptr_t fake[1]; *(uintptr_t *)other = (uintptr_t)fake;
    ok(((uint64_t (*)(void *))*(uintptr_t *)vt)(other) == 0 && !other[0x810], "other objects are left alone");
    // A different library must be refused.
    const struct mach_header_64 *self = (void *)_dyld_get_image_header(0);
    ok(arrack_patch(self, _dyld_get_image_vmaddr_slide(0)) == 0, "an unrelated library is refused");
    return bad != 0;
}
