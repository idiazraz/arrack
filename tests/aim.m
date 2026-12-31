// Moves the mouse for tests/aim.sh, only while the test's own window is in front.
#import <Cocoa/Cocoa.h>
#include <IOKit/hidsystem/IOHIDLib.h>
#include <IOKit/hidsystem/event_status_driver.h>
static CGPoint at(void) { CGEventRef e = CGEventCreate(NULL); CGPoint p = CGEventGetLocation(e); CFRelease(e); return p; }
static void guard(void) {
    CGPoint p = at(); BOOL ours = NO; NSArray *all = CFBridgingRelease(CGWindowListCopyWindowInfo(kCGWindowListOptionOnScreenOnly | kCGWindowListExcludeDesktopElements, kCGNullWindowID));
    for (NSDictionary *w in all) {
        CGRect r; CGRectMakeWithDictionaryRepresentation((CFDictionaryRef)w[(id)kCGWindowBounds], &r);
        if (!CGRectContainsPoint(r, p) || [w[(id)kCGWindowAlpha] doubleValue] == 0) continue;
        NSString *n = w[(id)kCGWindowOwnerName]; if ([n isEqual:@"Window Server"] || [n isEqual:@"Dock"]) continue;
        ours = [n.lowercaseString containsString:@"wine"] || [n.lowercaseString containsString:@"aim"]; if (!ours) fprintf(stderr, "stopped: %s is in front\n", n.UTF8String); break;
    }
    if (!ours) exit(3);
}
static void post(CGEventRef e) { CGEventPost(kCGHIDEventTap, e); CFRelease(e); }
static void click(CGMouseButton b) {
    CGEventType d = b == kCGMouseButtonLeft ? kCGEventLeftMouseDown : kCGEventOtherMouseDown, u = b == kCGMouseButtonLeft ? kCGEventLeftMouseUp : kCGEventOtherMouseUp;
    post(CGEventCreateMouseEvent(NULL, d, at(), b)); usleep(8000); post(CGEventCreateMouseEvent(NULL, u, at(), b)); usleep(8000);
}
static void move(int dx, int dy, int n, int us) {
    for (int i = 0; i < n; i++) {
        CGPoint p = at(); p.x += dx; p.y += dy; CGEventRef e = CGEventCreateMouseEvent(NULL, kCGEventMouseMoved, p, 0);
        CGEventSetIntegerValueField(e, kCGMouseEventDeltaX, dx); CGEventSetIntegerValueField(e, kCGMouseEventDeltaY, dy); post(e); usleep(us);
    }
}
// Like a real mouse: macOS works out the position, so the limits of a window count.
static void push(int dx, int dy, int n) {
    static io_connect_t c; if (!c && IOServiceOpen(IOServiceGetMatchingService(0, IOServiceMatching(kIOHIDSystemClass)), mach_task_self(), kIOHIDParamConnectType, &c)) exit(4);
    for (int i = 0; i < n; i++) { NXEventData d = {0}; d.mouseMove.dx = dx; d.mouseMove.dy = dy; IOHIDPostEvent(c, NX_MOUSEMOVED, (IOGPoint){0, 0}, &d, kNXEventDataVersion, 0, kIOHIDSetRelativeCursorPosition); usleep(4000); }
}
int main(int argc, char **argv) { @autoreleasepool {
    if (argc > 2 && !strcmp(argv[1], "edge")) {
        int n = atoi(argv[2]); guard(); click(kCGMouseButtonLeft); usleep(500000); click(kCGMouseButtonCenter); usleep(300000);
        push(9, 7, n); usleep(200000); push(-9, -7, 2 * n); usleep(200000); click(kCGMouseButtonCenter); return 0;
    }
    guard(); click(kCGMouseButtonCenter);
    static const int s[7][4] = {{-3, 0, 150, 7000}, {3, 0, 150, 7000}, {0, -3, 150, 7000}, {0, 3, 150, 7000}, {0}, {-1, 0, 100, 12000}, {1, 0, 100, 12000}};
    for (int i = 0; i < 7; i++) {
        guard(); usleep(200000); /* the position is asked again after a pause */
        if (i == 4) for (int k = 0; k < 20; k++) { click(kCGMouseButtonLeft); post(CGEventCreateScrollWheelEvent(NULL, kCGScrollEventUnitLine, 1, k & 1 ? 1 : -1)); usleep(15000); }
        else move(s[i][0], s[i][1], s[i][2], s[i][3]);
        usleep(250000); guard(); click(kCGMouseButtonCenter);
    }
    return 0;
} }
