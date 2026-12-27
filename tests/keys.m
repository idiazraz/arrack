// Sends made-up key presses through AppKit and checks which ones the Alt+Tab switch takes. Never comes to the front.
#import <Cocoa/Cocoa.h>
#include <Carbon/Carbon.h>
void arrack_watch_keys(void); extern void (*arrack_switch_away)(void); NSRunningApplication *arrack_previous_app(void); NSEvent *arrack_filter_key(NSEvent *);
static int switched, keys, released, bad;
static void fake(void) { switched++; }
@interface W : NSWindow @end
@implementation W
- (void)keyDown:(NSEvent *)e { (void)e; keys++; }
- (void)flagsChanged:(NSEvent *)e { if (!(e.modifierFlags & NSEventModifierFlagOption)) released++; }
@end
static void check(const char *name, W *w, NSEventModifierFlags f, unsigned short code, BOOL repeat, int s, int k, int r) {
    switched = keys = released = 0;
    NSEvent *e = [NSEvent keyEventWithType:NSEventTypeKeyDown location:NSZeroPoint modifierFlags:f timestamp:0 windowNumber:w.windowNumber
        context:nil characters:@"\t" charactersIgnoringModifiers:@"\t" isARepeat:repeat keyCode:code];
    // AppKit only delivers ordinary keys to a focused window, which this test must not have: ask the filter about those
    if (k) keys = arrack_filter_key(e) == e; else [NSApp sendEvent:e];
    [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.05]];
    BOOL ok = switched == s && keys == k && released == r; bad |= !ok;
    printf("%s %s: switched %d, reached the game %d, Alt released %d\n", ok ? "ok  " : "FAIL", name, switched, keys, released);
}
int main(void) { @autoreleasepool {
    [NSApplication sharedApplication]; [NSApp setActivationPolicy:NSApplicationActivationPolicyProhibited];
    W *w = [[W alloc] initWithContentRect:NSMakeRect(0, 0, 9, 9) styleMask:0 backing:NSBackingStoreBuffered defer:NO];
    arrack_switch_away = fake; arrack_watch_keys(); arrack_watch_keys();
    check("Alt+Tab", w, NSEventModifierFlagOption, kVK_Tab, NO, 1, 0, 1);
    check("Alt+Tab held down", w, NSEventModifierFlagOption, kVK_Tab, YES, 0, 0, 0);
    check("Alt+Shift+Tab", w, NSEventModifierFlagOption | NSEventModifierFlagShift, kVK_Tab, NO, 1, 0, 1);
    check("Tab", w, 0, kVK_Tab, NO, 0, 1, 0);
    check("Alt+W", w, NSEventModifierFlagOption, kVK_ANSI_W, NO, 0, 1, 0);
    check("Ctrl+Alt+Tab", w, NSEventModifierFlagOption | NSEventModifierFlagControl, kVK_Tab, NO, 0, 1, 0);
    NSRunningApplication *a = arrack_previous_app(); bad |= !a;
    printf("%s would switch to %s\n", a ? "ok  " : "FAIL", a.localizedName.UTF8String); return bad;
} }
