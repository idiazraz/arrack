// Stub the final setter and TCC check so these tests never open a device or prompt.
#include <AudioUnit/AudioUnit.h>
#include <assert.h>
static long fake_auth = 3;
static long arrack_test_mic_auth(void) { return fake_auth; }
static OSStatus accept(AudioUnit a, AudioUnitPropertyID p, AudioUnitScope sc,
                       AudioUnitElement e, const void *d, UInt32 n) {
    (void)a; (void)p; (void)sc; (void)e; (void)d; (void)n;
    return noErr;
}
#define ARRACK_AUDIO_TEST
#define AudioUnitSetProperty accept
#include "../src/audio.c"
static OSStatus enable(AudioUnitScope scope, UInt32 bus, UInt32 value) {
    return my_unit_set(NULL, kAudioOutputUnitProperty_EnableIO, scope, bus, &value, sizeof value);
}
static void check_playback_allowed(void) {
    assert(!enable(kAudioUnitScope_Input, 1, 0));
    assert(!enable(kAudioUnitScope_Output, 0, 1));
    assert(!enable(kAudioUnitScope_Input, 0, 1));
}
int main(void) {
    // Auto mode (default)
    unsetenv("ARRACK_DISABLE_MIC"); start();
    fake_auth = 3; assert(!enable(kAudioUnitScope_Input, 1, 1)); check_playback_allowed();
    fake_auth = 0; assert(enable(kAudioUnitScope_Input, 1, 1) == kAudioUnitErr_CannotDoInCurrentContext); check_playback_allowed();
    fake_auth = 1; assert(enable(kAudioUnitScope_Input, 1, 1) == kAudioUnitErr_CannotDoInCurrentContext); check_playback_allowed();
    fake_auth = 2; assert(enable(kAudioUnitScope_Input, 1, 1) == kAudioUnitErr_CannotDoInCurrentContext); check_playback_allowed();
    fake_auth = -1; assert(!enable(kAudioUnitScope_Input, 1, 1)); check_playback_allowed();
    // Explicit disable
    setenv("ARRACK_DISABLE_MIC", "1", 1); start();
    fake_auth = 3; assert(enable(kAudioUnitScope_Input, 1, 1) == kAudioUnitErr_CannotDoInCurrentContext); check_playback_allowed();
    // Explicit allow (prompt allowed)
    setenv("ARRACK_DISABLE_MIC", "0", 1); start();
    fake_auth = 0; assert(!enable(kAudioUnitScope_Input, 1, 1)); check_playback_allowed();
    fake_auth = 2; assert(!enable(kAudioUnitScope_Input, 1, 1)); check_playback_allowed();
    puts("ok    microphone auto-guard and opt-in/out leave playback alone");
}
