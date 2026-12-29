/* A draw whose pipeline Metal refuses has to be left out. It used to run with the pipeline of the draw before it, which then
 * read this draw's tables as its own.
 * Usage: refused.exe [trigger] [draw], to try one combination. A third argument adds indirect tessellated draws, which restart
 * an AMD card and freeze the screen for seconds (seen on an RX 6800 XT). */
#define COBJMACROS
#include <windows.h>
#include <d3d11.h>
#include <d3dcompiler.h>
#include <stdio.h>
#include <stdlib.h>
#define N 16
#define CK(x) do { HRESULT h_ = (x); if (FAILED(h_)) { printf("FAIL %s %08lx\n", #x, h_); return 1; } } while (0)
#define P(b) ID3D10Blob_GetBufferPointer(b), ID3D10Blob_GetBufferSize(b)
static const char src[] =
"cbuffer B:register(b0){float4 col;}; struct V{float4 p:SV_Position;};"
"struct C{float e[3]:SV_TessFactor; float n:SV_InsideTessFactor;}; C cf(InputPatch<V,3> p){C c; c.e[0]=c.e[1]=c.e[2]=c.n=2; return c;}"
"[domain(\"tri\")][partitioning(\"integer\")][outputtopology(\"triangle_cw\")][outputcontrolpoints(3)][patchconstantfunc(\"cf\")] V hs(InputPatch<V,3> p,uint i:SV_OutputControlPointID){return p[i];}"
"[domain(\"tri\")] V ds(C c,float3 b:SV_DomainLocation,const OutputPatch<V,3> p){V o; o.p=p[0].p*b.x+p[1].p*b.y+p[2].p*b.z; return o;}"
"V vs(uint v:SV_VertexID){V o; o.p=float4(v==1?3:-1,v==2?-3:1,0,1); return o;}"
"struct G{float4 c:SV_Target0; uint4 id:SV_Target1;}; G good(){G o; o.c=col; o.id=1; return o;}"
"struct F{float4 c:SV_Target0; float4 id:SV_Target1;}; F bad(){F o; o.c=col.bgra; o.id=1; return o;}";
static ID3D11Device *d; static ID3D11DeviceContext *c;
static ID3DBlob *sh(const char *fn, const char *t) {
    ID3DBlob *b = NULL, *e = NULL;
    if (FAILED(D3DCompile(src, sizeof src - 1, NULL, NULL, NULL, fn, t, 0, 0, &b, &e))) printf("FAIL %s\n", e ? (char *)ID3D10Blob_GetBufferPointer(e) : fn);
    return b;
}
static ID3D11Buffer *buf(UINT bind, UINT misc, const void *data, UINT size) {
    D3D11_BUFFER_DESC bd = {size, D3D11_USAGE_DEFAULT, bind, 0, misc, 0}; D3D11_SUBRESOURCE_DATA sd = {data}; ID3D11Buffer *b = NULL;
    if (FAILED(ID3D11Device_CreateBuffer(d, &bd, &sd, &b))) printf("FAIL buffer\n");
    return b;
}
static void draw(int kind, ID3D11Buffer *args) {
    if (kind == 0) ID3D11DeviceContext_Draw(c, 3, 0);
    if (kind == 1) ID3D11DeviceContext_DrawIndexed(c, 3, 0, 0);
    if (kind == 2) ID3D11DeviceContext_DrawInstancedIndirect(c, args, 0);
    if (kind == 3) ID3D11DeviceContext_DrawIndexedInstancedIndirect(c, args, 16);
}
/* trigger 0: a float for an integer picture. trigger 1: blending into an integer picture. */
static int run(int trigger, int kind, int first) {
    static const char *kinds[] = {"plain", "indexed", "indirect", "indexed indirect"};
    ID3DBlob *b; ID3D11VertexShader *vs; ID3D11HullShader *hs; ID3D11DomainShader *ds; ID3D11PixelShader *good, *bad; ID3D11BlendState *blend; ID3D11RasterizerState *rs;
    CK((b = sh("vs", "vs_5_0")) ? S_OK : E_FAIL); CK(d->lpVtbl->CreateVertexShader(d, P(b), NULL, &vs));
    CK((b = sh("good", "ps_5_0")) ? S_OK : E_FAIL); CK(d->lpVtbl->CreatePixelShader(d, P(b), NULL, &good));
    CK((b = sh(trigger ? "good" : "bad", "ps_5_0")) ? S_OK : E_FAIL); CK(d->lpVtbl->CreatePixelShader(d, P(b), NULL, &bad));
    CK((b = sh("hs", "hs_5_0")) ? S_OK : E_FAIL); CK(d->lpVtbl->CreateHullShader(d, P(b), NULL, &hs));
    CK((b = sh("ds", "ds_5_0")) ? S_OK : E_FAIL); CK(d->lpVtbl->CreateDomainShader(d, P(b), NULL, &ds));
    float green[4] = {0, 1, 0, 1}, red[4] = {1, 0, 0, 1}, none[4] = {0}; WORD idx[4] = {0, 1, 2}; UINT args[9] = {3, 1, 0, 0, 3, 1, 0, 0, 0};
    ID3D11Buffer *cg = buf(D3D11_BIND_CONSTANT_BUFFER, 0, green, 16), *cr = buf(D3D11_BIND_CONSTANT_BUFFER, 0, red, 16);
    ID3D11Buffer *ib = buf(D3D11_BIND_INDEX_BUFFER, 0, idx, 8), *ab = buf(0, D3D11_RESOURCE_MISC_DRAWINDIRECT_ARGS, args, sizeof args);
    ID3D11Texture2D *t[2], *s; ID3D11RenderTargetView *v[2]; D3D11_TEXTURE2D_DESC td;
    for (int i = 1; i >= 0; i--) {
        td = (D3D11_TEXTURE2D_DESC){N, N, 1, 1, i ? DXGI_FORMAT_R32_UINT : DXGI_FORMAT_R8G8B8A8_UNORM, {1, 0}, D3D11_USAGE_DEFAULT, D3D11_BIND_RENDER_TARGET};
        CK(ID3D11Device_CreateTexture2D(d, &td, NULL, &t[i])); CK(ID3D11Device_CreateRenderTargetView(d, (ID3D11Resource *)t[i], NULL, &v[i]));
        ID3D11DeviceContext_ClearRenderTargetView(c, v[i], none);
    }
    td.Usage = D3D11_USAGE_STAGING; td.BindFlags = 0; td.CPUAccessFlags = D3D11_CPU_ACCESS_READ; CK(ID3D11Device_CreateTexture2D(d, &td, NULL, &s));
    D3D11_BLEND_DESC bd = {.IndependentBlendEnable = TRUE}; bd.RenderTarget[0].RenderTargetWriteMask = 15;
    bd.RenderTarget[1] = (D3D11_RENDER_TARGET_BLEND_DESC){TRUE, D3D11_BLEND_ONE, D3D11_BLEND_ONE, D3D11_BLEND_OP_ADD, D3D11_BLEND_ONE, D3D11_BLEND_ONE, D3D11_BLEND_OP_ADD, 15};
    CK(ID3D11Device_CreateBlendState(d, &bd, &blend));
    D3D11_RASTERIZER_DESC rd = {D3D11_FILL_SOLID, D3D11_CULL_NONE, .DepthClipEnable = TRUE}; CK(ID3D11Device_CreateRasterizerState(d, &rd, &rs));
    D3D11_VIEWPORT vp = {0, 0, N, N, 0, 1}; ID3D11DeviceContext_RSSetViewports(c, 1, &vp); ID3D11DeviceContext_RSSetState(c, rs);
    ID3D11DeviceContext_OMSetRenderTargets(c, 2, v, NULL); ID3D11DeviceContext_IASetPrimitiveTopology(c, D3D11_PRIMITIVE_TOPOLOGY_TRIANGLELIST);
    ID3D11DeviceContext_IASetIndexBuffer(c, ib, DXGI_FORMAT_R16_UINT, 0); ID3D11DeviceContext_VSSetShader(c, vs, NULL, 0);
    if (first == 2) {
        ID3D11DeviceContext_HSSetShader(c, hs, NULL, 0); ID3D11DeviceContext_DSSetShader(c, ds, NULL, 0);
        ID3D11DeviceContext_IASetPrimitiveTopology(c, D3D11_PRIMITIVE_TOPOLOGY_3_CONTROL_POINT_PATCHLIST);
    }
    if (first) { ID3D11DeviceContext_PSSetShader(c, good, NULL, 0); ID3D11DeviceContext_PSSetConstantBuffers(c, 0, 1, &cg); draw(kind, ab); }
    ID3D11DeviceContext_HSSetShader(c, NULL, NULL, 0); ID3D11DeviceContext_DSSetShader(c, NULL, NULL, 0); ID3D11DeviceContext_IASetPrimitiveTopology(c, D3D11_PRIMITIVE_TOPOLOGY_TRIANGLELIST);
    ID3D11DeviceContext_PSSetShader(c, bad, NULL, 0); ID3D11DeviceContext_PSSetConstantBuffers(c, 0, 1, &cr);
    if (trigger) ID3D11DeviceContext_OMSetBlendState(c, blend, NULL, ~0u);
    draw(kind, ab);
    D3D11_MAPPED_SUBRESOURCE m; ID3D11DeviceContext_CopyResource(c, (ID3D11Resource *)s, (ID3D11Resource *)t[0]); CK(ID3D11DeviceContext_Map(c, (ID3D11Resource *)s, 0, D3D11_MAP_READ, 0, &m));
    DWORD got = *(DWORD *)m.pData, own = trigger ? 0xff0000ff : 0xffff0000, stale = 0xff0000ff; ID3D11DeviceContext_Unmap(c, (ID3D11Resource *)s, 0);
    /* Drawn as asked, or left out. Trigger 1 can't tell the draw's own shader from a stale one, they are the same. */
    int fail = trigger ? got != own && got != (first ? 0xff00ff00 : 0) : got == stale || (got != own && got != (first ? 0xff00ff00 : 0));
    printf("%s %s, %s%s: %08lx, %s\n", fail ? "FAIL" : "ok  ", trigger ? "blend into numbers" : "float into numbers", kinds[kind],
           first == 2 ? " after a tessellated draw" : first ? " after a good draw" : "", got, got == own ? "drawn" : fail ? "drawn with the wrong shader" : "left out");
    ID3D11DeviceContext_ClearState(c); return fail;
}
int main(int argc, char **argv) {
    int bad = 0; setvbuf(stdout, NULL, _IONBF, 0); CK(D3D11CreateDevice(NULL, D3D_DRIVER_TYPE_HARDWARE, NULL, 0, NULL, 0, D3D11_SDK_VERSION, &d, NULL, &c));
    for (int t = 0; t < 2; t++) for (int k = 0; k < 4; k++) for (int f = 2; f >= 0; f--)
        if ((f < 2 || k < 2 || argc > 3) && (argc < 2 || atoi(argv[1]) == t) && (argc < 3 || atoi(argv[2]) == k)) bad |= run(t, k, f);
    return bad;
}
