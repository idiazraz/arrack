/* steamclient64.dll / steamclient.dll: what Windows games load to reach Steam.
 * Every export is forwarded to lsteamclient, see steamclient.def. Wine doesn't need patching.
 * lsteamclient places SteamClient objects in this library's .data, because some games check
 * that the pointer lies inside steamclient, so there has to be initialised room for them. */
#include <windows.h>
__declspec(dllexport) unsigned char arrack_room[0x20000] = {1};
BOOL WINAPI DllMain(HINSTANCE self, DWORD why, void *unused) {
    (void)unused; if (why == DLL_PROCESS_ATTACH) DisableThreadLibraryCalls(self);
    return TRUE;
}
