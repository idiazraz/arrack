/* Shaders that declare another type than the integer picture they draw into. DirectX draws and stores the bits; Metal refuses
 * the whole draw unless the shader is compiled for the picture's type, so the colour in the first picture went missing too.
 * Shaders that leave a picture alone, or draw no colour at all, must not change it: AMD cards blanked it. */
#define COBJMACROS
#include <windows.h>
#include <d3d11.h>
#include <d3dcompiler.h>
#include <stdio.h>
#define N 16
#define CK(x) do { HRESULT h_ = (x); if (FAILED(h_)) { printf("FAIL %s %08lx\n", #x, h_); return 1; } } while (0)
#define P(b) ID3D10Blob_GetBufferPointer(b), ID3D10Blob_GetBufferSize(b)
static const char src[] =
"struct V{float4 p:SV_Position;}; V vs(uint v:SV_VertexID){V o; o.p=float4(v==1?3:-1,v==2?-3:1,0,1); return o;}"
"[maxvertexcount(3)] void gs(triangle V p[3],inout TriangleStream<V> s){for(int i=0;i<3;i++) s.Append(p[i]);}"
"struct C{float e[3]:SV_TessFactor; float n:SV_InsideTessFactor;}; C cf(InputPatch<V,3> p){C c; c.e[0]=c.e[1]=c.e[2]=c.n=2; return c;}"
"[domain(\"tri\")][partitioning(\"integer\")][outputtopology(\"triangle_cw\")][outputcontrolpoints(3)][patchconstantfunc(\"cf\")] V hs(InputPatch<V,3> p,uint i:SV_OutputControlPointID){return p[i];}"
"[domain(\"tri\")] V ds(C c,float3 b:SV_DomainLocation,const OutputPatch<V,3> p){V o; o.p=p[0].p*b.x+p[1].p*b.y+p[2].p*b.z; return o;}"
"struct O{float4 c:SV_Target0; TYPE4 id:SV_Target1;}; O ps(){O o; o.c=float4(0,1,0,1); o.id=VALUE; return o;}"
"float4 first():SV_Target0{return float4(0,1,0,1);} float4 second():SV_Target1{return VALUE;} void nothing(float4 p:SV_Position){if(p.x<0) discard;}";
static ID3D11Device *d; static ID3D11DeviceContext *c;
static ID3DBlob *sh(const char *fn, const char *t, const char *type, const char *value) {
    D3D_SHADER_MACRO m[] = {{"TYPE4", type}, {"VALUE", value}, {0}}; ID3DBlob *b = NULL, *e = NULL;
    if (FAILED(D3DCompile(src, sizeof src - 1, NULL, m, NULL, fn, t, 0, 0, &b, &e))) printf("FAIL %s\n", e ? (char *)ID3D10Blob_GetBufferPointer(e) : fn);
    return b;
}
static int run(const char *type, const char *value, DXGI_FORMAT f, const char *fname, DWORD want, int stage, const char *fn) {
    static const char *stages[] = {"", ", geometry shader", ", tessellated"}; ID3DBlob *b;
    ID3D11VertexShader *vs; ID3D11PixelShader *ps; ID3D11GeometryShader *gs = NULL; ID3D11HullShader *hs = NULL; ID3D11DomainShader *ds = NULL; ID3D11RasterizerState *rs;
    CK((b = sh("vs", "vs_5_0", type, value)) ? S_OK : E_FAIL); CK(d->lpVtbl->CreateVertexShader(d, P(b), NULL, &vs));
    CK((b = sh(fn, "ps_5_0", type, value)) ? S_OK : E_FAIL); CK(d->lpVtbl->CreatePixelShader(d, P(b), NULL, &ps));
    if (stage == 1) { CK((b = sh("gs", "gs_5_0", type, value)) ? S_OK : E_FAIL); CK(d->lpVtbl->CreateGeometryShader(d, P(b), NULL, &gs)); }
    if (stage == 2) {
        CK((b = sh("hs", "hs_5_0", type, value)) ? S_OK : E_FAIL); CK(d->lpVtbl->CreateHullShader(d, P(b), NULL, &hs));
        CK((b = sh("ds", "ds_5_0", type, value)) ? S_OK : E_FAIL); CK(d->lpVtbl->CreateDomainShader(d, P(b), NULL, &ds));
    }
    ID3D11Texture2D *t[2], *s[2]; ID3D11RenderTargetView *v[2]; float none[4] = {0}, white[4] = {1, 1, 1, 1}; int whole = !strcmp(fn, "ps");
    for (int i = 0; i < 2; i++) {
        D3D11_TEXTURE2D_DESC td = {N, N, 1, 1, i ? f : DXGI_FORMAT_R8G8B8A8_UNORM, {1, 0}, D3D11_USAGE_DEFAULT, D3D11_BIND_RENDER_TARGET};
        CK(ID3D11Device_CreateTexture2D(d, &td, NULL, &t[i])); CK(ID3D11Device_CreateRenderTargetView(d, (ID3D11Resource *)t[i], NULL, &v[i]));
        td.Usage = D3D11_USAGE_STAGING; td.BindFlags = 0; td.CPUAccessFlags = D3D11_CPU_ACCESS_READ; CK(ID3D11Device_CreateTexture2D(d, &td, NULL, &s[i]));
        ID3D11DeviceContext_ClearRenderTargetView(c, v[i], whole ? none : white);
    }
    D3D11_RASTERIZER_DESC rd = {D3D11_FILL_SOLID, D3D11_CULL_NONE, .DepthClipEnable = TRUE}; CK(ID3D11Device_CreateRasterizerState(d, &rd, &rs));
    D3D11_VIEWPORT vp = {0, 0, N, N, 0, 1}; ID3D11DeviceContext_RSSetViewports(c, 1, &vp); ID3D11DeviceContext_RSSetState(c, rs); ID3D11DeviceContext_OMSetRenderTargets(c, 2, v, NULL);
    ID3D11DeviceContext_IASetPrimitiveTopology(c, stage == 2 ? D3D11_PRIMITIVE_TOPOLOGY_3_CONTROL_POINT_PATCHLIST : D3D11_PRIMITIVE_TOPOLOGY_TRIANGLELIST);
    ID3D11DeviceContext_VSSetShader(c, vs, NULL, 0); ID3D11DeviceContext_GSSetShader(c, gs, NULL, 0); ID3D11DeviceContext_HSSetShader(c, hs, NULL, 0); ID3D11DeviceContext_DSSetShader(c, ds, NULL, 0); ID3D11DeviceContext_PSSetShader(c, ps, NULL, 0);
    ID3D11DeviceContext_Draw(c, 3, 0); DWORD got[2]; int wrong[2] = {0}, size = f == DXGI_FORMAT_R16_UINT ? 2 : 4;
    for (int i = 0; i < 2; i++) {
        D3D11_MAPPED_SUBRESOURCE m; ID3D11DeviceContext_CopyResource(c, (ID3D11Resource *)s[i], (ID3D11Resource *)t[i]); CK(ID3D11DeviceContext_Map(c, (ID3D11Resource *)s[i], 0, D3D11_MAP_READ, 0, &m));
        for (int y = 0; y < N; y++) for (int x = 0; x < N; x++) { DWORD p = 0; memcpy(&p, (BYTE *)m.pData + y * m.RowPitch + x * (i ? size : 4), i ? size : 4); if (!x && !y) got[i] = p; wrong[i] += p != (i ? want : !strcmp(fn, "ps") || !strcmp(fn, "first") ? 0xff00ff00 : 0xffffffff); }
        ID3D11DeviceContext_Unmap(c, (ID3D11Resource *)s[i], 0);
    }
    int bad = wrong[0] || wrong[1]; printf("%s %s%s%s into %s%s: colour %08lx, number %08lx\n", bad ? "FAIL" : "ok  ", type, whole ? "" : " drawing ", whole ? "" : fn, fname, stages[stage], got[0], got[1]);
    ID3D11DeviceContext_ClearState(c); return bad;
}
int main(void) {
    int bad = 0; setvbuf(stdout, NULL, _IONBF, 0); CK(D3D11CreateDevice(NULL, D3D_DRIVER_TYPE_HARDWARE, NULL, 0, NULL, 0, D3D11_SDK_VERSION, &d, NULL, &c));
#define T(type, value, f, want, stage) bad |= run(type, value, f, &#f[12], want, stage, "ps")
    for (int stage = 0; stage < 3; stage++) {
        T("uint4", "7", DXGI_FORMAT_R32_UINT, 7, stage);    // these already matched
        T("float4", "1", DXGI_FORMAT_R32_UINT, 0x3f800000, stage); T("int4", "-2", DXGI_FORMAT_R32_UINT, 0xfffffffe, stage);
        T("float4", "1", DXGI_FORMAT_R32_SINT, 0x3f800000, stage); T("uint4", "9", DXGI_FORMAT_R32_SINT, 9, stage);
    }
    T("int4", "5", DXGI_FORMAT_R16_UINT, 5, 0); T("float4", "1", DXGI_FORMAT_R8G8B8A8_UNORM, 0xffffffff, 0);
    for (int stage = 0; stage < 3; stage++) {
        bad |= run("float4", "0", DXGI_FORMAT_R8G8B8A8_UNORM, "R8G8B8A8_UNORM", 0xffffffff, stage, "first");
        bad |= run("float4", "0", DXGI_FORMAT_R8G8B8A8_UNORM, "R8G8B8A8_UNORM", 0, stage, "second");
        bad |= run("float4", "0", DXGI_FORMAT_R8G8B8A8_UNORM, "R8G8B8A8_UNORM", 0xffffffff, stage, "nothing");
    }
    return bad;
}
