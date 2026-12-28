// Verify dyld routed the call to our add-on before attempting it. Never change a real default.
#import <Cocoa/Cocoa.h>
#include <dlfcn.h>
int main(void) {
    Dl_info info;
    if (!getenv("ARRACK_KEEP_LINKS") || !dladdr((void *)LSSetDefaultHandlerForURLScheme, &info) ||
        !strstr(info.dli_fname, "/arrack-addon.dylib")) {
        puts("FAIL  link handler not interposed");
        return 1;
    }
    if (LSSetDefaultHandlerForURLScheme(CFSTR("steam"), NULL) ||
        LSSetDefaultHandlerForURLScheme(CFSTR("steamlink"), NULL)) return 1;
    puts("ok    both Steam link schemes intercepted");
    return 0;
}
