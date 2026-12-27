// Checks whether this Mac can run Arrack. Exit status 0 means the hardware is usable.
#import <Foundation/Foundation.h>
#import <Metal/Metal.h>
#include <sys/sysctl.h>

static int sysctl_int(const char *name) {
    int v = 0; size_t n = sizeof v;
    return sysctlbyname(name, &v, &n, NULL, 0) ? 0 : v;
}
static int failures;
static void check(BOOL ok, NSString *what, NSString *detail) {
    printf("%s  %s: %s\n", ok ? "ok  " : "FAIL", what.UTF8String, detail.UTF8String);
    if (!ok) failures++;
}
int main(void) { @autoreleasepool {
#if defined(__x86_64__)
    BOOL native = !sysctl_int("sysctl.proc_translated");
#else
    BOOL native = NO;
#endif
    check(native, @"CPU", native ? @"native x86_64" : @"not native x86_64, use NotProton instead");
    check(sysctl_int("hw.optional.avx2_0"), @"AVX2", @"used by many newer games");
    NSOperatingSystemVersion v = NSProcessInfo.processInfo.operatingSystemVersion;
    check(v.majorVersion >= 15, @"macOS", [NSString stringWithFormat:@"%ld.%ld (15 or later needed)",
          (long)v.majorVersion, (long)v.minorVersion]);
    BOOL usable = NO;
    for (id<MTLDevice> d in MTLCopyAllDevices()) {
        BOOL m3 = [d supportsFamily:MTLGPUFamilyMetal3];
        printf("      GPU %s: Metal3=%d Mac2=%d argbuf-tier=%lu BC=%d memory=%lluMB\n", d.name.UTF8String, m3,
               [d supportsFamily:MTLGPUFamilyMac2], (unsigned long)d.argumentBuffersSupport + 1,
               d.supportsBCTextureCompression, d.recommendedMaxWorkingSetSize >> 20);
        usable |= m3 && d.supportsBCTextureCompression;
    }
    check(usable, @"GPU", usable ? @"Metal 3 with BC textures" : @"no usable GPU");
    return failures ? 1 : 0;
} }
