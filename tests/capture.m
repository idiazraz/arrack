// Test helper: saves this process's own Wine window to $ARRACK_CAPTURE, 1 s after its
// Metal view appears.
#import <Cocoa/Cocoa.h>
#include <dlfcn.h>
static NSWindow *metal_window(void) {
    for (NSWindow *w in NSApp.windows)
        if (w.visible) for (NSView *v in w.contentView.subviews)
            if ([v.className isEqual:@"WineMetalView"]) return w;
    return nil;
}
static void after(double s, dispatch_block_t b) {
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(s * NSEC_PER_SEC)), dispatch_get_main_queue(), b);
}
static void poll(void) {
    if (!metal_window()) { after(.2, ^{ poll(); }); return; }
    after(1, ^{
        CGImageRef (*grab)(CGRect, uint32_t, uint32_t, uint32_t) = dlsym(RTLD_DEFAULT, "CGWindowListCreateImage");
        NSWindow *w = metal_window();
        CGImageRef i = grab && w ? grab(CGRectNull, 8 /* only this window */, (uint32_t)w.windowNumber, 1) : NULL;
        if (!i) { fprintf(stderr, "capture: no image\n"); return; }
        NSBitmapImageRep *r = [[NSBitmapImageRep alloc] initWithCGImage:i];
        [[r representationUsingType:NSBitmapImageFileTypePNG properties:@{}] writeToFile:@(getenv("ARRACK_CAPTURE")) atomically:YES];
        NSColor *c = [r colorAtX:r.pixelsWide / 2 y:r.pixelsHigh / 2], *e = [r colorAtX:4 y:4];
        fprintf(stderr, "capture: %ldx%ld centre %.2f,%.2f,%.2f corner %.2f,%.2f,%.2f\n", (long)r.pixelsWide, (long)r.pixelsHigh,
                c.redComponent, c.greenComponent, c.blueComponent, e.redComponent, e.greenComponent, e.blueComponent);
    });
}
__attribute__((constructor)) static void start(void) { if (getenv("ARRACK_CAPTURE")) after(.2, ^{ poll(); }); }
