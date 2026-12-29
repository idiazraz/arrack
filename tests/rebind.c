/* Four things DXMT kept from an earlier call:
 * 1. A slot that first held a read-only image, then one that can be drawn into, wasn't emptied when that image became the target.
 * 2. Tessellated and geometry shader draws kept reading 16-bit indices after a switch to 32-bit ones, and the reverse.
 * 3. A new input layout that reads other vertex buffer slots used the list of buffers made for the previous layout.
 * 4. Turning depth on without a pixel shader kept a pipeline that draws nothing.
 * Empty vertex buffer slots, textures and buffers also have to read as zeros. */
#define COBJMACROS
#include <windows.h>
#include <d3d11.h>
#include <d3dcompiler.h>
#include <stdio.h>
#define CK(x) do { HRESULT h_ = (x); if (FAILED(h_)) { printf("FAIL %s %08lx\n", #x, h_); return 1; } } while (0)
#define P(b) ID3D10Blob_GetBufferPointer(b), ID3D10Blob_GetBufferSize(b)
#define COL 64
static const char src[] =
"struct V{float4 p:SV_Position;}; struct C{float e[3]:SV_TessFactor; float n:SV_InsideTessFactor;};"
"V vs(uint v:SV_VertexID){uint q=v/6,k=v%6; float2 c=float2(k==1||k==2||k==4,k==2||k==4||k==5); V o; o.p=float4((q+c.x)/4*2-1,1-c.y*2,0,1); return o;}"
"C cf(InputPatch<V,3> p){C c; c.e[0]=c.e[1]=c.e[2]=c.n=2; return c;}"
"[domain(\"tri\")][partitioning(\"integer\")][outputtopology(\"triangle_cw\")][outputcontrolpoints(3)][patchconstantfunc(\"cf\")] V hs(InputPatch<V,3> p,uint i:SV_OutputControlPointID){return p[i];}"
"[domain(\"tri\")] V ds(C c,float3 b:SV_DomainLocation,const OutputPatch<V,3> p){V o; o.p=p[0].p*b.x+p[1].p*b.y+p[2].p*b.z; return o;}"
"[maxvertexcount(3)] void gs(triangle V p[3],inout TriangleStream<V> s){for(int i=0;i<3;i++) s.Append(p[i]);}"
"float4 ps():SV_Target{return 1;}"
"struct L{float4 p:SV_Position; float4 c:COLOR;}; L lvs(float2 p:POSITION,float4 c:COLOR){L o; o.p=float4(p,0,1); o.c=c; return o;} float4 lps(L i):SV_Target{return i.c;}"
"Texture2D t2:register(t0); Texture2DArray ta:register(t0); TextureCube tc:register(t0); Texture3D t3:register(t0); Buffer<float4> tb:register(t0); StructuredBuffer<float4> ts:register(t0); SamplerState ss:register(s0); SamplerComparisonState sc:register(s1);"
"float4 e0(L i):SV_Target{return t2.Sample(ss,i.p.xy/64);} float4 e1(L i):SV_Target{return ta.Sample(ss,float3(i.p.xy/64,1));} float4 e2(L i):SV_Target{return tc.Sample(ss,float3(i.p.xy/64,1));} float4 e3(L i):SV_Target{return t3.Sample(ss,i.p.xyx/64);}"
"float4 e4(L i):SV_Target{return tb.Load(i.p.x);} float4 e5(L i):SV_Target{return ts[i.p.x];} float4 e6(L i):SV_Target{return t2.SampleCmpLevelZero(sc,i.p.xy/64,.5);} float4 e7(L i):SV_Target{return t2.Load(int3(i.p.xy,0));}";
static ID3D11Device *d; static ID3D11DeviceContext *c;
static ID3DBlob *sh(const char *fn, const char *t) { ID3DBlob *b = NULL, *e = NULL; if (FAILED(D3DCompile(src, sizeof src - 1, NULL, NULL, NULL, fn, t, 0, 0, &b, &e))) printf("FAIL %s\n", e ? (char *)ID3D10Blob_GetBufferPointer(e) : fn); return b; }
static int say(int ok, const char *what) { printf("%s %s\n", ok ? "ok  " : "FAIL", what); return !ok; }

static int slots(void) {
    ID3D11Texture2D *plain, *draw; ID3D11ShaderResourceView *vp, *vd, *got; ID3D11RenderTargetView *rt; ID3D11UnorderedAccessView *ua, *noua = NULL; ID3D11RenderTargetView *nort = NULL; int bad = 0;
    D3D11_TEXTURE2D_DESC td = {4, 4, 1, 1, DXGI_FORMAT_R8G8B8A8_UNORM, {1, 0}, D3D11_USAGE_DEFAULT, D3D11_BIND_SHADER_RESOURCE}; CK(ID3D11Device_CreateTexture2D(d, &td, NULL, &plain));
    td.BindFlags |= D3D11_BIND_RENDER_TARGET | D3D11_BIND_UNORDERED_ACCESS; CK(ID3D11Device_CreateTexture2D(d, &td, NULL, &draw));
    CK(ID3D11Device_CreateShaderResourceView(d, (ID3D11Resource *)plain, NULL, &vp)); CK(ID3D11Device_CreateShaderResourceView(d, (ID3D11Resource *)draw, NULL, &vd));
    CK(ID3D11Device_CreateRenderTargetView(d, (ID3D11Resource *)draw, NULL, &rt)); CK(ID3D11Device_CreateUnorderedAccessView(d, (ID3D11Resource *)draw, NULL, &ua));
    for (int first = 0; first < 2; first++) {
        if (first) ID3D11DeviceContext_PSSetShaderResources(c, 0, 1, &vp);
        ID3D11DeviceContext_PSSetShaderResources(c, 0, 1, &vd); ID3D11DeviceContext_OMSetRenderTargets(c, 1, &rt, NULL); ID3D11DeviceContext_PSGetShaderResources(c, 0, 1, &got);
        bad |= say(!got, first ? "target leaves its slot, after a read-only image" : "target leaves its slot"); if (got) ID3D11ShaderResourceView_Release(got);
        ID3D11DeviceContext_ClearState(c);
        if (first) ID3D11DeviceContext_CSSetShaderResources(c, 0, 1, &vp);
        ID3D11DeviceContext_CSSetShaderResources(c, 0, 1, &vd); ID3D11DeviceContext_CSSetUnorderedAccessViews(c, 0, 1, &ua, NULL); ID3D11DeviceContext_CSGetShaderResources(c, 0, 1, &got);
        bad |= say(!got, first ? "compute output leaves its slot, after a read-only image" : "compute output leaves its slot"); if (got) ID3D11ShaderResourceView_Release(got);
        ID3D11DeviceContext_ClearState(c);
    }
    // The other way round: a read-only image that replaced a drawable one has to stay.
    ID3D11DeviceContext_PSSetShaderResources(c, 0, 1, &vd); ID3D11DeviceContext_PSSetShaderResources(c, 0, 1, &vp); ID3D11DeviceContext_OMSetRenderTargets(c, 1, &rt, NULL); ID3D11DeviceContext_PSGetShaderResources(c, 0, 1, &got);
    bad |= say(got == vp, "read-only image stays"); if (got) ID3D11ShaderResourceView_Release(got);
    ID3D11DeviceContext_OMSetRenderTargets(c, 1, &nort, NULL); ID3D11DeviceContext_CSSetUnorderedAccessViews(c, 0, 1, &noua, NULL); ID3D11DeviceContext_ClearState(c); return bad;
}

/* Four columns, each its own draw: s = 16-bit, l = 32-bit, n = no indices. */
static int indices(const char *order, int tess) {
    static ID3D11VertexShader *vs; static ID3D11HullShader *hs; static ID3D11DomainShader *ds; static ID3D11GeometryShader *gs; static ID3D11PixelShader *ps; static ID3D11Buffer *b16, *b32; static ID3D11Texture2D *rtt, *st; static ID3D11RenderTargetView *rv; static ID3D11RasterizerState *rs;
    if (!vs) {
        ID3DBlob *b; CK((b = sh("vs", "vs_5_0")) ? S_OK : E_FAIL); CK(d->lpVtbl->CreateVertexShader(d, P(b), NULL, &vs)); CK((b = sh("hs", "hs_5_0")) ? S_OK : E_FAIL); CK(d->lpVtbl->CreateHullShader(d, P(b), NULL, &hs));
        CK((b = sh("ds", "ds_5_0")) ? S_OK : E_FAIL); CK(d->lpVtbl->CreateDomainShader(d, P(b), NULL, &ds)); CK((b = sh("gs", "gs_5_0")) ? S_OK : E_FAIL); CK(d->lpVtbl->CreateGeometryShader(d, P(b), NULL, &gs)); CK((b = sh("ps", "ps_5_0")) ? S_OK : E_FAIL); CK(d->lpVtbl->CreatePixelShader(d, P(b), NULL, &ps));
        static WORD i16[256]; static DWORD i32[256]; for (int i = 0; i < 24; i++) i16[i] = i32[i] = i;   // larger than needed, so a wrong read stays inside
        D3D11_BUFFER_DESC bd = {sizeof i16, D3D11_USAGE_DEFAULT, D3D11_BIND_INDEX_BUFFER}; D3D11_SUBRESOURCE_DATA sd = {i16}; CK(ID3D11Device_CreateBuffer(d, &bd, &sd, &b16)); bd.ByteWidth = sizeof i32; sd.pSysMem = i32; CK(ID3D11Device_CreateBuffer(d, &bd, &sd, &b32));
        D3D11_TEXTURE2D_DESC td = {COL * 4, COL, 1, 1, DXGI_FORMAT_R8G8B8A8_UNORM, {1, 0}, D3D11_USAGE_DEFAULT, D3D11_BIND_RENDER_TARGET}; CK(ID3D11Device_CreateTexture2D(d, &td, NULL, &rtt)); CK(ID3D11Device_CreateRenderTargetView(d, (ID3D11Resource *)rtt, NULL, &rv));
        td.Usage = D3D11_USAGE_STAGING; td.BindFlags = 0; td.CPUAccessFlags = D3D11_CPU_ACCESS_READ; CK(ID3D11Device_CreateTexture2D(d, &td, NULL, &st));
        D3D11_RASTERIZER_DESC rd = {D3D11_FILL_SOLID, D3D11_CULL_NONE, .DepthClipEnable = TRUE}; CK(ID3D11Device_CreateRasterizerState(d, &rd, &rs));
    }
    float black[4] = {0}; D3D11_VIEWPORT vp = {0, 0, COL * 4, COL, 0, 1}; ID3D11DeviceContext_ClearState(c); ID3D11DeviceContext_ClearRenderTargetView(c, rv, black); ID3D11DeviceContext_OMSetRenderTargets(c, 1, &rv, NULL); ID3D11DeviceContext_RSSetViewports(c, 1, &vp); ID3D11DeviceContext_RSSetState(c, rs);
    ID3D11DeviceContext_VSSetShader(c, vs, NULL, 0); ID3D11DeviceContext_PSSetShader(c, ps, NULL, 0);
    if (tess) { ID3D11DeviceContext_HSSetShader(c, hs, NULL, 0); ID3D11DeviceContext_DSSetShader(c, ds, NULL, 0); } else ID3D11DeviceContext_GSSetShader(c, gs, NULL, 0);
    ID3D11DeviceContext_IASetPrimitiveTopology(c, tess ? D3D11_PRIMITIVE_TOPOLOGY_3_CONTROL_POINT_PATCHLIST : D3D11_PRIMITIVE_TOPOLOGY_TRIANGLELIST);
    for (int k = 0; k < 4; k++) {
        if (order[k] == 'n') { vp.TopLeftX = k * COL; ID3D11DeviceContext_RSSetViewports(c, 1, &vp); ID3D11DeviceContext_Draw(c, 6, 0); vp.TopLeftX = 0; ID3D11DeviceContext_RSSetViewports(c, 1, &vp); continue; }  // without indices, SV_VertexID always starts at 0
        ID3D11DeviceContext_IASetIndexBuffer(c, order[k] == 's' ? b16 : b32, order[k] == 's' ? DXGI_FORMAT_R16_UINT : DXGI_FORMAT_R32_UINT, 0); ID3D11DeviceContext_DrawIndexed(c, 6, k * 6, 0);
    }
    ID3D11DeviceContext_CopyResource(c, (ID3D11Resource *)st, (ID3D11Resource *)rtt); D3D11_MAPPED_SUBRESOURCE m; CK(ID3D11DeviceContext_Map(c, (ID3D11Resource *)st, 0, D3D11_MAP_READ, 0, &m));
    char what[96]; int bad = 0, n = sprintf(what, "%s draws %s, missing per column:", tess ? "tessellated" : "geometry shader", order);
    for (int k = 0; k < 4; k++) { int miss = 0; for (int y = 0; y < COL; y++) for (int x = 0; x < COL; x++) miss += !((BYTE *)m.pData)[y * m.RowPitch + (k * COL + x) * 4]; n += sprintf(what + n, " %d%%", miss * 100 / (COL * COL)); bad |= miss > COL * COL / 100; }
    ID3D11DeviceContext_Unmap(c, (ID3D11Resource *)st, 0); return say(!bad, what);
}
/* Four columns with the same vertex shader and buffers. Layout a takes its colour from slot 1 (red), b from slot 2 (green).
 * Every slot holds a real buffer of the same size, so a wrong list gives a wrong colour, never a bad address. */
static int layouts(const char *order) {
    static ID3D11VertexShader *vs; static ID3D11PixelShader *ps; static ID3D11InputLayout *il[2]; static ID3D11Buffer *vb[3]; static ID3D11Texture2D *rtt, *st; static ID3D11RenderTargetView *rv; static ID3D11RasterizerState *rs;
    if (!vs) {
        ID3DBlob *b; CK((b = sh("lps", "ps_5_0")) ? S_OK : E_FAIL); CK(d->lpVtbl->CreatePixelShader(d, P(b), NULL, &ps)); CK((b = sh("lvs", "vs_5_0")) ? S_OK : E_FAIL); CK(d->lpVtbl->CreateVertexShader(d, P(b), NULL, &vs));
        for (int i = 0; i < 2; i++) { D3D11_INPUT_ELEMENT_DESC e[2] = {{"POSITION", 0, DXGI_FORMAT_R32G32_FLOAT, 0, 0, D3D11_INPUT_PER_VERTEX_DATA, 0}, {"COLOR", 0, DXGI_FORMAT_R32G32B32A32_FLOAT, i + 1, 0, D3D11_INPUT_PER_VERTEX_DATA, 0}}; CK(d->lpVtbl->CreateInputLayout(d, e, 2, P(b), &il[i])); }
        static float v[3][24][4]; float (*pos)[2] = (float (*)[2])v[0];
        for (int i = 0; i < 24; i++) { int k = i % 6; pos[i][0] = (i / 6 + (k == 1 || k == 2 || k == 4)) / 2.f - 1; pos[i][1] = (k == 2 || k == 4 || k == 5) ? -1 : 1; v[1][i][0] = v[2][i][1] = v[1][i][3] = v[2][i][3] = 1; }
        for (int i = 0; i < 3; i++) { D3D11_BUFFER_DESC bd = {sizeof v[i], D3D11_USAGE_DEFAULT, D3D11_BIND_VERTEX_BUFFER}; D3D11_SUBRESOURCE_DATA sd = {v[i]}; CK(ID3D11Device_CreateBuffer(d, &bd, &sd, &vb[i])); }
        D3D11_TEXTURE2D_DESC td = {COL * 4, COL, 1, 1, DXGI_FORMAT_R8G8B8A8_UNORM, {1, 0}, D3D11_USAGE_DEFAULT, D3D11_BIND_RENDER_TARGET}; CK(ID3D11Device_CreateTexture2D(d, &td, NULL, &rtt)); CK(ID3D11Device_CreateRenderTargetView(d, (ID3D11Resource *)rtt, NULL, &rv));
        td.Usage = D3D11_USAGE_STAGING; td.BindFlags = 0; td.CPUAccessFlags = D3D11_CPU_ACCESS_READ; CK(ID3D11Device_CreateTexture2D(d, &td, NULL, &st));
        D3D11_RASTERIZER_DESC rd = {D3D11_FILL_SOLID, D3D11_CULL_NONE, .DepthClipEnable = TRUE}; CK(ID3D11Device_CreateRasterizerState(d, &rd, &rs));
    }
    float black[4] = {0}; UINT stride[3] = {8, 16, 16}, off[3] = {0}; D3D11_VIEWPORT vp = {0, 0, COL * 4, COL, 0, 1};
    ID3D11DeviceContext_ClearState(c); ID3D11DeviceContext_ClearRenderTargetView(c, rv, black); ID3D11DeviceContext_OMSetRenderTargets(c, 1, &rv, NULL); ID3D11DeviceContext_RSSetViewports(c, 1, &vp); ID3D11DeviceContext_RSSetState(c, rs);
    ID3D11DeviceContext_VSSetShader(c, vs, NULL, 0); ID3D11DeviceContext_PSSetShader(c, ps, NULL, 0); ID3D11DeviceContext_IASetPrimitiveTopology(c, D3D11_PRIMITIVE_TOPOLOGY_TRIANGLELIST); ID3D11DeviceContext_IASetVertexBuffers(c, 0, 3, vb, stride, off);
    for (int k = 0; k < 4; k++) { ID3D11DeviceContext_IASetInputLayout(c, il[order[k] - 'a']); ID3D11DeviceContext_Draw(c, 6, k * 6); }
    ID3D11DeviceContext_CopyResource(c, (ID3D11Resource *)st, (ID3D11Resource *)rtt); D3D11_MAPPED_SUBRESOURCE m; CK(ID3D11DeviceContext_Map(c, (ID3D11Resource *)st, 0, D3D11_MAP_READ, 0, &m));
    char what[96]; int bad = 0, n = sprintf(what, "layouts %s, wrong per column:", order);
    for (int k = 0; k < 4; k++) { int wrong = 0; for (int y = 0; y < COL; y++) for (int x = 0; x < COL; x++) { BYTE *p = (BYTE *)m.pData + y * m.RowPitch + (k * COL + x) * 4; int g = order[k] == 'b'; wrong += p[g] != 255 || p[!g]; } n += sprintf(what + n, " %d%%", wrong * 100 / (COL * COL)); bad |= wrong > COL * COL / 100; }
    ID3D11DeviceContext_Unmap(c, (ID3D11Resource *)st, 0); return say(!bad, what);
}
/* Four columns drawn without a pixel shader, d = depth off, e = depth on. A farther white draw then shows only where nothing was stored. */
static int depth(const char *order) {
    ID3D11VertexShader *vs; ID3D11PixelShader *ps; ID3D11Texture2D *rtt, *st, *dt; ID3D11RenderTargetView *rv; ID3D11DepthStencilView *dv; ID3D11DepthStencilState *on, *off; ID3D11RasterizerState *rs; ID3DBlob *b;
    CK((b = sh("vs", "vs_5_0")) ? S_OK : E_FAIL); CK(d->lpVtbl->CreateVertexShader(d, P(b), NULL, &vs)); CK((b = sh("ps", "ps_5_0")) ? S_OK : E_FAIL); CK(d->lpVtbl->CreatePixelShader(d, P(b), NULL, &ps));
    D3D11_TEXTURE2D_DESC td = {COL * 4, COL, 1, 1, DXGI_FORMAT_R8G8B8A8_UNORM, {1, 0}, D3D11_USAGE_DEFAULT, D3D11_BIND_RENDER_TARGET}; CK(ID3D11Device_CreateTexture2D(d, &td, NULL, &rtt)); CK(ID3D11Device_CreateRenderTargetView(d, (ID3D11Resource *)rtt, NULL, &rv));
    td.Usage = D3D11_USAGE_STAGING; td.BindFlags = 0; td.CPUAccessFlags = D3D11_CPU_ACCESS_READ; CK(ID3D11Device_CreateTexture2D(d, &td, NULL, &st));
    td.Usage = D3D11_USAGE_DEFAULT; td.CPUAccessFlags = 0; td.BindFlags = D3D11_BIND_DEPTH_STENCIL; td.Format = DXGI_FORMAT_D24_UNORM_S8_UINT; CK(ID3D11Device_CreateTexture2D(d, &td, NULL, &dt)); CK(ID3D11Device_CreateDepthStencilView(d, (ID3D11Resource *)dt, NULL, &dv));
    D3D11_DEPTH_STENCIL_DESC dd = {TRUE, D3D11_DEPTH_WRITE_MASK_ALL, D3D11_COMPARISON_LESS}; CK(ID3D11Device_CreateDepthStencilState(d, &dd, &on)); dd.DepthEnable = FALSE; CK(ID3D11Device_CreateDepthStencilState(d, &dd, &off));
    D3D11_RASTERIZER_DESC rd = {D3D11_FILL_SOLID, D3D11_CULL_NONE, .DepthClipEnable = TRUE}; CK(ID3D11Device_CreateRasterizerState(d, &rd, &rs));
    float black[4] = {0}; D3D11_VIEWPORT vp = {0, 0, COL * 4, COL, .25f, .25f};
    ID3D11DeviceContext_ClearState(c); ID3D11DeviceContext_ClearRenderTargetView(c, rv, black); ID3D11DeviceContext_ClearDepthStencilView(c, dv, D3D11_CLEAR_DEPTH | D3D11_CLEAR_STENCIL, 1, 0); ID3D11DeviceContext_OMSetRenderTargets(c, 1, &rv, dv); ID3D11DeviceContext_RSSetState(c, rs);
    ID3D11DeviceContext_VSSetShader(c, vs, NULL, 0); ID3D11DeviceContext_IASetPrimitiveTopology(c, D3D11_PRIMITIVE_TOPOLOGY_TRIANGLELIST);
    for (int k = 0; k < 4; k++) { vp.TopLeftX = k * COL; ID3D11DeviceContext_RSSetViewports(c, 1, &vp); ID3D11DeviceContext_OMSetDepthStencilState(c, order[k] == 'e' ? on : off, 0); ID3D11DeviceContext_Draw(c, 6, 0); }
    vp.TopLeftX = 0; vp.MinDepth = vp.MaxDepth = .75f; ID3D11DeviceContext_RSSetViewports(c, 1, &vp); ID3D11DeviceContext_OMSetDepthStencilState(c, on, 0); ID3D11DeviceContext_PSSetShader(c, ps, NULL, 0); ID3D11DeviceContext_Draw(c, 24, 0);
    ID3D11DeviceContext_CopyResource(c, (ID3D11Resource *)st, (ID3D11Resource *)rtt); D3D11_MAPPED_SUBRESOURCE m; CK(ID3D11DeviceContext_Map(c, (ID3D11Resource *)st, 0, D3D11_MAP_READ, 0, &m));
    char what[96]; int bad = 0, n = sprintf(what, "depth only %s, wrong per column:", order);
    for (int k = 0; k < 4; k++) { int wrong = 0; for (int y = 0; y < COL; y++) for (int x = 0; x < COL; x++) wrong += ((BYTE *)m.pData)[y * m.RowPitch + (k * COL + x) * 4] != (order[k] == 'e' ? 0 : 255); n += sprintf(what + n, " %d%%", wrong * 100 / (COL * COL)); bad |= wrong > COL * COL / 100; }
    ID3D11DeviceContext_Unmap(c, (ID3D11Resource *)st, 0); return say(!bad, what);
}
/* Things that aren't there have to read as zeros. The target starts blue, so zeros show. */
static int empty(int kind) {
    static const char *name[] = {"image", "image array", "cube", "3D image", "typed buffer", "structured buffer", "shadow map", "image load", "vertex buffer", "vertex buffer read past its end"};
    char fn[3] = {'e', (char)('0' + kind)}; ID3D11VertexShader *vs; ID3D11PixelShader *ps; ID3D11InputLayout *il; ID3D11Buffer *vb[2]; ID3D11Texture2D *rtt, *st; ID3D11RenderTargetView *rv; ID3D11RasterizerState *rs; ID3DBlob *b;
    CK((b = sh(kind < 8 ? fn : "lps", "ps_5_0")) ? S_OK : E_FAIL); CK(d->lpVtbl->CreatePixelShader(d, P(b), NULL, &ps)); CK((b = sh("lvs", "vs_5_0")) ? S_OK : E_FAIL); CK(d->lpVtbl->CreateVertexShader(d, P(b), NULL, &vs));
    D3D11_INPUT_ELEMENT_DESC e[2] = {{"POSITION", 0, DXGI_FORMAT_R32G32_FLOAT, 0, 0, D3D11_INPUT_PER_VERTEX_DATA, 0}, {"COLOR", 0, DXGI_FORMAT_R32G32B32A32_FLOAT, 1, 0, D3D11_INPUT_PER_VERTEX_DATA, 0}}; CK(d->lpVtbl->CreateInputLayout(d, e, 2, P(b), &il));
    float pos[3][2] = {{-1, 1}, {3, 1}, {-1, -3}}, col[3][4] = {{1, 1, 1, 1}, {1, 1, 1, 1}, {1, 1, 1, 1}}; D3D11_BUFFER_DESC bd = {sizeof pos, D3D11_USAGE_DEFAULT, D3D11_BIND_VERTEX_BUFFER}; D3D11_SUBRESOURCE_DATA sd = {pos}; CK(ID3D11Device_CreateBuffer(d, &bd, &sd, &vb[0])); bd.ByteWidth = sizeof col; sd.pSysMem = col; CK(ID3D11Device_CreateBuffer(d, &bd, &sd, &vb[1]));
    D3D11_TEXTURE2D_DESC td = {COL, COL, 1, 1, DXGI_FORMAT_R8G8B8A8_UNORM, {1, 0}, D3D11_USAGE_DEFAULT, D3D11_BIND_RENDER_TARGET}; CK(ID3D11Device_CreateTexture2D(d, &td, NULL, &rtt)); CK(ID3D11Device_CreateRenderTargetView(d, (ID3D11Resource *)rtt, NULL, &rv));
    td.Usage = D3D11_USAGE_STAGING; td.BindFlags = 0; td.CPUAccessFlags = D3D11_CPU_ACCESS_READ; CK(ID3D11Device_CreateTexture2D(d, &td, NULL, &st));
    D3D11_RASTERIZER_DESC rd = {D3D11_FILL_SOLID, D3D11_CULL_NONE, .DepthClipEnable = TRUE}; CK(ID3D11Device_CreateRasterizerState(d, &rd, &rs));
    float blue[4] = {0, 0, 1, 1}; D3D11_VIEWPORT vp = {0, 0, COL, COL, 0, 1}; UINT stride[2] = {8, 16}, off[2] = {0, kind == 9 ? 4096 : 0}; if (kind == 8) vb[1] = NULL;
    ID3D11DeviceContext_ClearState(c); ID3D11DeviceContext_ClearRenderTargetView(c, rv, blue); ID3D11DeviceContext_OMSetRenderTargets(c, 1, &rv, NULL); ID3D11DeviceContext_RSSetViewports(c, 1, &vp); ID3D11DeviceContext_RSSetState(c, rs);
    ID3D11DeviceContext_VSSetShader(c, vs, NULL, 0); ID3D11DeviceContext_PSSetShader(c, ps, NULL, 0); ID3D11DeviceContext_IASetPrimitiveTopology(c, D3D11_PRIMITIVE_TOPOLOGY_TRIANGLELIST); ID3D11DeviceContext_IASetInputLayout(c, il); ID3D11DeviceContext_IASetVertexBuffers(c, 0, 2, vb, stride, off); ID3D11DeviceContext_Draw(c, 3, 0);
    ID3D11DeviceContext_CopyResource(c, (ID3D11Resource *)st, (ID3D11Resource *)rtt); D3D11_MAPPED_SUBRESOURCE m; CK(ID3D11DeviceContext_Map(c, (ID3D11Resource *)st, 0, D3D11_MAP_READ, 0, &m));
    int wrong = 0; for (int y = 0; y < COL; y++) for (int x = 0; x < COL; x++) wrong += ((DWORD *)((BYTE *)m.pData + y * m.RowPitch))[x] != 0; DWORD first = *(DWORD *)m.pData; ID3D11DeviceContext_Unmap(c, (ID3D11Resource *)st, 0);
    char what[96]; sprintf(what, "empty %s: %d%% wrong, first pixel %08lx", name[kind], wrong * 100 / (COL * COL), first); return say(!wrong, what);
}
int main(int argc, char **argv) {
    int bad = 0; setvbuf(stdout, NULL, _IONBF, 0);
    CK(D3D11CreateDevice(NULL, D3D_DRIVER_TYPE_HARDWARE, NULL, 0, NULL, 0, D3D11_SDK_VERSION, &d, NULL, &c));
    bad |= slots(); static const char *orders[] = {"ssss", "llll", "nnnn", "slsl", "lsls", "nsnl", "lnsn"};
    for (int t = 1; t >= 0; t--) for (int i = 0; i < 7; i++) bad |= indices(orders[i], t);
    static const char *lay[] = {"aaaa", "bbbb", "abab", "baba"}; for (int i = 0; i < 4; i++) bad |= layouts(lay[i]);
    static const char *dep[] = {"eeee", "dddd", "dede", "eded"}; for (int i = 0; i < 4; i++) bad |= depth(dep[i]);
    if (argc > 1) return bad;   // an older build can reset the graphics card below
    for (int i = 0; i < 10; i++) bad |= empty(i);
    return bad;
}
