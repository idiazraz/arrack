// sendlink [-g] PID steam://link: hands a link to a running Steam and brings it forward (-g: doesn't).
// "open -a" can't always find Steam's inner app, because its folder has no .app ending.
#import <Cocoa/Cocoa.h>
int main(int c, char **v) { @autoreleasepool {
    BOOL back = c > 1 && !strcmp(v[1], "-g"); if (back) { v++; c--; }
    if (c != 3) { fprintf(stderr, "usage: sendlink [-g] PID LINK\n"); return 2; }
    NSRunningApplication *app = [NSRunningApplication runningApplicationWithProcessIdentifier:atoi(v[1])];
    if (![app.bundleIdentifier isEqual:@"com.valvesoftware.steam"]) { fprintf(stderr, "sendlink: %s isn't Steam\n", v[1]); return 1; }
    NSAppleEventDescriptor *to = [NSAppleEventDescriptor descriptorWithProcessIdentifier:app.processIdentifier];
    NSAppleEventDescriptor *e = [NSAppleEventDescriptor appleEventWithEventClass:kInternetEventClass eventID:kAEGetURL
        targetDescriptor:to returnID:kAutoGenerateReturnID transactionID:kAnyTransactionID];
    [e setParamDescriptor:[NSAppleEventDescriptor descriptorWithString:@(v[2])] forKeyword:keyDirectObject];
    NSError *err = nil; [e sendEventWithOptions:NSAppleEventSendNoReply timeout:5 error:&err];
    if (err) { fprintf(stderr, "sendlink: %s\n", err.localizedDescription.UTF8String); return 1; }
    if (!back) [app activateWithOptions:0];
} return 0; }
