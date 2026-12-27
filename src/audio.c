// Counts gaps in a game's sound: places where it drops straight to silence because Wine had nothing
// ready for macOS. They are heard as crackling, and go in the frame log (see fps.m).
// ARRACK_SOUND_LOG=1 also prints them. ARRACK_AUDIO_MS=N makes macOS take sound in blocks of at most
// N ms. That is the fix from https://github.com/ilianovi3/mac-gaming-fixes, but in tests/sound.c it caused
// gaps on a busy processor, so it is off unless asked for.
// Part of winbridge.dylib.
#include <AudioUnit/AudioUnit.h>
#include <CoreAudio/CoreAudio.h>
#include <math.h>
#include <stdatomic.h>
#include <stdio.h>
#include <stdlib.h>
#include <unistd.h>

struct stream { AURenderCallbackStruct real; float last; int in_gap; unsigned blocks, longest, frames, gap_frames; };
static atomic_uint gaps;
static int print;
unsigned arrack_sound_gaps(void) { return atomic_exchange(&gaps, 0); }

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
static OSStatus my_unit_set(AudioUnit a, AudioUnitPropertyID p, AudioUnitScope sc, AudioUnitElement e, const void *d, UInt32 n) {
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
__attribute__((constructor)) static void start(void) { const char *s = getenv("ARRACK_SOUND_LOG"); print = s && *s == '1'; }
__attribute__((used, section("__DATA,__interpose"))) static const struct { const void *new, *old; } swaps[] = {
    {(const void *)my_set, (const void *)AudioObjectSetPropertyData}, {(const void *)my_unit_set, (const void *)AudioUnitSetProperty}};
