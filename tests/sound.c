/* Plays an inaudible steady level the way games do: woken every period, keeping a few periods queued.
 *   sound.exe seconds periods-queued busy-threads */
#define COBJMACROS
#include <initguid.h>
#include <windows.h>
#include <mmdeviceapi.h>
#include <audioclient.h>
#include <stdio.h>
#include <stdlib.h>
static volatile LONG quit;
static DWORD WINAPI busy(void *u) { volatile double x = 1; (void)u; while (!quit) x = x * 1.0000001 + 1e-9; return 0; }
#define T(e) do { HRESULT h_ = (e); if (FAILED(h_)) { printf("FAIL %s %08lx\n", #e, h_); return 1; } } while (0)
int main(int c, char **v) {
    int secs = c > 1 ? atoi(v[1]) : 5, queued = c > 2 ? atoi(v[2]) : 2, nb = c > 3 ? atoi(v[3]) : 0;
    IMMDeviceEnumerator *en; IMMDevice *dev; IAudioClient *cl; IAudioRenderClient *rc; WAVEFORMATEX *f; REFERENCE_TIME per, mn; UINT32 size; BYTE *p;
    CoInitializeEx(NULL, COINIT_MULTITHREADED);
    T(CoCreateInstance(&CLSID_MMDeviceEnumerator, NULL, CLSCTX_ALL, &IID_IMMDeviceEnumerator, (void **)&en));
    T(IMMDeviceEnumerator_GetDefaultAudioEndpoint(en, eRender, eConsole, &dev));
    T(IMMDevice_Activate(dev, &IID_IAudioClient, CLSCTX_ALL, NULL, (void **)&cl));
    T(IAudioClient_GetMixFormat(cl, &f)); T(IAudioClient_GetDevicePeriod(cl, &per, &mn));
    T(IAudioClient_Initialize(cl, AUDCLNT_SHAREMODE_SHARED, AUDCLNT_STREAMFLAGS_EVENTCALLBACK, 0, 0, f, NULL));
    HANDLE ev = CreateEventA(NULL, FALSE, FALSE, NULL); T(IAudioClient_SetEventHandle(cl, ev)); T(IAudioClient_GetBufferSize(cl, &size));
    T(IAudioClient_GetService(cl, &IID_IAudioRenderClient, (void **)&rc));
    UINT32 one = (UINT32)(per * f->nSamplesPerSec / 10000000), want = one * queued; if (want > size) want = size;
    for (int i = 0; i < nb; i++) CreateThread(NULL, 0, busy, NULL, 0, NULL);
    SetThreadPriority(GetCurrentThread(), THREAD_PRIORITY_TIME_CRITICAL);
    DWORD end = GetTickCount() + secs * 1000; int first = 1;
    while (GetTickCount() < end) {
        UINT32 pad = 0; T(IAudioClient_GetCurrentPadding(cl, &pad));
        if (pad < want) { UINT32 n = want - pad; T(IAudioRenderClient_GetBuffer(rc, n, &p));
            for (UINT32 i = 0; i < n * f->nChannels; i++) ((float *)p)[i] = 1e-4f;
            T(IAudioRenderClient_ReleaseBuffer(rc, n, 0)); }
        if (first) { T(IAudioClient_Start(cl)); first = 0; }
        WaitForSingleObject(ev, 200);
    }
    printf("period %.2f ms (%u frames at %lu Hz), %d queued, %d busy: ", per / 1e4, one, f->nSamplesPerSec, queued, nb); fflush(stdout);
    IAudioClient_Stop(cl); quit = 1; Sleep(100); return 0;
}
