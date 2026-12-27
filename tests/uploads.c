/* Creates many small textures at once, more than fit in one of DXMT's upload batches, and checks that none is blank or wrong. */
#define COBJMACROS
#include <windows.h>
#include <d3d11.h>
#include <stdio.h>
#define CK(x) do { HRESULT h_ = (x); if (FAILED(h_)) { printf("FAIL %s %08lx\n", #x, h_); return 1; } } while (0)
#define SIDE 160
#define N (SIDE * SIDE)
static DWORD colour(int i) { return 0xff000000 | (i * 2654435761u >> 8) | 1; }
static ID3D11Texture2D *t[N];
int main(void) {
    ID3D11Device *d; ID3D11DeviceContext *c; setvbuf(stdout, NULL, _IONBF, 0); int bad = 0;
    CK(D3D11CreateDevice(NULL, D3D_DRIVER_TYPE_HARDWARE, NULL, 0, NULL, 0, D3D11_SDK_VERSION, &d, NULL, &c));
    D3D11_TEXTURE2D_DESC td = {1, 1, 1, 1, DXGI_FORMAT_R8G8B8A8_UNORM, {1, 0}, D3D11_USAGE_DEFAULT, D3D11_BIND_SHADER_RESOURCE};
    for (int i = 0; i < N; i++) { DWORD p = colour(i); D3D11_SUBRESOURCE_DATA s = {&p, 4}; CK(ID3D11Device_CreateTexture2D(d, &td, &s, &t[i])); }
    td.Width = td.Height = SIDE; td.Usage = D3D11_USAGE_STAGING; td.BindFlags = 0; td.CPUAccessFlags = D3D11_CPU_ACCESS_READ; ID3D11Texture2D *all; CK(ID3D11Device_CreateTexture2D(d, &td, NULL, &all));
    for (int i = 0; i < N; i++) ID3D11DeviceContext_CopySubresourceRegion(c, (ID3D11Resource *)all, 0, i % SIDE, i / SIDE, 0, (ID3D11Resource *)t[i], 0, NULL);
    D3D11_MAPPED_SUBRESOURCE m; CK(ID3D11DeviceContext_Map(c, (ID3D11Resource *)all, 0, D3D11_MAP_READ, 0, &m)); int lost = 0;
    for (int i = 0; i < N; i++) { DWORD got = ((DWORD *)((BYTE *)m.pData + i / SIDE * m.RowPitch))[i % SIDE]; if (got != colour(i) && lost++ < 4) printf("     texture %d: %08lx, expected %08lx\n", i, got, colour(i)); }
    printf("%s %d textures created at once, %d lost\n", lost ? "FAIL" : "ok  ", N, lost); bad |= lost; return !!bad;
}
