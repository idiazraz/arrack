// Frame log: with ARRACK_FPS_LOG=FILE, appends "time fps slowest-frame-ms sound-gaps" once a second.
// DXMT asks its Metal layer for one drawable per frame, so that is what is counted. AccelVK doesn't use
// Metal and calls arrack_count_frame itself.
// ARRACK_FPS_CAP=N holds the game to N frames a second. DXMT's own limit rounds to the screen's refresh:
// 120 became 90 on a 180 Hz screen.
// ARRACK_GPU_LOG=1 prints which passes failed after a GPU reset (DXMT_LABEL_PASSES=1 names them).
// Part of winbridge.dylib.
#import <Foundation/Foundation.h>
#import <Metal/Metal.h>
#import <QuartzCore/QuartzCore.h>
#include <objc/runtime.h>
#include <fcntl.h>
#include <mach/mach_time.h>
#include <os/lock.h>
#include <time.h>

unsigned arrack_sound_gaps(void);
static id (*real_next)(id, SEL);
static int out = -1;
static uint64_t gap; // shortest time between frames, ns
static os_unfair_lock lock = OS_UNFAIR_LOCK_INIT;

static void hold_back(void) {
    static uint64_t due;
    static mach_timebase_info_data_t tb;
    if (!tb.denom) mach_timebase_info(&tb);
    os_unfair_lock_lock(&lock);
    uint64_t now = clock_gettime_nsec_np(CLOCK_UPTIME_RAW), at = due > now ? due : now;
    due = at + gap; // after a slow frame, carry on from now instead of rushing to catch up
    os_unfair_lock_unlock(&lock);
    if (at > now) mach_wait_until(at * tb.denom / tb.numer);
}

static id (*real_buffer)(id, SEL);
static bool gpu_log;

static void report(id<MTLCommandBuffer> b) {
    if (!b.error) return;
    static _Atomic unsigned reports;
    if (reports++ >= 6) return;
    NSMutableString *s = [NSMutableString stringWithFormat:@"arrack: GPU error %ld, passes that did not finish:", (long)b.error.code];
    unsigned index = 0, done = 0;
    for (id<MTLCommandBufferEncoderInfo> e in b.error.userInfo[MTLCommandBufferEncoderInfoErrorKey]) {
        static NSString *const names[] = {@"unknown", @"completed", @"affected", @"pending", @"FAULTED"};
        NSInteger st = e.errorState;
        if (st == MTLCommandEncoderErrorStateCompleted) done++;
        else [s appendFormat:@"\narrack:   #%u %@ %@", index, st >= 0 && st < 5 ? names[st] : @"?", e.label];
        index++;
    }
    [s appendFormat:@"\narrack:   %u of %u passes completed\n", done, index];
    fputs(s.UTF8String, stderr);
}

static id reporting_buffer(id self, SEL sel) {
    static _Thread_local bool inside; // commandBufferWithDescriptor: calls commandBuffer itself
    if (inside) return real_buffer(self, sel);
    inside = true;
    MTLCommandBufferDescriptor *d = [MTLCommandBufferDescriptor new];
    d.errorOptions = MTLCommandBufferErrorOptionEncoderExecutionStatus;
    id<MTLCommandBuffer> b = [self commandBufferWithDescriptor:d];
    [d release];
    inside = false;
    if (!b) return real_buffer(self, sel);
    [b addCompletedHandler:^(id<MTLCommandBuffer> done) { report(done); }];
    return b;
}

static void watch_gpu(CAMetalLayer *layer) {
    id<MTLCommandQueue> q = [layer.device newCommandQueue];
    Method m = q ? class_getInstanceMethod([q class], @selector(commandBuffer)) : NULL;
    if (m) {
        real_buffer = (id (*)(id, SEL))method_getImplementation(m);
        method_setImplementation(m, (IMP)reporting_buffer);
        fputs("arrack: watching for GPU errors\n", stderr);
    }
    [q release];
}

__attribute__((visibility("default"))) void arrack_count_frame(void) {
    if (out < 0) return;
    static uint64_t first, last, slowest; static unsigned frames;
    uint64_t now = clock_gettime_nsec_np(CLOCK_UPTIME_RAW);
    char line[96]; int len = 0;
    os_unfair_lock_lock(&lock);
    if (last && now - last > slowest) slowest = now - last;
    last = now; frames++;
    if (!first) { first = now; frames = 0; slowest = 0; }
    else if (now - first >= 1000000000ull) {
        len = snprintf(line, sizeof line, "%ld %.1f %.1f %u\n", (long)time(NULL), frames * 1e9 / (now - first), slowest / 1e6, arrack_sound_gaps());
        first = now; frames = 0; slowest = 0;
    }
    os_unfair_lock_unlock(&lock);
    if (len > 0) (void)!write(out, line, len);
}

static id counted_next(id self, SEL sel) {
    static dispatch_once_t once;
    if (gpu_log) dispatch_once(&once, ^{ watch_gpu(self); });
    if (gap) hold_back();
    id d = real_next(self, sel);
    if (d) arrack_count_frame();
    return d;
}

__attribute__((constructor)) static void start(void) {
    const char *path = getenv("ARRACK_FPS_LOG"), *cap = getenv("ARRACK_FPS_CAP");
    gpu_log = getenv("ARRACK_GPU_LOG") && atoi(getenv("ARRACK_GPU_LOG"));
    if (cap && atof(cap) >= 10) gap = 1e9 / atof(cap);
    if (path && *path) out = open(path, O_WRONLY | O_CREAT | O_APPEND | O_CLOEXEC, 0644);
    if (!gap && out < 0 && !gpu_log) return;
    Method m = class_getInstanceMethod(CAMetalLayer.class, @selector(nextDrawable));
    real_next = (id (*)(id, SEL))method_getImplementation(m);
    method_setImplementation(m, (IMP)counted_next);
}
