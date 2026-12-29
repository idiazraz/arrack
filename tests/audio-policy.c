// Stub the final setter and TCC check so these tests never open a device or prompt.
#include <AudioUnit/AudioUnit.h>
#include <CoreAudio/CoreAudio.h>
#include <assert.h>
static long fake_auth = 3;
static long arrack_test_mic_auth(void) { return fake_auth; }
// Two stand-in sound streams and a stand-in "chosen output" setting.
struct fake { AudioDeviceID dev; UInt32 running, ready, input; } fakes[2];
static AudioDeviceID fake_chosen = 10, broken;
static void (^changed)(UInt32, const AudioObjectPropertyAddress *);
static OSStatus accept(AudioUnit a, AudioUnitPropertyID p, AudioUnitScope sc,
                       AudioUnitElement e, const void *d, UInt32 n) {
    (void)sc; (void)e; (void)n;
    if (a && p == kAudioOutputUnitProperty_CurrentDevice) {
        struct fake *f = (void *)a;
        assert(!f->running && !f->ready); // must be stopped before it moves
        if (*(const AudioDeviceID *)d == broken) return -1;
        f->dev = *(const AudioDeviceID *)d;
    }
    return noErr;
}
static OSStatus get(AudioUnit a, AudioUnitPropertyID p, AudioUnitScope sc, AudioUnitElement e, void *d, UInt32 *n) {
    (void)sc; (void)e; (void)n; struct fake *f = (void *)a;
    *(UInt32 *)d = p == kAudioOutputUnitProperty_IsRunning ? f->running : f->input; return noErr;
}
static OSStatus unit_start(AudioUnit a) { struct fake *f = (void *)a; assert(f->ready); f->running = 1; return noErr; }
static OSStatus unit_stop(AudioUnit a) { ((struct fake *)a)->running = 0; return noErr; }
static OSStatus unit_init(AudioUnit a) { ((struct fake *)a)->ready = 1; return noErr; }
static OSStatus unit_uninit(AudioUnit a) { ((struct fake *)a)->ready = 0; return noErr; }
static OSStatus dispose(AudioComponentInstance a) { (void)a; return noErr; }
static OSStatus object_get(AudioObjectID o, const AudioObjectPropertyAddress *a, UInt32 qn, const void *q, UInt32 *n, void *d) {
    (void)o; (void)qn; (void)q; (void)n; assert(a->mSelector == kAudioHardwarePropertyDefaultOutputDevice);
    *(AudioDeviceID *)d = fake_chosen; return noErr;
}
static OSStatus listen(AudioObjectID o, const AudioObjectPropertyAddress *a, dispatch_queue_t q, AudioObjectPropertyListenerBlock b) {
    (void)o; (void)a; (void)q; assert(!changed); changed = b; return noErr;
}
#define ARRACK_AUDIO_TEST
#define AudioUnitSetProperty accept
#define AudioUnitGetProperty get
#define AudioOutputUnitStart unit_start
#define AudioOutputUnitStop unit_stop
#define AudioUnitInitialize unit_init
#define AudioUnitUninitialize unit_uninit
#define AudioComponentInstanceDispose dispose
#define AudioObjectGetPropertyData object_get
#define AudioObjectAddPropertyListenerBlock listen
#include "../src/audio.c"
static OSStatus enable(AudioUnitScope scope, UInt32 bus, UInt32 value) {
    return my_unit_set(NULL, kAudioOutputUnitProperty_EnableIO, scope, bus, &value, sizeof value);
}
static void check_playback_allowed(void) {
    assert(!enable(kAudioUnitScope_Input, 1, 0));
    assert(!enable(kAudioUnitScope_Output, 0, 1));
    assert(!enable(kAudioUnitScope_Input, 0, 1));
}
static void open_on(struct fake *f, AudioDeviceID dev, UInt32 input) {
    *f = (struct fake){.input = input};
    assert(!my_unit_set((AudioUnit)f, kAudioOutputUnitProperty_CurrentDevice, kAudioUnitScope_Global, 0, &dev, sizeof dev));
    unit_init((AudioUnit)f); unit_start((AudioUnit)f);
}
static void choose(AudioDeviceID dev) { fake_chosen = dev; changed(1, &chosen); }
static void check_follow(void) {
    struct fake *a = &fakes[0], *b = &fakes[1];
    open_on(a, 10, 0); open_on(b, 20, 0);
    choose(30); assert(a->dev == 30 && a->running && b->dev == 20 && b->running);
    broken = 40; choose(40); assert(a->dev == 30 && a->running); broken = 0;
    choose(10); assert(a->dev == 10 && a->running);
    my_dispose((AudioUnit)a); choose(30); assert(a->dev == 10); // a closed stream is left alone
    open_on(b, 30, 1); choose(10); assert(b->dev == 30); // so is a microphone
    setenv("ARRACK_FOLLOW_SOUND", "0", 1); start();
    open_on(a, 10, 0); choose(30); assert(a->dev == 10);
    unsetenv("ARRACK_FOLLOW_SOUND"); start();
    puts("ok    playing streams follow the chosen output, others stay");
}
int main(void) {
    check_follow();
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
