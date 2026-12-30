/* Bumpy, tessellated ground whose pieces change detail from frame to frame, like a game's terrain near the camera.
 * Neighbours share their edge factor, so the ground must stay closed: any background showing through is a crack. */
#define COBJMACROS
#include <windows.h>
#include <d3d11.h>
#include <d3dcompiler.h>
#include <stdio.h>
#include <stdlib.h>
#define S 1024
static const char src[] =
"cbuffer K:register(b0){float t, amp, top, side; uint mix;}; struct V{float2 p:P; float f:F;}; struct C{float e[3]:SV_TessFactor; float n:SV_InsideTessFactor;};"
"V vs(uint v:SV_VertexID, uint r:SV_InstanceID){ uint q=v/6,k=v%6; r+=q/uint(side); q%=uint(side); float2 g=float2(q+(k==1||k==2||k==4), r+(k==2||k==4||k==5)); V o; o.p=g/side*2-1;"
// How detail spreads over the ground: waves, noise, a few detailed spots, a few plain spots, the same everywhere.
" float w=saturate(.5+.7*sin(g.x*.71+t*1.3)*cos(g.y*.53-t)), h=frac(sin(dot(g,float2(12.9,78.2))+floor(t*27))*4375.5); o.f=top*(mix==0?w:mix==1?h:mix==2?h>.85:mix==3?h>.15:1); return o;}"
"float edge(float a, float b){return clamp((a+b)*.5,1,33);}"
"C cf(InputPatch<V,3> p){C c; c.e[0]=edge(p[2].f,p[1].f); c.e[1]=edge(p[0].f,p[2].f); c.e[2]=edge(p[1].f,p[0].f); c.n=clamp((p[1].f+p[0].f+p[2].f)*.33,1,33); return c;}"
"[domain(\"tri\")][partitioning(PART)][maxtessfactor(33)][outputtopology(\"triangle_cw\")][outputcontrolpoints(3)][patchconstantfunc(\"cf\")] V hs(InputPatch<V,3> p, uint i:SV_OutputControlPointID){return p[i];}"
"[domain(\"tri\")] float4 ds(C c, float3 b:SV_DomainLocation, const OutputPatch<V,3> p):SV_Position{ precise float2 x=b.x*p[0].p; precise float2 y=b.y*p[1].p; precise float2 z=b.z*p[2].p; precise float2 q=x+y; q=q+z;"
" float2 d=float2(sin(q.y*side*2.1+q.x*9),sin(q.x*side*1.7+q.y*7))*amp*(1-q.yx*q.yx)*(1-q*q); return float4(q+d,0,1);}"
"float4 ps(float4 p:SV_Position):SV_Target{return 1;}";
static ID3D11Device *d; static ID3D11DeviceContext *c;
static ID3DBlob *sh(const char *fn, const char *t, const char *part) {
    D3D_SHADER_MACRO m[] = {{"PART", part}, {0}}; ID3DBlob *b = NULL, *e = NULL;
    if (FAILED(D3DCompile(src, sizeof src - 1, NULL, m, NULL, fn, t, 0, 0, &b, &e))) printf("%s\n", e ? (char *)ID3D10Blob_GetBufferPointer(e) : "compile"); return b;
}
#define P(b) ID3D10Blob_GetBufferPointer(b), ID3D10Blob_GetBufferSize(b)
int main(int argc, char **argv) {
    // cracks.exe pictures [kind detail picture]: only that kind, and saves that picture
    int frames = argc > 1 ? atoi(argv[1]) : 60, bad = 0; setvbuf(stdout, NULL, _IONBF, 0);
    if (FAILED(D3D11CreateDevice(NULL, D3D_DRIVER_TYPE_HARDWARE, NULL, 0, NULL, 0, D3D11_SDK_VERSION, &d, NULL, &c))) return 2;
    D3D11_TEXTURE2D_DESC td = {S, S, 1, 1, DXGI_FORMAT_R8G8B8A8_UNORM, {1, 0}, D3D11_USAGE_DEFAULT, D3D11_BIND_RENDER_TARGET}; ID3D11Texture2D *rt, *st; ID3D11RenderTargetView *rv; ID3D11RasterizerState *rs; ID3D11Buffer *cb;
    d->lpVtbl->CreateTexture2D(d, &td, NULL, &rt); d->lpVtbl->CreateRenderTargetView(d, (ID3D11Resource *)rt, NULL, &rv);
    td.Usage = D3D11_USAGE_STAGING; td.BindFlags = 0; td.CPUAccessFlags = D3D11_CPU_ACCESS_READ; d->lpVtbl->CreateTexture2D(d, &td, NULL, &st);
    D3D11_RASTERIZER_DESC rd = {D3D11_FILL_SOLID, D3D11_CULL_NONE, .DepthClipEnable = TRUE}; d->lpVtbl->CreateRasterizerState(d, &rd, &rs);
    D3D11_BUFFER_DESC bd = {32, D3D11_USAGE_DEFAULT, D3D11_BIND_CONSTANT_BUFFER}; d->lpVtbl->CreateBuffer(d, &bd, NULL, &cb);
    static const char *parts[] = {"\"fractional_odd\"", "\"fractional_even\"", "\"integer\"", "\"pow2\""}; static const float tops[] = {3, 8, 20};
    ID3DBlob *v = sh("vs", "vs_5_0", parts[0]), *pb = sh("ps", "ps_5_0", parts[0]); ID3D11VertexShader *vs; ID3D11PixelShader *ps; if (!v || !pb) return 1;
    d->lpVtbl->CreateVertexShader(d, P(v), NULL, &vs); d->lpVtbl->CreatePixelShader(d, P(pb), NULL, &ps);
    for (int i = 0; i < 4; i++) for (int j = 0; j < 3; j++) {
        if (argc > 3 && (i != atoi(argv[2]) || j != atoi(argv[3]))) continue;
        ID3DBlob *hb = sh("hs", "hs_5_0", parts[i]), *db = sh("ds", "ds_5_0", parts[i]); ID3D11HullShader *hs; ID3D11DomainShader *ds; if (!hb || !db) return 1;
        d->lpVtbl->CreateHullShader(d, P(hb), NULL, &hs); d->lpVtbl->CreateDomainShader(d, P(db), NULL, &ds);
        int holes = 0, worst = 0, at = 0, wx = 0, wy = 0;
        for (int f = 0; f < frames; f++) {
            struct { float t, amp, top, side; UINT mix, pad[3]; } k = {f * .037f, .03f, tops[j], 24, f % 5}; float black[4] = {0}; D3D11_VIEWPORT vp = {0, 0, S, S, 0, 1}; int n = 0, x0 = 0, y0 = 0;
            ID3D11DeviceContext_UpdateSubresource(c, (ID3D11Resource *)cb, 0, NULL, &k, 0, 0); ID3D11DeviceContext_ClearRenderTargetView(c, rv, black);
            ID3D11DeviceContext_OMSetRenderTargets(c, 1, &rv, NULL); ID3D11DeviceContext_RSSetViewports(c, 1, &vp); ID3D11DeviceContext_RSSetState(c, rs); ID3D11DeviceContext_IASetPrimitiveTopology(c, D3D11_PRIMITIVE_TOPOLOGY_3_CONTROL_POINT_PATCHLIST);
            ID3D11DeviceContext_VSSetConstantBuffers(c, 0, 1, &cb); ID3D11DeviceContext_DSSetConstantBuffers(c, 0, 1, &cb);
            ID3D11DeviceContext_VSSetShader(c, vs, NULL, 0); ID3D11DeviceContext_HSSetShader(c, hs, NULL, 0); ID3D11DeviceContext_DSSetShader(c, ds, NULL, 0); ID3D11DeviceContext_PSSetShader(c, ps, NULL, 0);
            if (f / 5 & 1) ID3D11DeviceContext_DrawInstanced(c, 24 * 24 * 6, 1, 0, 0); else ID3D11DeviceContext_DrawInstanced(c, 24 * 6, 24, 0, 0);   // one large piece, or rows
            ID3D11DeviceContext_CopyResource(c, (ID3D11Resource *)st, (ID3D11Resource *)rt); D3D11_MAPPED_SUBRESOURCE ms; if (FAILED(ID3D11DeviceContext_Map(c, (ID3D11Resource *)st, 0, D3D11_MAP_READ, 0, &ms))) return 1;
            for (int y = 2; y < S - 2; y++) for (int x = 2; x < S - 2; x++) if (!*((BYTE *)ms.pData + y * ms.RowPitch + x * 4)) { if (!n++) x0 = x, y0 = y; }
            ID3D11DeviceContext_Unmap(c, (ID3D11Resource *)st, 0); holes += n > 0;
            if (argc > 4 && i == atoi(argv[2]) && j == atoi(argv[3]) && f == atoi(argv[4])) { ID3D11DeviceContext_Map(c, (ID3D11Resource *)st, 0, D3D11_MAP_READ, 0, &ms); FILE *o = fopen("Z:\\tmp\\cracks.pgm", "wb"); fprintf(o, "P5 %d %d 255\n", S, S); for (int y = 0; y < S; y++) for (int x = 0; x < S; x++) fputc(*((BYTE *)ms.pData + y * ms.RowPitch + x * 4), o); fclose(o); ID3D11DeviceContext_Unmap(c, (ID3D11Resource *)st, 0); } if (n > worst) worst = n, at = f, wx = x0, wy = y0;
        }
        printf("%s %s up to %g: %d of %d pictures with holes, worst %d pixels (picture %d at %d,%d)\n", worst > 3 ? "FAIL" : "ok  ", parts[i], tops[j], holes, frames, worst, at, wx, wy); bad |= worst > 3;
    }
    return bad;
}
