// Stand-in for Steam's steamclient.dylib. Only for testing the bridge without Steam.
#include <cstdint>
#include <cstdio>
#include <cstring>
struct FakeUser {
    virtual int32_t GetHSteamUser() { return 77; }
    virtual bool BLoggedOn() { return true; }
    virtual uint64_t GetSteamID() { return 0x0110000100003039ull; }
};
static FakeUser user;
struct FakeClient {
    virtual int32_t CreateSteamPipe() { return 4242; }
    virtual bool BReleaseSteamPipe(int32_t p) { return p == 4242; }
    virtual int32_t ConnectToGlobalUser(int32_t p) { return p == 4242 ? 77 : 0; }
    virtual int32_t CreateLocalUser(int32_t *, int) { return 0; }
    virtual void ReleaseUser(int32_t, int32_t) {}
    virtual void *GetISteamUser(int32_t, int32_t, const char *) { return &user; }
};
static FakeClient client;
extern "C" {
void *CreateInterface(const char *n, int *rc) {
    fprintf(stderr, "fakesteam: asked for %s\n", n);
    bool ok = !strncmp(n, "SteamClient", 11); if (rc) *rc = !ok; return ok ? &client : nullptr;
}
int8_t Steam_BGetCallback(int32_t, void *, int32_t *) { return 0; }
int8_t Steam_GetAPICallResult(int32_t, uint64_t, void *, int, int, int8_t *) { return 0; }
int8_t Steam_FreeLastCallback(int32_t) { return 0; }
void Steam_ReleaseThreadLocalMemory(int) {}
bool Steam_IsKnownInterface(const char *) { return true; }
void Steam_NotifyMissingInterface(int32_t, const char *) {}
}
