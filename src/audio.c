// Counts gaps in a game's sound: places where it drops straight to silence because Wine had nothing
// ready for macOS. They are heard as crackling, and go in the frame log (see fps.m).
// ARRACK_SOUND_LOG=1 also prints them. ARRACK_AUDIO_MS=N makes macOS take sound in blocks of at most
// N ms. That is the fix from https://github.com/ilianovi3/mac-gaming-fixes, but in tests/sound.c it caused
// gaps on a busy processor, so it is off unless asked for.
// Wine opens sound on one device and stays there. Here a stream on the Mac's chosen output moves along when
// that choice changes, for example to a headset. ARRACK_FOLLOW_SOUND=0 turns this off.
// Part of winbridge.dylib.
#include <AudioUnit/AudioUnit.h>
#include <CoreAudio/CoreAudio.h>
#include <math.h>
#include <pthread.h>
#include <stdatomic.h>
#include <stdio.h>
#include <stdlib.h>
#include <unistd.h>

struct stream { AURenderCallbackStruct real; float last; int in_gap; unsigned blocks, longest, frames, gap_frames; };
static atomic_uint gaps;
static int print, mic_policy = -1; // -1 = auto (check TCC), 0 = allow, 1 = disable
static atomic_flag mic_warned = ATOMIC_FLAG_INIT;
unsigned arrack_sound_gaps(void) { return atomic_exchange(&gaps, 0); }

#ifdef ARRACK_AUDIO_TEST
static long mic_auth_status(void) { return arrack_test_mic_auth(); }
#else
#include <CoreFoundation/CoreFoundation.h>
#include <dlfcn.h>
#include <objc/message.h>
#include <objc/runtime.h>
static long mic_auth_status(void) {
    static void *avf;
    if (!avf) avf = dlopen("/System/Library/Frameworks/AVFoundation.framework/AVFoundation", RTLD_LAZY);
    Class cls = objc_getClass("AVCaptureDevice");
    SEL sel = sel_registerName("authorizationStatusForMediaType:");
    if (!cls || !sel) return -1;
    return ((long (*)(id, SEL, CFStringRef))objc_msgSend)((id)cls, sel, CFSTR("soun"));
}
#endif

static OSStatus render(void *user, AudioUnitRenderActionFlags *f, const AudioTimeStamp *t, UInt32 bus, UInt32 n, AudioBufferList *b) {
    struct stream *s = user;
    OSStatus r = s->real.inputProc(s->real.inputProcRefCon, f, t, bus, n, b);
    if (r || !b || !b->mNumberBuffers || !b->mBuffers[0].mData || !n) return r;
    UInt32 step = b->mBuffers[0].mNumberChannels, have = b->mBuffers[0].mDataByteSize / 4;
    if (!step || have < n * step) return r; // not 32-bit samples
    const float *v = b->mBuffers[0].mData;
    for (UInt32 i = 0; i < n; i++) {
        float x = v[i * step];
        if (x != 0) s->in_gap = 0;
        // A fade ends near zero. A gap starts from a level that can be heard and stays silent.
        else if (!s->in_gap && fabsf(s->last) > 5e-5f && (i + 8 >= n || v[(i + 8) * step] == 0)) { s->in_gap = 1; atomic_fetch_add(&gaps, 1); }
        s->gap_frames += s->in_gap; s->last = x;
    }
    if (print) {
        s->blocks++; s->frames += n; if (n > s->longest) s->longest = n;
        if (s->frames >= 48000 * 4) {
            char l[128]; int k = snprintf(l, sizeof l, "blocks %u, longest %u frames, gaps %u, silent %.3f %%\n", s->blocks, s->longest, arrack_sound_gaps(), 100. * s->gap_frames / s->frames);
            (void)!write(2, l, k); s->blocks = s->frames = s->longest = s->gap_frames = 0;
        }
    }
    return r;
}
// Streams playing on the Mac's chosen output. The render callback never takes this lock, so waiting for it
// to finish while holding the lock is safe.
static struct { AudioUnit unit; AudioDeviceID dev; } followed[64];
static pthread_mutex_t follow_lock = PTHREAD_MUTEX_INITIALIZER;
static int follow = 1;
static const AudioObjectPropertyAddress chosen = {kAudioHardwarePropertyDefaultOutputDevice, kAudioObjectPropertyScopeGlobal, 0};
static AudioDeviceID chosen_output(void) {
    AudioDeviceID dev = 0; UInt32 n = sizeof dev;
    return AudioObjectGetPropertyData(kAudioObjectSystemObject, &chosen, 0, NULL, &n, &dev) ? 0 : dev;
}
static OSStatus set_device(AudioUnit a, AudioDeviceID dev) {
    return AudioUnitSetProperty(a, kAudioOutputUnitProperty_CurrentDevice, kAudioUnitScope_Global, 0, &dev, sizeof dev);
}
static void move_streams(void) {
    pthread_mutex_lock(&follow_lock);
    AudioDeviceID dev = chosen_output();
    for (int i = 0; dev && i < 64; i++) {
        AudioUnit a = followed[i].unit;
        if (!a || followed[i].dev == dev) continue;
        UInt32 running = 0, n = sizeof running;
        AudioUnitGetProperty(a, kAudioOutputUnitProperty_IsRunning, kAudioUnitScope_Global, 0, &running, &n);
        if (running) { AudioOutputUnitStop(a); AudioUnitUninitialize(a); }
        OSStatus r = set_device(a, dev);
        if (!r && running && !(r = AudioUnitInitialize(a))) r = AudioOutputUnitStart(a);
        if (!r) followed[i].dev = dev;
        else { // go back to the device that worked
            if (running) AudioUnitUninitialize(a);
            set_device(a, followed[i].dev);
            if (running && !AudioUnitInitialize(a)) AudioOutputUnitStart(a);
        }
        if (print || r) fprintf(stderr, "arrack: sound output changed, stream %s (%d)\n", r ? "could not follow" : "followed", (int)r);
    }
    pthread_mutex_unlock(&follow_lock);
}
static void follow_unit(AudioUnit a, AudioDeviceID dev) {
    UInt32 input = 0, n = sizeof input;
    AudioUnitGetProperty(a, kAudioOutputUnitProperty_EnableIO, kAudioUnitScope_Input, 1, &input, &n);
    int want = follow && !input && dev && dev == chosen_output(), slot = -1;
    static int listening;
    pthread_mutex_lock(&follow_lock);
    for (int i = 0; i < 64; i++) {
        if (followed[i].unit == a) { followed[i].unit = NULL; slot = i; }
        else if (slot < 0 && !followed[i].unit) slot = i;
    }
    if (want && slot >= 0) { followed[slot].unit = a; followed[slot].dev = dev; }
    if (want && !listening)
        listening = !AudioObjectAddPropertyListenerBlock(kAudioObjectSystemObject, &chosen, dispatch_queue_create("arrack.sound", NULL),
            ^(UInt32 c, const AudioObjectPropertyAddress *w) { (void)c; (void)w; move_streams(); });
    pthread_mutex_unlock(&follow_lock);
}
static OSStatus my_dispose(AudioComponentInstance a) {
    pthread_mutex_lock(&follow_lock);
    for (int i = 0; i < 64; i++) if (followed[i].unit == a) followed[i].unit = NULL;
    pthread_mutex_unlock(&follow_lock);
    return AudioComponentInstanceDispose(a);
}
static OSStatus my_unit_set(AudioUnit a, AudioUnitPropertyID p, AudioUnitScope sc, AudioUnitElement e, const void *d, UInt32 n) {
    // Wine opens a HAL input stream by enabling bus 1 before selecting the device.
    // Decline early when opted out or when macOS microphone permission is missing so games do not hang.
    if (p == kAudioOutputUnitProperty_EnableIO && sc == kAudioUnitScope_Input &&
        e == 1 && d && n == sizeof(UInt32) && *(const UInt32 *)d) {
        if (mic_policy == 1) {
            if (print) fprintf(stderr, "arrack: declined audio input request\n");
            return kAudioUnitErr_CannotDoInCurrentContext;
        }
        if (mic_policy == -1) {
            long st = mic_auth_status();
            if (st >= 0 && st != 3) {
                if (!atomic_flag_test_and_set(&mic_warned))
                    fprintf(stderr, "arrack: microphone permission not granted (status %ld); skipping audio input to avoid freezing. Grant Microphone access to Steam in System Settings -> Privacy & Security -> Microphone, or set ARRACK_DISABLE_MIC=0 to prompt.\n", st);
                return kAudioUnitErr_CannotDoInCurrentContext;
            }
        }
    }
    if (p == kAudioOutputUnitProperty_CurrentDevice && sc == kAudioUnitScope_Global && e == 0 && d && n == sizeof(AudioDeviceID)) {
        OSStatus r = AudioUnitSetProperty(a, p, sc, e, d, n);
        if (!r) follow_unit(a, *(const AudioDeviceID *)d);
        return r;
    }
    struct stream *s;
    if (p != kAudioUnitProperty_SetRenderCallback || !d || n < sizeof s->real || !((const AURenderCallbackStruct *)d)->inputProc || !(s = calloc(1, sizeof *s)))
        return AudioUnitSetProperty(a, p, sc, e, d, n);
    s->real = *(const AURenderCallbackStruct *)d; // kept as long as the game runs, a game opens few streams
    AURenderCallbackStruct mine = {render, s};
    return AudioUnitSetProperty(a, p, sc, e, &mine, sizeof mine);
}
static OSStatus my_set(AudioObjectID dev, const AudioObjectPropertyAddress *a, UInt32 qn, const void *q, UInt32 n, const void *data) {
    const char *s = getenv("ARRACK_AUDIO_MS"); double ms = s ? atof(s) : 0, hz = 0;
    if (ms > 0 && a && data && a->mSelector == kAudioDevicePropertyBufferFrameSize && n == sizeof(UInt32)) {
        AudioObjectPropertyAddress rate = {kAudioDevicePropertyNominalSampleRate, kAudioObjectPropertyScopeGlobal, 0};
        UInt32 size = sizeof hz, most;
        if (!AudioObjectGetPropertyData(dev, &rate, 0, NULL, &size, &hz) && (most = (UInt32)(hz * ms / 1000 + .5)) &&
            *(const UInt32 *)data > most && !AudioObjectSetPropertyData(dev, a, qn, q, n, &most)) return noErr;
    }
    return AudioObjectSetPropertyData(dev, a, qn, q, n, data);
}
__attribute__((constructor)) static void start(void) {
    const char *s = getenv("ARRACK_SOUND_LOG");
    print = s && *s == '1';
    s = getenv("ARRACK_FOLLOW_SOUND");
    follow = !(s && *s == '0');
    s = getenv("ARRACK_DISABLE_MIC");
    if (s && s[0] == '1' && s[1] == 0) mic_policy = 1;
    else if (s && s[0] == '0' && s[1] == 0) mic_policy = 0;
    else mic_policy = -1;
}
#ifndef ARRACK_AUDIO_TEST
__attribute__((used, section("__DATA,__interpose"))) static const struct { const void *new, *old; } swaps[] = {
    {(const void *)my_set, (const void *)AudioObjectSetPropertyData}, {(const void *)my_unit_set, (const void *)AudioUnitSetProperty},
    {(const void *)my_dispose, (const void *)AudioComponentInstanceDispose}};

#endif
