/* Draws instanced, tessellated patches like a game's terrain, in amounts above AMD's per-draw limit.
 * Each instance is a row in its own colour, so missing or misplaced pieces show up. */
#define COBJMACROS
#include <windows.h>
#include <d3d11.h>
#include <d3dcompiler.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <math.h>
#define W 1024
#define ROW 8
// Hides about 40% of the patches, unevenly, like a game that skips ground outside the view.
#define HIDDEN(p) (((p)*(p)+(p)/3)%5<2)
#define STR2(x) #x
#define STR(x) STR2(x)
static const char src[] =
// With LOADED, each stage also reads a constant buffer and a texture, all ones, as real games do.
"cbuffer K:register(b0){float4 ones;}; Texture2D T:register(t0);\n#if LOADED\n#define ONE (ones.x*T.Load(int3(0,0,0)).x)\n#else\n#define ONE 1\n#endif\n"
"struct V{float2 p:P; float i:I; float4 a[NA]:A;}; struct C{float e[CP]:SV_TessFactor; float n[CP==4?2:1]:SV_InsideTessFactor;};"
// Extra values per corner, each worked out from the position, so the pixel shader can tell if any got mixed up.
"float4 at(float2 p, float j){return float4(p.x*512,p.y*HALFH,p.x*512+j,p.y*HALFH-j);}"
"V vs(uint v:SV_VertexID, uint row:ROW, uint id:SV_InstanceID){ uint q=v/VQ,k=v%VQ; float2 c=CP==4?float2(k&1,k>>1):float2(k==1||k==2||k==4,k==2||k==4||k==5);"
" uint r = USEID ? id : row; V o; o.p=float2((q+c.x)/COLS*2-1, 1-(r+c.y)/ROWS*2)*ONE; o.i=(r+1)/255.0; for(uint j=0;j<NA;j++) o.a[j]=at(o.p,j); return o;}"
"C cf(InputPatch<V,CP> p, uint pid:SV_PrimitiveID){C c; float h=frac(dot(p[0].p,float2(12.9,78.2))*7); for(uint j=0;j<CP;j++) c.e[j]=FACT; for(uint l=0;l<(CP==4?2:1);l++) c.n[l]=FACT; return c;}"
"[domain(DOM)][partitioning(PART)][maxtessfactor(MAXF)][outputtopology(\"triangle_cw\")][outputcontrolpoints(CP)][patchconstantfunc(\"cf\")]"
"V hs(InputPatch<V,CP> p, uint i:SV_OutputControlPointID){V o=p[i]; o.p*=ONE; return o;}"
"struct O{float4 p:SV_Position; float i:I; float4 a[NA]:A;};"
"\n#if CP==4\n#define LOC float2\n#define MIX(m) lerp(lerp(p[0].m,p[1].m,b.x),lerp(p[2].m,p[3].m,b.x),b.y)\n#else\n#define LOC float3\n#define MIX(m) (p[0].m*b.x+p[1].m*b.y+p[2].m*b.z)\n#endif\n"
"[domain(DOM)] O ds(C c, LOC b:SV_DomainLocation, const OutputPatch<V,CP> p){O o; o.p=float4(MIX(p),0,1); o.i=p[0].i; for(uint j=0;j<NA;j++) o.a[j]=MIX(a[j]); return o;}"
"[maxvertexcount(3)] void gs(triangle V v[3], inout TriangleStream<O> s){for(uint i=0;i<3;i++){O o; o.p=float4(v[i].p*ONE,0,1); o.i=v[i].i; for(uint j=0;j<NA;j++) o.a[j]=v[i].a[j]; s.Append(o);}}"
"float4 ps(O o):SV_Target{float2 q=float2(o.p.x/512-1,1-o.p.y/HALFH); float w=0; for(uint j=0;j<NA;j++) w=max(w,any(abs(o.a[j]-at(q,j))>1)); return float4(o.i,1,w,1);}";
static int hide, loaded, geometry, separate, deferred;
static ID3D11Device *d; static ID3D11DeviceContext *c, *immediate;
static const char *part = "\"integer\"", *fact = "2", *maxf = "2", *na = "1"; static char halfh[16]; static int quad;
static ID3DBlob *sh(const char *fn, const char *t, const char *cols, const char *rows, const char *id) {
    D3D_SHADER_MACRO m[] = {{"COLS", cols}, {"ROWS", rows}, {"USEID", id}, {"PART", part}, {"FACT", fact}, {"MAXF", maxf}, {"NA", na}, {"LOADED", loaded ? "1" : "0"}, {"HALFH", halfh}, {"CP", quad ? "4" : "3"}, {"HIDDEN(p)", STR(HIDDEN(p))}, {"VQ", quad ? "4" : "6"}, {"DOM", quad ? "\"quad\"" : "\"tri\""}, {0}}; ID3DBlob *b = NULL, *e = NULL;
    if (FAILED(D3DCompile(src, sizeof src - 1, NULL, m, NULL, fn, t, 0, 0, &b, &e))) printf("%s\n", e ? (char *)ID3D10Blob_GetBufferPointer(e) : "compile"); return b;
}
#define P(b) ID3D10Blob_GetBufferPointer(b), ID3D10Blob_GetBufferSize(b)
static int run(const char *name, int cols, int rows, int id, int indexed) {
    char cs[16], rs[16]; sprintf(cs, "%d", cols); sprintf(rs, "%d", rows); const char *is = id ? "1" : "0"; int h = rows * ROW; sprintf(halfh, "%d.0", h / 2);
    ID3DBlob *v = sh("vs", "vs_5_0", cs, rs, is), *hb = sh("hs", "hs_5_0", cs, rs, is), *db = sh("ds", "ds_5_0", cs, rs, is), *pb = sh("ps", "ps_5_0", cs, rs, is), *gb = sh("gs", "gs_5_0", cs, rs, is);
    if (!v || !hb || !db || !pb || !gb) return 1;
    ID3D11VertexShader *vs; ID3D11HullShader *hs; ID3D11DomainShader *ds; ID3D11PixelShader *ps; ID3D11GeometryShader *gs; ID3D11InputLayout *il; ID3D11Buffer *ib, *vb; ID3D11Texture2D *rt, *st; ID3D11RenderTargetView *rv; ID3D11RasterizerState *rst;
    d->lpVtbl->CreateVertexShader(d, P(v), NULL, &vs); d->lpVtbl->CreateHullShader(d, P(hb), NULL, &hs); d->lpVtbl->CreateDomainShader(d, P(db), NULL, &ds); d->lpVtbl->CreatePixelShader(d, P(pb), NULL, &ps); d->lpVtbl->CreateGeometryShader(d, P(gb), NULL, &gs);
    D3D11_INPUT_ELEMENT_DESC el = {"ROW", 0, DXGI_FORMAT_R32_UINT, 0, 0, D3D11_INPUT_PER_INSTANCE_DATA, 1}; d->lpVtbl->CreateInputLayout(d, &el, 1, P(v), &il);
    UINT rowdata[256], n = cols * (quad ? 4 : 6), *ix = malloc(n * 4), stride = 4, zero = 0; for (int i = 0; i < 256; i++) rowdata[i] = i; for (UINT i = 0; i < n; i++) ix[i] = i;
    D3D11_BUFFER_DESC bd = {sizeof rowdata, D3D11_USAGE_DEFAULT, D3D11_BIND_VERTEX_BUFFER}; D3D11_SUBRESOURCE_DATA sd = {rowdata}; ID3D11Device_CreateBuffer(d, &bd, &sd, &vb);
    bd.ByteWidth = n * 4; bd.BindFlags = D3D11_BIND_INDEX_BUFFER; sd.pSysMem = ix; ID3D11Device_CreateBuffer(d, &bd, &sd, &ib);
    D3D11_TEXTURE2D_DESC td = {W, h, 1, 1, DXGI_FORMAT_R8G8B8A8_UNORM, {1, 0}, D3D11_USAGE_DEFAULT, D3D11_BIND_RENDER_TARGET}; ID3D11Device_CreateTexture2D(d, &td, NULL, &rt); ID3D11Device_CreateRenderTargetView(d, (ID3D11Resource *)rt, NULL, &rv);
    td.Usage = D3D11_USAGE_STAGING; td.BindFlags = 0; td.CPUAccessFlags = D3D11_CPU_ACCESS_READ; ID3D11Device_CreateTexture2D(d, &td, NULL, &st);
    D3D11_RASTERIZER_DESC rd = {D3D11_FILL_SOLID, D3D11_CULL_NONE, .DepthClipEnable = TRUE}; ID3D11Device_CreateRasterizerState(d, &rd, &rst);
    immediate = c; if (deferred) ID3D11Device_CreateDeferredContext(d, 0, &c);
    float black[4] = {0}; D3D11_VIEWPORT vp = {0, 0, W, h, 0, 1}; ID3D11DeviceContext_ClearRenderTargetView(c, rv, black); ID3D11DeviceContext_OMSetRenderTargets(c, 1, &rv, NULL); ID3D11DeviceContext_RSSetViewports(c, 1, &vp); ID3D11DeviceContext_RSSetState(c, rst);
    ID3D11DeviceContext_IASetInputLayout(c, il); ID3D11DeviceContext_IASetVertexBuffers(c, 0, 1, &vb, &stride, &zero); ID3D11DeviceContext_IASetIndexBuffer(c, ib, DXGI_FORMAT_R32_UINT, 0); ID3D11DeviceContext_IASetPrimitiveTopology(c, quad ? D3D11_PRIMITIVE_TOPOLOGY_4_CONTROL_POINT_PATCHLIST : D3D11_PRIMITIVE_TOPOLOGY_3_CONTROL_POINT_PATCHLIST);
    ID3D11DeviceContext_VSSetShader(c, vs, NULL, 0); ID3D11DeviceContext_HSSetShader(c, hs, NULL, 0); ID3D11DeviceContext_DSSetShader(c, ds, NULL, 0); ID3D11DeviceContext_PSSetShader(c, ps, NULL, 0);
    if (geometry) {
        ID3D11DeviceContext_HSSetShader(c, NULL, NULL, 0); ID3D11DeviceContext_DSSetShader(c, NULL, NULL, 0); ID3D11DeviceContext_IASetPrimitiveTopology(c, D3D11_PRIMITIVE_TOPOLOGY_TRIANGLELIST);
    }
    ID3D11DeviceContext_GSSetShader(c, geometry ? gs : NULL, NULL, 0);
    if (loaded) {
        static const float ones[4] = {1, 1, 1, 1}; ID3D11Buffer *cb; ID3D11Texture2D *tx; ID3D11ShaderResourceView *sv;
        D3D11_BUFFER_DESC kd = {16, D3D11_USAGE_DEFAULT, D3D11_BIND_CONSTANT_BUFFER}; D3D11_SUBRESOURCE_DATA kv = {ones, 16}; ID3D11Device_CreateBuffer(d, &kd, &kv, &cb);
        D3D11_TEXTURE2D_DESC xd = {1, 1, 1, 1, DXGI_FORMAT_R32G32B32A32_FLOAT, {1, 0}, D3D11_USAGE_DEFAULT, D3D11_BIND_SHADER_RESOURCE}; ID3D11Device_CreateTexture2D(d, &xd, &kv, &tx); ID3D11Device_CreateShaderResourceView(d, (ID3D11Resource *)tx, NULL, &sv);
        ID3D11DeviceContext_VSSetConstantBuffers(c, 0, 1, &cb); ID3D11DeviceContext_HSSetConstantBuffers(c, 0, 1, &cb); ID3D11DeviceContext_GSSetConstantBuffers(c, 0, 1, &cb);
        ID3D11DeviceContext_VSSetShaderResources(c, 0, 1, &sv); ID3D11DeviceContext_HSSetShaderResources(c, 0, 1, &sv); ID3D11DeviceContext_GSSetShaderResources(c, 0, 1, &sv);
    }
    if (separate) for (int i = 0; i < rows; i++) ID3D11DeviceContext_DrawIndexedInstanced(c, n, 1, 0, 0, i);
    else if (indexed) ID3D11DeviceContext_DrawIndexedInstanced(c, n, rows, 0, 0, 0); else ID3D11DeviceContext_DrawInstanced(c, n, rows, 0, 0);
    if (deferred) { ID3D11CommandList *l; ID3D11DeviceContext_FinishCommandList(c, FALSE, &l); ID3D11DeviceContext_Release(c); c = immediate; ID3D11DeviceContext_ExecuteCommandList(c, l, FALSE); ID3D11CommandList_Release(l); }
    ID3D11DeviceContext_CopyResource(c, (ID3D11Resource *)st, (ID3D11Resource *)rt); D3D11_MAPPED_SUBRESOURCE ms; if (FAILED(ID3D11DeviceContext_Map(c, (ID3D11Resource *)st, 0, D3D11_MAP_READ, 0, &ms))) return 1;
    int missing = 0, wrong = 0, mixed = 0; for (int y = 0; y < h; y++) for (int x = 0; x < W; x++) { BYTE *p = (BYTE *)ms.pData + y * ms.RowPitch + x * 4; if (hide && quad && !p[1] != HIDDEN((unsigned)(x * cols / W))) wrong++; if (!p[1]) missing++; else { if (p[0] != y / ROW + 1) wrong++; if (p[2]) mixed++; } }
    ID3D11DeviceContext_Unmap(c, (ID3D11Resource *)st, 0);
    int hidden = 0; if (hide) for (unsigned p = 0; p < cols * (quad ? 1u : 2u); p++) hidden += HIDDEN(p);
    double m = fabs(100. * missing / (W * h) - 100. * hidden / (cols * (quad ? 1 : 2))), w = 100. * wrong / (W * h), x = 100. * mixed / (W * h); int fail = m > .5 || w > .5 || x > .5;   // a few edge pixels are fine
    printf("%s %-34s missing %.1f%% wrong %.1f%% mixed %.1f%%\n", fail ? "FAIL" : "ok  ", name, m, w, x); return fail;
}
int main(int argc, char **argv) {
    int bad = 0; setvbuf(stdout, NULL, _IONBF, 0);
    if (FAILED(D3D11CreateDevice(NULL, D3D_DRIVER_TYPE_HARDWARE, NULL, 0, NULL, 0, D3D11_SDK_VERSION, &d, NULL, &c))) return 2;
    if (argc > 3) {   // tess.exe partitioning factor values [times] [quad|tri] [columnsxrows ...]: hide pieces with HIDDEN(pid)?0:5
        char q[32]; sprintf(q, "\"%s\"", argv[1]); part = q; fact = argv[2]; quad = argc > 5 && *argv[5] == 'q'; hide = strstr(fact, "HIDDEN") != NULL; maxf = "33"; na = argv[3];
        for (int k = 6; k < (argc > 6 ? argc : 7); k++) {
            int cols = 32, rows = 28; if (argc > 6) sscanf(argv[k], "%dx%d", &cols, &rows);
            char t[64]; sprintf(t, "%s %dx%d", argv[1], cols, rows);
            for (int i = argc > 4 ? atoi(argv[4]) : 1; i > 0; i--) bad |= run(t, cols, rows, 0, 1);
        }
        return bad;
    }
    bad |= run("small draw", 64, 4, 0, 1); bad |= run("many instances, indexed", 1024, 28, 0, 1); bad |= run("many instances", 1024, 28, 0, 0);
    bad |= run("one huge instance, indexed", 24576, 2, 0, 1); bad |= run("one huge instance", 24576, 2, 0, 0);
    bad |= run("many instances, SV_InstanceID", 1024, 28, 1, 1); bad |= run("huge instances, SV_InstanceID", 24576, 2, 1, 0);
    // AMD forgets which part of the draw it is on when these stages read more than four buffers.
    for (loaded = 1; loaded >= 0; loaded--) {
        bad |= run(loaded ? "with textures, indexed" : "plain, indexed", 256, 28, 0, 1); bad |= run(loaded ? "with textures" : "plain", 1024, 28, 1, 0);
        geometry = 1; bad |= run(loaded ? "geometry with textures, indexed" : "geometry, indexed", 128, 28, 0, 1); bad |= run(loaded ? "geometry with textures" : "geometry", 128, 28, 1, 0); geometry = 0;
    }
    loaded = 0;
    static const char *parts[] = {"integer", "fractional_odd", "fractional_even", "pow2"}, *facts[] = {"1", "2", "3", "5.5", "7", "8", "33", "1+h*32"}, *nas[] = {"1", "4", "8"};
    for (quad = 0; quad < 2; quad++) for (int i = 0; i < 4; i++) for (int j = 0; j < 8; j++) for (int k = 0; k < 3; k++) {
        char q[32], t[64]; sprintf(q, "\"%s\"", parts[i]); sprintf(t, "%s %s %s, %s values", quad ? "quad" : "tri", parts[i], facts[j], nas[k]); part = q; fact = facts[j]; maxf = "33"; na = nas[k]; bad |= run(t, 32, 28, 0, 1);
    }
    static const char *some[] = {STR(HIDDEN(pid)) "?0:5", STR(HIDDEN(pid)) "?0:33", STR(HIDDEN(pid)) "?-1:1+h*32", STR(HIDDEN(pid)) "?asfloat(0x7fc00000):5"};
    for (hide = 1, quad = 0; quad < 2; quad++) for (int i = 0; i < 2; i++) for (int j = 0; j < 4; j++) for (int cols = 32; cols <= 1024; cols *= 32) {
        char q[32], t[64]; sprintf(q, "\"%s\"", parts[i]); sprintf(t, "%s %s, some hidden %d, %d", quad ? "quad" : "tri", parts[i], j, cols); part = q; fact = some[j]; maxf = "33"; na = "8"; bad |= run(t, cols, 28, 0, 1);
    }
    // Many smaller draws in a row, also from a command list: AMD hangs when one command buffer has too many of them.
    for (int i = 0; i < 20; i++) { deferred = i & 1; separate = 1; part = "\"integer\""; fact = some[3]; quad = 0; bad |= run(deferred ? "separate draws, deferred" : "separate draws", 1024, 28, 0, 1); }
    separate = deferred = 0;
    // Neighbours of different detail: AMD mixes up their corners when one draw is too large.
    static const char *mix[] = {"(pid%2)?3:5", "(pid%2)?1:5", "1+pid%5", "(pid/8%2)?1:5", "33", "(pid%2)?3:33"}; static const int shape[][2] = {{32, 28}, {32, 56}, {64, 28}, {200, 100}, {1024, 28}};
    for (hide = 0, quad = 0; quad < 2; quad++) for (int i = 0; i < 6; i++) for (int j = 0; j < 5; j++) {
        char t[64]; sprintf(t, "%s mixed %s, %dx%d", quad ? "quad" : "tri", mix[i], shape[j][0], shape[j][1]); part = "\"integer\""; fact = mix[i]; na = j & 1 ? "8" : "1"; bad |= run(t, shape[j][0], shape[j][1], 0, 1);
    }
    return bad;
}
