// Lets DXMT draw into windows owned by an unmodified upstream Wine.
//
// DXMT looks up "macdrv_functions", which upstream winemac.so doesn't export. This dylib is
// inserted into Wine and supplies the table by finding Wine's Cocoa window for an HWND and
// calling the Metal view method Wine's own content view has.
#import <Cocoa/Cocoa.h>
#import <Metal/Metal.h>
#import <QuartzCore/QuartzCore.h>
#include <dlfcn.h>

typedef void *HWND;
struct win_data { HWND hwnd; void *cocoa_window, *cocoa_view, *client_cocoa_view; };

@interface NSObject (WineMac)
- (void *)hwnd;
- (NSView *)newMetalViewWithDevice:(id<MTLDevice>)device;
@end

void arrack_watch_keys(void);

static void on_main(dispatch_block_t b) {
    if (NSThread.isMainThread) b(); else dispatch_sync(dispatch_get_main_queue(), b);
}

// Handles are 32 bits wide and may be sign-extended.
static NSWindow *find_window(HWND hwnd) {
    __block NSWindow *found = nil;
    on_main(^{
        for (NSWindow *w in NSApp.windows)
            if ([w respondsToSelector:@selector(hwnd)] && (uint32_t)(uintptr_t)w.hwnd == (uint32_t)(uintptr_t)hwnd) { found = [w retain]; break; }
    });
    return [found autorelease];
}

static struct win_data *get_win_data(HWND hwnd) {
    struct win_data *d = calloc(1, sizeof *d);   // DXMT dereferences this without a NULL check
    @autoreleasepool {
        NSWindow *w = find_window(hwnd);
        if (!w) {   // only top-level windows have a Cocoa window
            HWND (*ancestor)(HWND, unsigned) = dlsym(RTLD_DEFAULT, "NtUserGetAncestor");
            if (ancestor) w = find_window(ancestor(hwnd, 2 /* GA_ROOT */));
        }
        d->hwnd = hwnd;
        d->cocoa_window = w;
        on_main(^{ d->cocoa_view = d->client_cocoa_view = [w.contentView retain]; });
        if (!w) fprintf(stderr, "arrack: no Cocoa window for hwnd %p\n", hwnd);
    }
    return d;
}
static void release_win_data(struct win_data *d) {
    if (!d) return;
    NSView *v = d->client_cocoa_view;
    if (v) on_main(^{ [v release]; });
    free(d);
}
static void *create_view(void *content, void *device) {
    __block NSView *v = nil;
    on_main(^{
        arrack_watch_keys();
        NSView *c = content;
        if (![c respondsToSelector:@selector(newMetalViewWithDevice:)]) return;
        // Wine returns an owned view the first time and the same view, unowned, after that.
        NSUInteger before = c.subviews.count;
        v = [c newMetalViewWithDevice:device];
        if (c.subviews.count == before) [v retain];
    });
    return v;
}
static void *get_layer(void *view) {
    __block CALayer *l = nil;
    on_main(^{ l = ((NSView *)view).layer; });
    return l;
}
static void release_view(void *view) {
    on_main(^{ [(NSView *)view removeFromSuperview]; [(NSView *)view release]; });
}
static HWND get_cocoa_window(HWND hwnd, int on_screen) { (void)on_screen; return find_window(hwnd); }
static void *create_device(void) { return MTLCreateSystemDefaultDevice(); }
static void release_device(void *d) { [(id)d release]; }
static void init_displays(int force) { (void)force; }

// Layout from DXMT's winemetal_unix.c.
__attribute__((visibility("default"))) struct {
    void (*init_display_devices)(int);
    struct win_data *(*get_win_data)(HWND);
    void (*release_win_data)(struct win_data *);
    void *(*get_cocoa_window)(HWND, int);
    void *(*create_metal_device)(void);
    void (*release_metal_device)(void *);
    void *(*view_create_metal_view)(void *, void *);
    void *(*view_get_metal_layer)(void *);
    void (*view_release_metal_view)(void *);
    void (*on_main_thread)(dispatch_block_t);
} macdrv_functions = { init_displays, get_win_data, release_win_data, get_cocoa_window, create_device,
    release_device, create_view, get_layer, release_view, on_main };
