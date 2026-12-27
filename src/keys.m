// Alt+Tab in a game switches to the app that was in front before it, as on Windows. macOS only knows Command-Tab,
// and Wine passes Alt+Tab to the game, where nothing answers it. ARRACK_ALT_TAB=0 turns this off.
// Part of winbridge.dylib.
#import <Cocoa/Cocoa.h>
#include <Carbon/Carbon.h>

// The frontmost other app with a normal window on screen. Skips the game's own helper processes.
NSRunningApplication *arrack_previous_app(void) {
    NSRunningApplication *me = NSRunningApplication.currentApplication, *found = nil;
    NSArray *windows = [(id)CGWindowListCopyWindowInfo(kCGWindowListOptionOnScreenOnly | kCGWindowListExcludeDesktopElements, kCGNullWindowID) autorelease];
    for (NSDictionary *w in windows) { // front to back
        if ([w[(id)kCGWindowLayer] intValue]) continue;
        NSRunningApplication *a = [NSRunningApplication runningApplicationWithProcessIdentifier:[w[(id)kCGWindowOwnerPID] intValue]];
        if (!a || a.activationPolicy != NSApplicationActivationPolicyRegular || [a isEqual:me]) continue;
        if (me.executableURL && [a.executableURL isEqual:me.executableURL]) continue;
        found = a; break;
    }
    return found ?: [NSRunningApplication runningApplicationsWithBundleIdentifier:@"com.apple.finder"].firstObject;
}

static void switch_away(void) {
    NSRunningApplication *a = arrack_previous_app();
    if (@available(macOS 14.0, *)) [NSApp yieldActivationToApplication:a];
    if (![a activateWithOptions:0]) [NSApp hide:nil];
}
void (*arrack_switch_away)(void) = switch_away; // the test replaces it

// Returns nil for a key press that is used up here.
NSEvent *arrack_filter_key(NSEvent *e) {
    NSEventModifierFlags f = e.modifierFlags;
    if (e.type != NSEventTypeKeyDown || e.keyCode != kVK_Tab || !(f & NSEventModifierFlagOption) ||
        (f & (NSEventModifierFlagCommand | NSEventModifierFlagControl))) return e;
    if (e.isARepeat) return nil;
    // The game won't see Alt being released once another app is in front, so release it now.
    NSEvent *up = [NSEvent keyEventWithType:NSEventTypeFlagsChanged location:e.locationInWindow modifierFlags:0 timestamp:e.timestamp
        windowNumber:e.windowNumber context:nil characters:@"" charactersIgnoringModifiers:@"" isARepeat:NO keyCode:kVK_Option];
    [e.window flagsChanged:up];
    dispatch_async(dispatch_get_main_queue(), ^{ arrack_switch_away(); });
    return nil;
}

void arrack_watch_keys(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        const char *off = getenv("ARRACK_ALT_TAB");
        if (off && !strcmp(off, "0")) return;
        [NSEvent addLocalMonitorForEventsMatchingMask:NSEventMaskKeyDown handler:^(NSEvent *e) { return arrack_filter_key(e); }];
    });
}
