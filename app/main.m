// "Arrack": opens Steam with Arrack on, and takes steam:// links so game shortcuts do too.
//   --make-default      handle steam:// links     --restore-default   give them back to Steam
#import <Cocoa/Cocoa.h>
static NSString *const SteamID = @"com.valvesoftware.steam";

static int setHandler(NSString *bundle) {
    int bad = 0;
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
    for (NSString *s in @[@"steam", @"steamlink"]) bad |= LSSetDefaultHandlerForURLScheme((__bridge CFStringRef)s, (__bridge CFStringRef)bundle) != 0;
#pragma clang diagnostic pop
    return bad;
}

@interface Opener : NSObject <NSApplicationDelegate>
@property NSString *link;
@end
@implementation Opener
- (void)applicationWillFinishLaunching:(NSNotification *)n {
    [NSAppleEventManager.sharedAppleEventManager setEventHandler:self andSelector:@selector(url:reply:) forEventClass:kInternetEventClass andEventID:kAEGetURL];
}
- (void)url:(NSAppleEventDescriptor *)e reply:(NSAppleEventDescriptor *)r { self.link = [e paramDescriptorForKeyword:keyDirectObject].stringValue; }
- (int)run:(NSArray *)args output:(NSString **)out {
    NSTask *t = [NSTask new]; NSPipe *p = [NSPipe pipe];
    t.executableURL = [NSURL fileURLWithPath:[[NSBundle.mainBundle objectForInfoDictionaryKey:@"ArrackRoot"] stringByAppendingPathComponent:@"bin/arrack-steam"]];
    t.arguments = args; t.standardError = p; t.standardOutput = NSFileHandle.fileHandleWithNullDevice;
    NSError *err; if (![t launchAndReturnError:&err]) { *out = err.localizedDescription; return 1; }
    [t waitUntilExit];
    // Steam may keep the pipe open, so only read when the script failed.
    *out = t.terminationStatus ? [[NSString alloc] initWithData:p.fileHandleForReading.availableData encoding:NSUTF8StringEncoding] : @"";
    return t.terminationStatus;
}
- (void)applicationDidFinishLaunching:(NSNotification *)n {
    // A link arrives just after launch.
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC / 5), dispatch_get_main_queue(), ^{ [self open]; });
}
- (void)open {
    NSString *out; NSArray *args = [self.link hasPrefix:@"steam"] ? @[@"--open", self.link] : @[@"--open"];
    int rc = [self run:args output:&out];
    if (rc == 3) {
        NSAlert *a = [NSAlert new]; a.messageText = @"Steam is open without Arrack";
        a.informativeText = @"Restart Steam with Arrack? Close any running games first.";
        [a addButtonWithTitle:@"Restart Steam"]; [a addButtonWithTitle:@"Cancel"]; [NSApp activateIgnoringOtherApps:YES];
        rc = [a runModal] == NSAlertFirstButtonReturn ? [self run:[@[@"--restart"] arrayByAddingObjectsFromArray:args] output:&out] : 0;
    }
    if (rc) { NSAlert *a = [NSAlert new]; a.messageText = @"Steam couldn't be opened with Arrack"; a.informativeText = out ?: @""; [NSApp activateIgnoringOtherApps:YES]; [a runModal]; }
    [NSApp terminate:nil];
}
@end
int main(int argc, char **argv) { @autoreleasepool {
    if (argc > 1 && !strcmp(argv[1], "--make-default")) return setHandler(NSBundle.mainBundle.bundleIdentifier);
    if (argc > 1 && !strcmp(argv[1], "--restore-default")) return setHandler(SteamID);
    static Opener *o; o = [Opener new]; NSApplication.sharedApplication.delegate = o; [NSApp run];
} return 0; }
