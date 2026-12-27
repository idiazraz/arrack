// Run with the add-on inserted: tries to retake steam:// links as Steam does, which must change nothing.
#import <Cocoa/Cocoa.h>
static NSString *now(void) { return [NSWorkspace.sharedWorkspace URLForApplicationToOpenURL:[NSURL URLWithString:@"steam://x"]].path; }
int main(void) { @autoreleasepool {
    NSString *before = now(); LSSetDefaultHandlerForURLScheme(CFSTR("steam"), CFSTR("com.valvesoftware.steam")); sleep(1);
    int ok = before && [now() isEqualToString:before] && ![before isEqualToString:@"/Applications/Steam.app"];
    printf("%s  steam:// links stay with %s\n", ok ? "ok  " : "FAIL", now().lastPathComponent.UTF8String); return !ok;
} }
