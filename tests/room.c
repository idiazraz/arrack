/* Mixes many tessellated draws with plain ones inside one pass, each adding 1 to the picture, and counts them.
 * AMD's Mac driver loses track of the room left for its commands here and overwrites others, which can hang the card.
 *   room.exe [frames] [tessellated draws per frame] [most plain draws between them] [query: 0 or 1]
 * Stops at the first bad frame. */
#define COBJMACROS
#include <windows.h>
#include <d3d11.h>
#include <d3dcompiler.h>
#include <stdio.h>
#include <stdlib.h>
#define CK(x) do { HRESULT h_ = (x); if (FAILED(h_)) { printf("FAIL %s %08lx\n", #x, h_); return 1; } } while (0)
#define N 64
static const char src[] =
"struct V{float4 p:P;}; struct C{float e[3]:SV_TessFactor; float n:SV_InsideTessFactor;};"
"float4 at(uint v){return float4(v==1?3:-1,v==2?-3:1,0,1);}"
"V vt(uint v:SV_VertexID){V o; o.p=at(v); return o;} float4 vs(uint v:SV_VertexID):SV_Position{return at(v);}"
"C cf(InputPatch<V,3> p){C c; c.e[0]=c.e[1]=c.e[2]=c.n=2; return c;}"
"[domain(\"tri\")][partitioning(\"integer\")][maxtessfactor(2)][outputtopology(\"triangle_cw\")][outputcontrolpoints(3)][patchconstantfunc(\"cf\")]"
"V hs(InputPatch<V,3> p,uint i:SV_OutputControlPointID){return p[i];}"
"[domain(\"tri\")] float4 ds(C c,float3 b:SV_DomainLocation,const OutputPatch<V,3> p):SV_Position{return p[0].p*b.x+p[1].p*b.y+p[2].p*b.z;}"
"float4 ps():SV_Target{return 1;}";
static ID3DBlob *sh(const char *fn, const char *t) { ID3DBlob *b = 0, *e = 0; if (FAILED(D3DCompile(src, sizeof src - 1, 0, 0, 0, fn, t, 0, 0, &b, &e))) { printf("FAIL %s %s\n", fn, e ? (char *)ID3D10Blob_GetBufferPointer(e) : ""); exit(1); } return b; }
#define P(b) ID3D10Blob_GetBufferPointer(b), ID3D10Blob_GetBufferSize(b), 0
int main(int argc, char **argv) {
    int frames = argc > 1 ? atoi(argv[1]) : 200, draws = argc > 2 ? atoi(argv[2]) : 60, plain = argc > 3 ? atoi(argv[3]) : 11, query = argc > 4 ? atoi(argv[4]) : 1; unsigned seed = 1; setvbuf(stdout, 0, _IONBF, 0);
    ID3D11Device *d; ID3D11DeviceContext *c; CK(D3D11CreateDevice(0, D3D_DRIVER_TYPE_HARDWARE, 0, 0, 0, 0, D3D11_SDK_VERSION, &d, 0, &c));
    ID3D11VertexShader *vt, *vs; ID3D11HullShader *hs; ID3D11DomainShader *ds; ID3D11PixelShader *ps; ID3DBlob *b;
    b = sh("vt", "vs_5_0"); CK(d->lpVtbl->CreateVertexShader(d, P(b), &vt)); b = sh("vs", "vs_5_0"); CK(d->lpVtbl->CreateVertexShader(d, P(b), &vs));
    b = sh("hs", "hs_5_0"); CK(d->lpVtbl->CreateHullShader(d, P(b), &hs)); b = sh("ds", "ds_5_0"); CK(d->lpVtbl->CreateDomainShader(d, P(b), &ds)); b = sh("ps", "ps_5_0"); CK(d->lpVtbl->CreatePixelShader(d, P(b), &ps));
    ID3D11Texture2D *rt, *st; ID3D11RenderTargetView *rv; D3D11_TEXTURE2D_DESC td = {N, N, 1, 1, DXGI_FORMAT_R32_FLOAT, {1, 0}, D3D11_USAGE_DEFAULT, D3D11_BIND_RENDER_TARGET};
    CK(ID3D11Device_CreateTexture2D(d, &td, 0, &rt)); CK(ID3D11Device_CreateRenderTargetView(d, (ID3D11Resource *)rt, 0, &rv));
    td.Usage = D3D11_USAGE_STAGING; td.BindFlags = 0; td.CPUAccessFlags = D3D11_CPU_ACCESS_READ; CK(ID3D11Device_CreateTexture2D(d, &td, 0, &st));
    ID3D11RasterizerState *rs[2]; D3D11_RASTERIZER_DESC rd = {D3D11_FILL_SOLID, D3D11_CULL_NONE, .DepthClipEnable = TRUE}; CK(ID3D11Device_CreateRasterizerState(d, &rd, &rs[0])); rd.DepthBias = 1; CK(ID3D11Device_CreateRasterizerState(d, &rd, &rs[1]));
    ID3D11BlendState *bs; D3D11_BLEND_DESC bd = {0}; bd.RenderTarget[0] = (D3D11_RENDER_TARGET_BLEND_DESC){TRUE, D3D11_BLEND_ONE, D3D11_BLEND_ONE, D3D11_BLEND_OP_ADD, D3D11_BLEND_ONE, D3D11_BLEND_ONE, D3D11_BLEND_OP_ADD, 15}; CK(ID3D11Device_CreateBlendState(d, &bd, &bs));
    ID3D11Query *oq; D3D11_QUERY_DESC qd = {D3D11_QUERY_OCCLUSION}; CK(ID3D11Device_CreateQuery(d, &qd, &oq));
    int bad = 0;
    for (int f = 0; f < frames && !bad; f++) {
        float black[4] = {0}; UINT want = 0; D3D11_VIEWPORT vp = {0, 0, N, N, 0, 1};
        ID3D11DeviceContext_ClearRenderTargetView(c, rv, black); ID3D11DeviceContext_OMSetRenderTargets(c, 1, &rv, 0); ID3D11DeviceContext_OMSetBlendState(c, bs, black, ~0u); ID3D11DeviceContext_RSSetViewports(c, 1, &vp); ID3D11DeviceContext_PSSetShader(c, ps, 0, 0);
        if (query) ID3D11DeviceContext_Begin(c, (ID3D11Asynchronous *)oq);
        for (int i = 0; i < draws; i++) {
            ID3D11DeviceContext_VSSetShader(c, vt, 0, 0); ID3D11DeviceContext_HSSetShader(c, hs, 0, 0); ID3D11DeviceContext_DSSetShader(c, ds, 0, 0); ID3D11DeviceContext_IASetPrimitiveTopology(c, D3D11_PRIMITIVE_TOPOLOGY_3_CONTROL_POINT_PATCHLIST);
            ID3D11DeviceContext_Draw(c, 3, 0); want++;
            ID3D11DeviceContext_VSSetShader(c, vs, 0, 0); ID3D11DeviceContext_HSSetShader(c, 0, 0, 0); ID3D11DeviceContext_DSSetShader(c, 0, 0, 0); ID3D11DeviceContext_IASetPrimitiveTopology(c, D3D11_PRIMITIVE_TOPOLOGY_TRIANGLELIST);
            for (seed = seed * 1103515245 + 12345, vp.MinDepth = 0; vp.MinDepth < (seed >> 16) % (plain + 1); vp.MinDepth++) { D3D11_VIEWPORT q = vp; q.MinDepth /= 16; ID3D11DeviceContext_RSSetViewports(c, 1, &q); ID3D11DeviceContext_RSSetState(c, rs[(int)vp.MinDepth & 1]); ID3D11DeviceContext_Draw(c, 3, 0); want++; }
        }
        if (query) ID3D11DeviceContext_End(c, (ID3D11Asynchronous *)oq);
        ID3D11DeviceContext_CopyResource(c, (ID3D11Resource *)st, (ID3D11Resource *)rt); D3D11_MAPPED_SUBRESOURCE m; CK(ID3D11DeviceContext_Map(c, (ID3D11Resource *)st, 0, D3D11_MAP_READ, 0, &m));
        int wrong = 0; float seen = 0; for (int y = 0; y < N; y++) for (int x = 0; x < N; x++) { float v = ((float *)((char *)m.pData + y * m.RowPitch))[x]; if (v != want) { wrong++; seen = v; } }
        ID3D11DeviceContext_Unmap(c, (ID3D11Resource *)st, 0); if (wrong && bad++ < 5) printf("FAIL frame %d: %d pixels wrong, %g draws seen of %u\n", f, wrong, seen, want);
        UINT64 px = (UINT64)want * N * N; while (query && ID3D11DeviceContext_GetData(c, (ID3D11Asynchronous *)oq, &px, 8, 0) == S_FALSE) Sleep(0);
        if (px != (UINT64)want * N * N && bad++ < 5) printf("FAIL frame %d: query counted %llu pixels of %llu\n", f, px, (UINT64)want * N * N);
    }
    if (!bad) printf("ok   %d frames of %d tessellated draws between plain ones\n", frames, draws);
    fflush(stdout); return bad != 0;
}
