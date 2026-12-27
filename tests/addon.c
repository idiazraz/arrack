// Checks the add-on against the installed steamclient.dylib in this process. Steam isn't touched.
//   addon-test steamclient.dylib
#include <dlfcn.h>
#include <mach-o/dyld.h>
#include <mach-o/loader.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "../addon/finder.h"
extern int arrack_patch(const struct mach_header_64 *, intptr_t);
static int bad; static void ok(int c, const char *w) { printf("%s  %s\n", c ? "ok  " : "FAIL", w); bad += !c; }
int main(int c, char **v) {
    void *lib = c > 1 ? dlopen(v[1], RTLD_NOW) : NULL; if (!lib) { puts(dlerror()); return 1; }
    const struct mach_header_64 *mh = NULL; intptr_t slide = 0;
    for (uint32_t i = 0; i < _dyld_image_count(); i++) if (strstr(_dyld_get_image_name(i), "/steamclient.dylib")) { mh = (void *)_dyld_get_image_header(i); slide = _dyld_get_image_vmaddr_slide(i); }
    ark_image im; ark_open(&im, mh, slide);
    uintptr_t find = ark_func_by_string(&im, "FindToolForTargetApp matched with itself - ignoring: %u %s");
    uint8_t before[15]; memcpy(before, (void *)find, 15);
    ok(arrack_patch(mh, slide) == 1, "both changes applied");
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
