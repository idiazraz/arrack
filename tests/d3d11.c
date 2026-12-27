/* Draws a triangle with D3D11 and checks the pixels.
 *   d3d11.exe          offscreen texture
 *   d3d11.exe window   window and swapchain, presents for 4 seconds */
#define COBJMACROS
#include <windows.h>
#include <d3d11.h>
#include <d3dcompiler.h>
#include <stdio.h>
#include <string.h>
#define N 256
#define CK(x) do { HRESULT h_ = (x); if (FAILED(h_)) { printf("FAIL %s hr=%08lx\n", #x, h_); return 1; } } while (0)
static const char hlsl[] =
 "float4 vs(uint i:SV_VertexID):SV_Position{float2 p[3]={float2(0,.8),float2(.8,-.8),float2(-.8,-.8)};return float4(p[i],0,1);}"
 "float4 ps():SV_Target{return float4(1,.5,0,1);}";
int main(int argc, char **argv) {
    setvbuf(stdout, NULL, _IONBF, 0);
    int window = argc > 1 && !strcmp(argv[1], "window");
    ID3D11Device *dev; ID3D11DeviceContext *ctx; D3D_FEATURE_LEVEL fl; IDXGISwapChain *sc = NULL; ID3D11Texture2D *rt, *st;
    if (window) {
        HWND w = CreateWindowA("static", "Arrack D3D11 test", WS_POPUP | WS_VISIBLE, 100, 100, N, N, 0, 0, 0, 0);
        DXGI_SWAP_CHAIN_DESC d = {{N, N, {60, 1}, DXGI_FORMAT_R8G8B8A8_UNORM}, {1, 0}, DXGI_USAGE_RENDER_TARGET_OUTPUT, 1, w, TRUE, DXGI_SWAP_EFFECT_DISCARD, 0};
        CK(D3D11CreateDeviceAndSwapChain(NULL, D3D_DRIVER_TYPE_HARDWARE, NULL, 0, NULL, 0, D3D11_SDK_VERSION, &d, &sc, &dev, &fl, &ctx));
        CK(IDXGISwapChain_GetBuffer(sc, 0, &IID_ID3D11Texture2D, (void **)&rt));
    } else CK(D3D11CreateDevice(NULL, D3D_DRIVER_TYPE_HARDWARE, NULL, 0, NULL, 0, D3D11_SDK_VERSION, &dev, &fl, &ctx));
    IDXGIDevice *dx; IDXGIAdapter *ad; DXGI_ADAPTER_DESC desc;
    CK(ID3D11Device_QueryInterface(dev, &IID_IDXGIDevice, (void **)&dx)); CK(IDXGIDevice_GetAdapter(dx, &ad)); CK(IDXGIAdapter_GetDesc(ad, &desc));
    printf("adapter: %ls  feature level: %x\n", desc.Description, fl);
    HMODULE m = GetModuleHandleA("winemetal.dll"); printf("DXMT loaded: %s\n", m ? "yes" : "NO"); if (!m) return 1;
    D3D11_TEXTURE2D_DESC td = {N, N, 1, 1, DXGI_FORMAT_R8G8B8A8_UNORM, {1, 0}, D3D11_USAGE_DEFAULT, D3D11_BIND_RENDER_TARGET, 0, 0};
    if (!window) CK(ID3D11Device_CreateTexture2D(dev, &td, NULL, &rt));
    td.Usage = D3D11_USAGE_STAGING; td.BindFlags = 0; td.CPUAccessFlags = D3D11_CPU_ACCESS_READ; CK(ID3D11Device_CreateTexture2D(dev, &td, NULL, &st));
    ID3DBlob *vb, *pb; ID3D11VertexShader *vs; ID3D11PixelShader *ps; ID3D11RenderTargetView *rtv;
    CK(D3DCompile(hlsl, sizeof hlsl - 1, NULL, NULL, NULL, "vs", "vs_4_0", 0, 0, &vb, NULL)); CK(D3DCompile(hlsl, sizeof hlsl - 1, NULL, NULL, NULL, "ps", "ps_4_0", 0, 0, &pb, NULL));
    CK(ID3D11Device_CreateVertexShader(dev, ID3D10Blob_GetBufferPointer(vb), ID3D10Blob_GetBufferSize(vb), NULL, &vs));
    CK(ID3D11Device_CreatePixelShader(dev, ID3D10Blob_GetBufferPointer(pb), ID3D10Blob_GetBufferSize(pb), NULL, &ps));
    CK(ID3D11Device_CreateRenderTargetView(dev, (ID3D11Resource *)rt, NULL, &rtv));
    D3D11_VIEWPORT vp = {0, 0, N, N, 0, 1}; float blue[4] = {0, 0, 1, 1}; DWORD t0 = GetTickCount();
    int f = 0;
    do {
        MSG msg; while (PeekMessageA(&msg, 0, 0, 0, PM_REMOVE)) DispatchMessageA(&msg);
        ID3D11DeviceContext_OMSetRenderTargets(ctx, 1, &rtv, NULL); ID3D11DeviceContext_RSSetViewports(ctx, 1, &vp);
        ID3D11DeviceContext_ClearRenderTargetView(ctx, rtv, blue); ID3D11DeviceContext_IASetPrimitiveTopology(ctx, D3D11_PRIMITIVE_TOPOLOGY_TRIANGLELIST);
        ID3D11DeviceContext_VSSetShader(ctx, vs, NULL, 0); ID3D11DeviceContext_PSSetShader(ctx, ps, NULL, 0); ID3D11DeviceContext_Draw(ctx, 3, 0);
        ID3D11DeviceContext_CopyResource(ctx, (ID3D11Resource *)st, (ID3D11Resource *)rt);
        if (window) CK(IDXGISwapChain_Present(sc, 1, 0));
        f++;
    } while (window && GetTickCount() - t0 < 4000);
    if (window) printf("%d frames in %lu ms\n", f, GetTickCount() - t0);
    D3D11_MAPPED_SUBRESOURCE map; CK(ID3D11DeviceContext_Map(ctx, (ID3D11Resource *)st, 0, D3D11_MAP_READ, 0, &map));
    unsigned char *mid = (unsigned char *)map.pData + (N / 2) * map.RowPitch + (N / 2) * 4, *cor = (unsigned char *)map.pData + 2 * map.RowPitch + 8;
    printf("centre %d,%d,%d  corner %d,%d,%d\n", mid[0], mid[1], mid[2], cor[0], cor[1], cor[2]);
    int ok = mid[0] == 255 && mid[1] >= 126 && mid[1] <= 129 && mid[2] == 0 && cor[0] == 0 && cor[1] == 0 && cor[2] == 255;
    puts(ok ? "PASS" : "FAIL wrong pixels"); return !ok;
}
