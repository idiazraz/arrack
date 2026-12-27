/* Clears parts of a picture with ClearView the way game menus do, including rectangles that stick out, and checks each pixel. */
#define COBJMACROS
#define INITGUID
#include <windows.h>
#include <d3d11_1.h>
#include <stdio.h>
#define W 300
#define H 200
#define CK(x) do { HRESULT h_ = (x); if (FAILED(h_)) { printf("FAIL %s %08lx\n", #x, h_); return 1; } } while (0)
static ID3D11Device *d; static ID3D11DeviceContext *c; static ID3D11DeviceContext1 *c1;
static int run(const char *name, const D3D11_RECT *r, int n, DXGI_FORMAT vf, int mips) {
    D3D11_TEXTURE2D_DESC td = {W << mips, H << mips, mips + 1, 1, DXGI_FORMAT_R8G8B8A8_TYPELESS, {1, 0}, D3D11_USAGE_DEFAULT, D3D11_BIND_RENDER_TARGET | D3D11_BIND_SHADER_RESOURCE};
    ID3D11Texture2D *t, *s; ID3D11RenderTargetView *v; CK(ID3D11Device_CreateTexture2D(d, &td, NULL, &t));
    D3D11_RENDER_TARGET_VIEW_DESC vd = {vf, D3D11_RTV_DIMENSION_TEXTURE2D}; vd.Texture2D.MipSlice = mips; CK(ID3D11Device_CreateRenderTargetView(d, (ID3D11Resource *)t, &vd, &v));
    td.Width = W; td.Height = H; td.MipLevels = 1; td.Usage = D3D11_USAGE_STAGING; td.BindFlags = 0; td.CPUAccessFlags = D3D11_CPU_ACCESS_READ; CK(ID3D11Device_CreateTexture2D(d, &td, NULL, &s));
    float red[4] = {1, 0, 0, 1}, none[4] = {0}; ID3D11DeviceContext_ClearRenderTargetView(c, v, red); ID3D11DeviceContext1_ClearView(c1, (ID3D11View *)v, none, r, n);
    ID3D11DeviceContext_CopySubresourceRegion(c, (ID3D11Resource *)s, 0, 0, 0, 0, (ID3D11Resource *)t, mips, NULL);
    D3D11_MAPPED_SUBRESOURCE m; CK(ID3D11DeviceContext_Map(c, (ID3D11Resource *)s, 0, D3D11_MAP_READ, 0, &m)); int bad = 0;
    for (int y = 0; y < H; y++) for (int x = 0; x < W; x++) { int in = !r; for (int i = 0; i < n; i++) in |= x >= r[i].left && x < r[i].right && y >= r[i].top && y < r[i].bottom; bad += ((DWORD *)((BYTE *)m.pData + y * m.RowPitch))[x] != (in ? 0 : 0xff0000ff); }
    printf("%s %-36s %d wrong pixels\n", bad ? "FAIL" : "ok  ", name, bad); return !!bad;
}
int main(void) {
    int bad = 0; setvbuf(stdout, NULL, _IONBF, 0); CK(D3D11CreateDevice(NULL, D3D_DRIVER_TYPE_HARDWARE, NULL, 0, NULL, 0, D3D11_SDK_VERSION, &d, NULL, &c)); CK(ID3D11DeviceContext_QueryInterface(c, &IID_ID3D11DeviceContext1, (void **)&c1));
    D3D11_RECT in[] = {{20, 30, 120, 90}}, two[] = {{20, 30, 120, 90}, {150, 100, 299, 199}}, right[] = {{200, 50, 400, 120}}, below[] = {{50, 150, 100, 260}}, corner[] = {{250, 150, 2000, 2000}}, neg[] = {{-40, -20, 60, 50}}, big[] = {{-5, -5, 5000, 5000}}, over[] = {{0, 0, 301, 201}}, outside[] = {{400, 300, 500, 400}}, mix[] = {{20, 30, 120, 90}, {200, 50, 400, 120}, {400, 300, 500, 400}};
#define T(r, vf, m) bad |= run(#r " " #vf " mip " #m, r, ARRAYSIZE(r), vf, m)
#define A(vf, m) T(in, vf, m); T(two, vf, m); T(right, vf, m); T(below, vf, m); T(corner, vf, m); T(neg, vf, m); T(big, vf, m); T(over, vf, m); T(outside, vf, m); T(mix, vf, m); bad |= run("whole view", NULL, 0, vf, m)
    A(28, 0); A(29, 0); A(28, 1); return bad;
}
