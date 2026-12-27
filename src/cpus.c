// Shows Windows programs fewer CPU cores: ARRACK_CPUS=8. Games size their thread pools by the core
// count, and with many cores the threads can spend more time waking each other than working.
// Linked into winbridge.dylib, which is inserted into Wine.
#include <errno.h>
#include <stdlib.h>
#include <string.h>
#include <sys/sysctl.h>
#include <unistd.h>

static long limit(void) {
    static long n = -1;
    if (n < 0) { const char *s = getenv("ARRACK_CPUS"); long v = s ? atol(s) : 0, real = sysconf(_SC_NPROCESSORS_ONLN); n = v > 0 && v < real ? v : 0; }
    return n;
}
static long my_sysconf(int name) {
    long n = name == _SC_NPROCESSORS_ONLN || name == _SC_NPROCESSORS_CONF ? limit() : 0;
    return n ? n : sysconf(name);
}
static int my_sysctlbyname(const char *name, void *old, size_t *len, void *new, size_t newlen) {
    long n = name && old && len && !new ? limit() : 0;
    // One thread per core, so games that count cores and games that count threads agree.
    if (n && !strcmp(name, "hw.physicalcpu") && *len >= sizeof(int)) { *(int *)old = (int)n; *len = sizeof(int); return 0; }
    // Describes the real chip. Wine has a fallback that matches the limit.
    if (n && !strcmp(name, "hw.cacheconfig")) { errno = ENOENT; return -1; }
    return sysctlbyname(name, old, len, new, newlen);
}
__attribute__((used, section("__DATA,__interpose"))) static const struct { const void *new, *old; } swaps[] = {
    {(const void *)my_sysconf, (const void *)sysconf}, {(const void *)my_sysctlbyname, (const void *)sysctlbyname}};
