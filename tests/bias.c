/* Draws with a depth offset and reads the depth back. 24-bit depth counts the offset in fixed steps of 2^-24, float depth in steps that follow the depth. The view, the offset and the depth buffer change separately. */
#define COBJMACROS
#include <windows.h>
#include <d3d11.h>
#include <d3dcompiler.h>
#include <math.h>
#include <stdio.h>
#define N 16
#define CK(x) do { HRESULT h_ = (x); if (FAILED(h_)) { printf("FAIL %s %08lx\n", #x, h_); return 1; } } while (0)
#define P(b) ID3D10Blob_GetBufferPointer(b), ID3D10Blob_GetBufferSize(b)
static const char src[] = "cbuffer C:register(b0){float4 z;} Texture2D<float> t:register(t0); float4 vs(uint v:SV_VertexID):SV_Position{float2 c=float2(v==1?3:-1,v==2?3:-1); return float4(c,z.x+z.y*c.x,1);}"
    "float4 vf(uint v:SV_VertexID):SV_Position{return float4(v==2?3:-1,v==1?3:-1,0,1);} float ps(float4 p:SV_Position):SV_Target{return t.Load(int3(p.xy,0));}";
static ID3D11Device *d; static ID3D11DeviceContext *c;
static ID3DBlob *sh(const char *fn, const char *t) { ID3DBlob *b = NULL, *e = NULL; if (FAILED(D3DCompile(src, sizeof src - 1, NULL, NULL, NULL, fn, t, 0, 0, &b, &e))) printf("FAIL %s\n", e ? (char *)ID3D10Blob_GetBufferPointer(e) : fn); return b; }
int main(void) {
    static const struct { const char *name; DXGI_FORMAT tex, dsv, srv; int unorm; } F[] = {{"24-bit", DXGI_FORMAT_R24G8_TYPELESS, DXGI_FORMAT_D24_UNORM_S8_UINT, DXGI_FORMAT_R24_UNORM_X8_TYPELESS, 24}, {"float", DXGI_FORMAT_R32_TYPELESS, DXGI_FORMAT_D32_FLOAT, DXGI_FORMAT_R32_FLOAT, 0},
        {"float+stencil", DXGI_FORMAT_R32G8X24_TYPELESS, DXGI_FORMAT_D32_FLOAT_S8X24_UINT, DXGI_FORMAT_R32_FLOAT_X8X24_TYPELESS, 0}, {"16-bit", DXGI_FORMAT_R16_TYPELESS, DXGI_FORMAT_D16_UNORM, DXGI_FORMAT_R16_UNORM, 16}};
    static const struct { float z, dz; int bias; float slope, clamp, lo, hi; } T[] = {{.75, 0, 0, 0, 0, 0, 1}, {.75, 0, 1000, 0, 0, 0, 1}, {.75, 0, -1000, 0, 0, 0, 1}, {.3, 0, 1000, 0, 0, 0, 1}, {.01, 0, 1000, 0, 0, 0, 1}, {.01, 0, -1000, 0, 0, 0, 1}, {.0005, 0, 1000, 0, 0, 0, 1}, {.0005, 0, 0, 0, 0, 0, 1},
        {.0005, 0, 30, 0, 0, 0, 1}, {.0005, 0, 100000, 0, .0001, 0, 1}, {.5, 0, -100000, 0, -.001, 0, 1}, {.5, .1, 0, 2, 0, 0, 1}, {.25, .01, 500, 2, 0, 0, 1}, {.5, 0, 1000, 0, 0, .25, .5}, {.01, 0, 1000, 0, 0, .1, 0}, {.0005, 0, 1000, 0, 0, 0, 1}};
    int bad = 0; setvbuf(stdout, NULL, _IONBF, 0); CK(D3D11CreateDevice(NULL, D3D_DRIVER_TYPE_HARDWARE, NULL, 0, NULL, 0, D3D11_SDK_VERSION, &d, NULL, &c));
    ID3D11VertexShader *vs, *vf; ID3D11PixelShader *ps; ID3DBlob *b; CK((b = sh("vs", "vs_5_0")) ? S_OK : E_FAIL); CK(d->lpVtbl->CreateVertexShader(d, P(b), NULL, &vs)); CK((b = sh("vf", "vs_5_0")) ? S_OK : E_FAIL); CK(d->lpVtbl->CreateVertexShader(d, P(b), NULL, &vf)); CK((b = sh("ps", "ps_5_0")) ? S_OK : E_FAIL); CK(d->lpVtbl->CreatePixelShader(d, P(b), NULL, &ps));
    D3D11_BUFFER_DESC bd = {16, D3D11_USAGE_DEFAULT, D3D11_BIND_CONSTANT_BUFFER}; ID3D11Buffer *cb; CK(ID3D11Device_CreateBuffer(d, &bd, NULL, &cb)); ID3D11DeviceContext_VSSetConstantBuffers(c, 0, 1, &cb);
    D3D11_TEXTURE2D_DESC td = {N, N, 1, 1, DXGI_FORMAT_R32_FLOAT, {1, 0}, D3D11_USAGE_DEFAULT, D3D11_BIND_RENDER_TARGET}; ID3D11Texture2D *out, *st; ID3D11RenderTargetView *rt; CK(ID3D11Device_CreateTexture2D(d, &td, NULL, &out)); CK(ID3D11Device_CreateRenderTargetView(d, (ID3D11Resource *)out, NULL, &rt));
    td.Usage = D3D11_USAGE_STAGING; td.BindFlags = 0; td.CPUAccessFlags = D3D11_CPU_ACCESS_READ; CK(ID3D11Device_CreateTexture2D(d, &td, NULL, &st));
    D3D11_DEPTH_STENCIL_DESC dd = {TRUE, D3D11_DEPTH_WRITE_MASK_ALL, D3D11_COMPARISON_ALWAYS}, no = {0}; ID3D11DepthStencilState *on, *off; CK(ID3D11Device_CreateDepthStencilState(d, &dd, &on)); no.DepthFunc = D3D11_COMPARISON_ALWAYS; CK(ID3D11Device_CreateDepthStencilState(d, &no, &off));
    ID3D11DepthStencilView *dv[4]; ID3D11ShaderResourceView *sv[4], *none = NULL;
    for (int f = 0; f < 4; f++) {
        D3D11_TEXTURE2D_DESC t = {N, N, 1, 1, F[f].tex, {1, 0}, D3D11_USAGE_DEFAULT, D3D11_BIND_DEPTH_STENCIL | D3D11_BIND_SHADER_RESOURCE}; ID3D11Texture2D *x; CK(ID3D11Device_CreateTexture2D(d, &t, NULL, &x));
        D3D11_DEPTH_STENCIL_VIEW_DESC v = {F[f].dsv, D3D11_DSV_DIMENSION_TEXTURE2D}; CK(ID3D11Device_CreateDepthStencilView(d, (ID3D11Resource *)x, &v, &dv[f])); D3D11_SHADER_RESOURCE_VIEW_DESC s = {F[f].srv, D3D11_SRV_DIMENSION_TEXTURE2D}; s.Texture2D.MipLevels = 1; CK(ID3D11Device_CreateShaderResourceView(d, (ID3D11Resource *)x, &s, &sv[f]));
    }
    ID3D11DeviceContext_IASetPrimitiveTopology(c, D3D11_PRIMITIVE_TOPOLOGY_TRIANGLELIST); float lo = -1, hi = -1;
    for (int i = 0; i < ARRAYSIZE(T); i++) {
        D3D11_RASTERIZER_DESC rd = {D3D11_FILL_SOLID, D3D11_CULL_NONE, FALSE, T[i].bias, T[i].clamp, T[i].slope, TRUE}; ID3D11RasterizerState *rs; CK(ID3D11Device_CreateRasterizerState(d, &rd, &rs)); ID3D11DeviceContext_RSSetState(c, rs);
        if (T[i].lo != lo || T[i].hi != hi) { D3D11_VIEWPORT vp = {0, 0, N, N, lo = T[i].lo, hi = T[i].hi}; ID3D11DeviceContext_RSSetViewports(c, 1, &vp); }
        float z[4] = {T[i].z, T[i].dz}; ID3D11DeviceContext_UpdateSubresource(c, (ID3D11Resource *)cb, 0, NULL, z, 0, 0); ID3D11DeviceContext_OMSetDepthStencilState(c, on, 0); ID3D11DeviceContext_VSSetShader(c, vs, NULL, 0); ID3D11DeviceContext_PSSetShader(c, NULL, NULL, 0);
        for (int f = 0; f < 4; f++) { ID3D11DeviceContext_ClearDepthStencilView(c, dv[f], D3D11_CLEAR_DEPTH, 0, 0); ID3D11DeviceContext_OMSetRenderTargets(c, 0, NULL, dv[f]); ID3D11DeviceContext_Draw(c, 3, 0); }
        ID3D11DeviceContext_RSSetState(c, NULL); ID3D11DeviceContext_OMSetDepthStencilState(c, off, 0); ID3D11DeviceContext_VSSetShader(c, vf, NULL, 0); ID3D11DeviceContext_PSSetShader(c, ps, NULL, 0);
        for (int f = 0; f < 4; f++) {
            ID3D11DeviceContext_OMSetRenderTargets(c, 1, &rt, NULL); ID3D11DeviceContext_PSSetShaderResources(c, 0, 1, &sv[f]); ID3D11DeviceContext_Draw(c, 3, 0); ID3D11DeviceContext_PSSetShaderResources(c, 0, 1, &none);
            ID3D11DeviceContext_CopyResource(c, (ID3D11Resource *)st, (ID3D11Resource *)out); D3D11_MAPPED_SUBRESOURCE m; CK(ID3D11DeviceContext_Map(c, (ID3D11Resource *)st, 0, D3D11_MAP_READ, 0, &m));
            double zmid = lo + (hi - lo) * (T[i].z + T[i].dz * (1.0 / N)), top = lo + (hi - lo) * (T[i].z + 3 * T[i].dz), low = lo + (hi - lo) * (T[i].z - T[i].dz), big = fmax(top, low);   // pixel N/2 has its centre at 1/N
            double unit = F[f].unorm ? ldexp(1, -F[f].unorm) : ldexp(1, (int)floor(log2(big)) - 23), off = T[i].bias * unit + T[i].slope * fabs(T[i].dz * (hi - lo)) * 2 / N;
            if (T[i].clamp > 0) off = fmin(off, T[i].clamp); if (T[i].clamp < 0) off = fmax(off, T[i].clamp);
            double want = fmin(fmax(lo, hi), fmax(fmin(lo, hi), zmid + off)), got = ((float *)((BYTE *)m.pData + N / 2 * m.RowPitch))[N / 2], tol = F[f].unorm == 16 ? 1.01 / 65535 : ldexp(1, -23); ID3D11DeviceContext_Unmap(c, (ID3D11Resource *)st, 0);
            // The offset may be a step off, more is a wrong unit.
            int ok = fabs(got - want) <= tol + fabs(off) * .002; bad |= !ok; printf("%s %-13s depth %g slope %g offset %d x%g limit %g range %g-%g: moved %.4g, expected %.4g\n", ok ? "ok  " : "FAIL", F[f].name, T[i].z, T[i].dz, T[i].bias, T[i].slope, T[i].clamp, lo, hi, got - zmid, want - zmid);
        }
        ID3D11RasterizerState_Release(rs);
    }
    return bad;
}
