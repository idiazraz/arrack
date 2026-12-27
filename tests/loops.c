/* Runs a compute shader whose loop count comes from a constant buffer, and checks that huge counts stop at the limit in our d3d11.dll. */
#define COBJMACROS
#include <windows.h>
#include <d3d11.h>
#include <d3dcompiler.h>
#include <stdio.h>
#define CK(x) do { HRESULT h_ = (x); if (FAILED(h_)) { printf("FAIL %s %08lx\n", #x, h_); return 1; } } while (0)
static const char src[] = "cbuffer c:register(b0){uint4 pad;uint n;int m;} RWByteAddressBuffer o:register(u0);"
 "[numthreads(1,1,1)] void u(){uint s=0;[loop]for(uint i=0;i<n;i++)s=s*3+i;o.Store(0,s);}"
 "[numthreads(1,1,1)] void s(){uint s=0;[loop]for(int i=0;i<m;i++)s=s*3+i;o.Store(0,s);}";
/* Wine's compiler writes "mov t, i; ige t, t, cb; if_nz t; break; endif", games have "ige t, i, cb; breakc_nz t": turn one into the other. */
static DWORD one(DWORD t) { return (t & ~0xfffu) | 0xa | (t & 0x30); } /* swizzled operand to a single component */
static int as_games_do(DWORD *t, size_t n) {
    for (size_t i = 0; i + 21 < n; i++) {
        if (t[i] != 0x01000030 || t[i + 1] != 0x05000036 || (t[i + 6] & 0xff0007ff) != (0x08000000 | (t[i + 6] & 0x7ff)) || (t[i + 14] & 0x7ff) != 0x1f || (t[i + 17] & 0x7ff) != 2) continue;
        DWORD o[20]; memcpy(o, t + i + 1, sizeof o); /* mov 5, compare 8, if 3, break 1, endif 1 */
        DWORD *w = t + i + 1; memcpy(w, o + 5, 8 * 4); w[3] = one(o[3]); w[4] = o[4]; w[5] = one(w[5]); w[8] = 0x03040003; w[9] = one(o[14]); w[10] = o[15];
        for (int k = 11; k < 18; k++) w[k] = 0x0100003a; /* nop */
        return 1;
    }
    return 0;
}
static UINT expect(UINT n) { UINT s = 0; for (UINT i = 0; i < n; i++) s = s * 3 + i; return s; }
int main(void) {
    ID3D11Device *d; ID3D11DeviceContext *c; setvbuf(stdout, NULL, _IONBF, 0); int bad = 0;
    CK(D3D11CreateDevice(NULL, D3D_DRIVER_TYPE_HARDWARE, NULL, 0, NULL, 0, D3D11_SDK_VERSION, &d, NULL, &c));
    D3D11_BUFFER_DESC cd = {32, D3D11_USAGE_DYNAMIC, D3D11_BIND_CONSTANT_BUFFER, D3D11_CPU_ACCESS_WRITE}, ud = {16, D3D11_USAGE_DEFAULT, D3D11_BIND_UNORDERED_ACCESS, 0, D3D11_RESOURCE_MISC_BUFFER_ALLOW_RAW_VIEWS}, sd = {16, D3D11_USAGE_STAGING, 0, D3D11_CPU_ACCESS_READ};
    ID3D11Buffer *cb, *ub, *sb; CK(ID3D11Device_CreateBuffer(d, &cd, NULL, &cb)); CK(ID3D11Device_CreateBuffer(d, &ud, NULL, &ub)); CK(ID3D11Device_CreateBuffer(d, &sd, NULL, &sb));
    D3D11_UNORDERED_ACCESS_VIEW_DESC vd = {DXGI_FORMAT_R32_TYPELESS, D3D11_UAV_DIMENSION_BUFFER}; vd.Buffer.NumElements = 4; vd.Buffer.Flags = D3D11_BUFFER_UAV_FLAG_RAW; ID3D11UnorderedAccessView *v; CK(ID3D11Device_CreateUnorderedAccessView(d, (ID3D11Resource *)ub, &vd, &v));
    /* 100000 rounds are harmless without a limit too; never use a much bigger number here */
    static const UINT n[] = {0, 1, 7, 511, 512, 513, 100000};
    for (int k = 0; k < 2; k++) {
        ID3DBlob *b, *e = NULL; if (FAILED(D3DCompile(src, sizeof src - 1, NULL, NULL, NULL, k ? "s" : "u", "cs_5_0", 0, 0, &b, &e))) { puts(e ? (char *)ID3D10Blob_GetBufferPointer(e) : "FAIL compile"); return 1; }
        if (!as_games_do(ID3D10Blob_GetBufferPointer(b), ID3D10Blob_GetBufferSize(b) / 4)) { puts("FAIL loop not found"); return 1; }
        ID3D11ComputeShader *cs; CK(ID3D11Device_CreateComputeShader(d, ID3D10Blob_GetBufferPointer(b), ID3D10Blob_GetBufferSize(b), NULL, &cs)); ID3D11DeviceContext_CSSetShader(c, cs, NULL, 0);
        ID3D11DeviceContext_CSSetUnorderedAccessViews(c, 0, 1, &v, NULL); ID3D11DeviceContext_CSSetConstantBuffers(c, 0, 1, &cb);
        for (int i = 0; i < (int)ARRAYSIZE(n); i++) {
            D3D11_MAPPED_SUBRESOURCE m; CK(ID3D11DeviceContext_Map(c, (ID3D11Resource *)cb, 0, D3D11_MAP_WRITE_DISCARD, 0, &m)); UINT *p = m.pData; memset(p, 0, 32); p[4] = p[5] = n[i]; ID3D11DeviceContext_Unmap(c, (ID3D11Resource *)cb, 0);
            ID3D11DeviceContext_Dispatch(c, 1, 1, 1); ID3D11DeviceContext_CopyResource(c, (ID3D11Resource *)sb, (ID3D11Resource *)ub);
            CK(ID3D11DeviceContext_Map(c, (ID3D11Resource *)sb, 0, D3D11_MAP_READ, 0, &m)); UINT got = *(UINT *)m.pData, want = expect(min(n[i], 512)); ID3D11DeviceContext_Unmap(c, (ID3D11Resource *)sb, 0);
            printf("%s %s limit %u: %08x, expected %08x\n", got == want ? "ok  " : "FAIL", k ? "signed" : "unsigned", n[i], got, want); bad |= got != want;
        }
    }
    return bad;
}
