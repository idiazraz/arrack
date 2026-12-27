/* Binds one constant buffer at an offset, then again without one, and checks that the draw reads the start of it. */
#define COBJMACROS
#define INITGUID
#include <windows.h>
#include <d3d11_1.h>
#include <d3dcompiler.h>
#include <stdio.h>
#define CK(x) do { HRESULT h_ = (x); if (FAILED(h_)) { printf("FAIL %s %08lx\n", #x, h_); return 1; } } while (0)
static const char src[] = "cbuffer c:register(b0){float4 col;} float4 vs(uint i:SV_VertexID):SV_Position{return float4(i==2?3:-1,i==1?3:-1,0,1);} float4 ps():SV_Target{return col;}";
int main(void) {
    ID3D11Device *d; ID3D11DeviceContext *c; ID3D11DeviceContext1 *c1; setvbuf(stdout, NULL, _IONBF, 0);
    CK(D3D11CreateDevice(NULL, D3D_DRIVER_TYPE_HARDWARE, NULL, 0, NULL, 0, D3D11_SDK_VERSION, &d, NULL, &c)); CK(ID3D11DeviceContext_QueryInterface(c, &IID_ID3D11DeviceContext1, (void **)&c1));
    ID3DBlob *vb, *pb; CK(D3DCompile(src, sizeof(src) - 1, 0, 0, 0, "vs", "vs_5_0", 0, 0, &vb, NULL)); CK(D3DCompile(src, sizeof(src) - 1, 0, 0, 0, "ps", "ps_5_0", 0, 0, &pb, NULL));
    ID3D11VertexShader *vs; ID3D11PixelShader *ps; CK(ID3D11Device_CreateVertexShader(d, ID3D10Blob_GetBufferPointer(vb), ID3D10Blob_GetBufferSize(vb), NULL, &vs)); CK(ID3D11Device_CreatePixelShader(d, ID3D10Blob_GetBufferPointer(pb), ID3D10Blob_GetBufferSize(pb), NULL, &ps));
    float data[128] = {0}; data[0] = data[3] = 1; data[64 + 1] = data[64 + 3] = 1; /* red at 0, green at constant 16 */
    D3D11_BUFFER_DESC bd = {sizeof(data), D3D11_USAGE_DEFAULT, D3D11_BIND_CONSTANT_BUFFER}; D3D11_SUBRESOURCE_DATA init = {data}; ID3D11Buffer *b; CK(ID3D11Device_CreateBuffer(d, &bd, &init, &b));
    D3D11_TEXTURE2D_DESC td = {4, 4, 1, 1, DXGI_FORMAT_R8G8B8A8_UNORM, {1, 0}, D3D11_USAGE_DEFAULT, D3D11_BIND_RENDER_TARGET}; ID3D11Texture2D *t, *s; ID3D11RenderTargetView *v;
    CK(ID3D11Device_CreateTexture2D(d, &td, NULL, &t)); CK(ID3D11Device_CreateRenderTargetView(d, (ID3D11Resource *)t, NULL, &v)); td.Usage = D3D11_USAGE_STAGING; td.BindFlags = 0; td.CPUAccessFlags = D3D11_CPU_ACCESS_READ; CK(ID3D11Device_CreateTexture2D(d, &td, NULL, &s));
    D3D11_VIEWPORT vp = {0, 0, 4, 4, 0, 1}; ID3D11DeviceContext_RSSetViewports(c, 1, &vp); ID3D11DeviceContext_OMSetRenderTargets(c, 1, &v, NULL); ID3D11DeviceContext_IASetPrimitiveTopology(c, D3D11_PRIMITIVE_TOPOLOGY_TRIANGLELIST);
    ID3D11DeviceContext_VSSetShader(c, vs, NULL, 0); ID3D11DeviceContext_PSSetShader(c, ps, NULL, 0); int bad = 0;
    for (int i = 0; i < 4; i++) {
        UINT first = 16, num = 16; if (i & 1) ID3D11DeviceContext_PSSetConstantBuffers(c, 0, 1, &b); else ID3D11DeviceContext1_PSSetConstantBuffers1(c1, 0, 1, &b, &first, &num);
        ID3D11DeviceContext_Draw(c, 3, 0); ID3D11DeviceContext_CopyResource(c, (ID3D11Resource *)s, (ID3D11Resource *)t);
        D3D11_MAPPED_SUBRESOURCE m; CK(ID3D11DeviceContext_Map(c, (ID3D11Resource *)s, 0, D3D11_MAP_READ, 0, &m)); DWORD got = *(DWORD *)m.pData, want = i & 1 ? 0xff0000ff : 0xff00ff00; ID3D11DeviceContext_Unmap(c, (ID3D11Resource *)s, 0);
        printf("%s %s: %08lx, expected %08lx\n", got == want ? "ok  " : "FAIL", i & 1 ? "whole buffer" : "at an offset", got, want); bad |= got != want;
    }
    return bad;
}
