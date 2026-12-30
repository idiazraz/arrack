/* D3D11 promises that an empty slot reads as zeros with size 0, that writes to it vanish, and that reading or writing
 * past the end of a buffer gives zeros or nothing. DXMT used address 0 for all of these, a page fault that can hang an
 * AMD card. Wine's shader compiler can't build these, so empty.h holds them compiled: "empty.exe dump > tests/empty.h"
 * with Microsoft's d3dcompiler_47.dll beside it makes it again. Compute shaders write what they saw to a buffer; words of a neighbour must stay untouched. */
#define COBJMACROS
#include <windows.h>
#include <d3d11.h>
#include <d3dcompiler.h>
#include <stdio.h>
#define CK(x) do { HRESULT h_ = (x); if (FAILED(h_)) { printf("FAIL %s %08lx\n", #x, h_); return 1; } } while (0)
#define N 16
#define FULL 0xffffffffu
static const char head[] =
"RWStructuredBuffer<uint> o:register(u0); RWByteAddressBuffer w:register(u1); struct S{uint a,b,c,d;}; RWStructuredBuffer<S> sw:register(u2); cbuffer K:register(b0){uint far; uint one; uint z0,z1;};"
"SamplerState ss:register(s0); SamplerComparisonState sc:register(s1);";
static const struct { const char *name, *decl, *body; UINT want[N]; } T[] = {
 {"sizes of empty images", "Texture1D a:register(t0); Texture1DArray b:register(t1); Texture2D c:register(t2); Texture2DArray d:register(t3); Texture2DMS<float4> e:register(t4); Texture2DMSArray<float4> f:register(t5); TextureCube g:register(t6); TextureCubeArray h:register(t7); Texture3D i:register(t8); Buffer<float4> j:register(t9); ByteAddressBuffer k:register(t10); StructuredBuffer<S> l:register(t11);",
  "uint x,y,z,m; a.GetDimensions(0,x,m); o[0]=x+m; b.GetDimensions(0,x,y,m); o[1]=x+y+m; c.GetDimensions(0,x,y,m); o[2]=x+y+m; d.GetDimensions(0,x,y,z,m); o[3]=x+y+z+m; e.GetDimensions(x,y,z); o[4]=x+y+z; f.GetDimensions(x,y,z,m); o[5]=x+y+z+m; g.GetDimensions(0,x,y,m); o[6]=x+y+m; h.GetDimensions(0,x,y,z,m); o[7]=x+y+z+m; i.GetDimensions(0,x,y,z,m); o[8]=x+y+z+m; j.GetDimensions(x); o[9]=x; k.GetDimensions(x); o[10]=x; l.GetDimensions(x,y); o[11]=x;", {0}},
 {"reads of empty images", "Texture1D a:register(t0); Texture1DArray b:register(t1); Texture2D c:register(t2); Texture2DArray d:register(t3); Texture2DMS<float4> e:register(t4); Texture2DMSArray<float4> f:register(t5); TextureCube g:register(t6); TextureCubeArray h:register(t7); Texture3D i:register(t8); Buffer<float4> j:register(t9); ByteAddressBuffer k:register(t10); StructuredBuffer<S> l:register(t11); Texture2D<uint4> m:register(t12); Texture2D n:register(t13); TextureCube q:register(t14);",
  "float4 p=float4(.3,.6,one,2); o[0]=asuint(dot(a.SampleLevel(ss,p.x,0),1)); o[1]=asuint(dot(b.SampleLevel(ss,p.xz,0),1)); o[2]=asuint(dot(c.SampleLevel(ss,p.xy,3),1)); o[3]=asuint(dot(d.SampleLevel(ss,p.xyw,0),1)); o[4]=asuint(dot(e.Load(int2(0,0),2),1)); o[5]=asuint(dot(f.Load(int3(0,0,0),1),1)); o[6]=asuint(dot(g.SampleLevel(ss,p.xyz,0),1)); o[7]=asuint(dot(h.SampleLevel(ss,p,0),1)); o[8]=asuint(dot(i.SampleLevel(ss,p.xyz,0),1)); o[9]=asuint(dot(j[one],1)); o[10]=k.Load(4*one)+k.Load(far); o[11]=l[one].c+l[far].a; o[12]=dot(m.Load(int3(0,0,0)),1); o[13]=asuint(n.SampleCmpLevelZero(sc,p.xy,.5)); o[14]=asuint(q.SampleCmpLevelZero(sc,p.xyz,.5)); o[15]=asuint(dot(c.Load(int3(0,0,0)),1));", {0}},
 {"reads past the end", "", "o[0]=w.Load(far); o[1]=w.Load(64); o[2]=dot(w.Load4(far*4),1); o[3]=sw[far].d; o[4]=sw[4].a; o[5]=o[far]; o[6]=w.Load(0); o[7]=sw[1].b; o[8]=w.Load(60); o[9]=w.Load(0xfffffffc);", {0, 0, 0, 0, 0, 0, FULL, FULL, FULL}},
 {"writes past the end", "", "w.Store(far,1); w.Store4(64,uint4(1,2,3,4)); w.Store(0xfffffffc,1); S s={1,2,3,4}; sw[far]=s; sw[4]=s; o[far]=5; o[16]=6; o[0]=7;", {7}},
 {"atomics past the end", "", "uint v; w.InterlockedAdd(far,1,v); o[0]=v; w.InterlockedMax(64,9,v); o[1]=v; w.InterlockedCompareExchange(far,0,3,v); o[2]=v; InterlockedOr(sw[far].b,1,v); o[3]=v; InterlockedExchange(sw[4].a,1,v); o[4]=v; w.InterlockedAdd(0,2,v); o[5]=v; o[6]=w.Load(0); w.InterlockedAdd(0,-2);", {0, 0, 0, 0, 0, FULL, 1}},
};
struct code { UINT size; const BYTE *data; };
#if __has_include("empty.h")
#include "empty.h"
#else
static const struct code codes[16];
#endif
static int at, dump; static struct code made[16];
static ID3D11Device *d; static ID3D11DeviceContext *c;
static int run(const char *name, const char *decl, const char *body, const UINT *want, int counters) {
    static char src[8192]; sprintf(src, "%s%s [numthreads(1,1,1)] void main(){%s}", counters ? "RWStructuredBuffer<uint> o:register(u0); struct S{uint a,b,c,d;}; cbuffer K:register(b0){uint far; uint one; uint z0,z1;};" : head, decl, body);
    if (dump) {
        ID3DBlob *b = NULL, *e = NULL; if (FAILED(D3DCompile(src, strlen(src), NULL, NULL, NULL, "main", "cs_5_0", D3DCOMPILE_OPTIMIZATION_LEVEL3, 0, &b, &e))) { fprintf(stderr, "FAIL %s: %s\n", name, e ? (char *)ID3D10Blob_GetBufferPointer(e) : "compile"); return 1; }
        CK(D3DStripShader(ID3D10Blob_GetBufferPointer(b), ID3D10Blob_GetBufferSize(b), D3DCOMPILER_STRIP_REFLECTION_DATA | D3DCOMPILER_STRIP_DEBUG_INFO, &e)); made[at] = (struct code){ID3D10Blob_GetBufferSize(e), ID3D10Blob_GetBufferPointer(e)};
        printf("/* %s */ static const BYTE code%d[] = {", name, at); for (UINT i = 0; i < made[at].size; i++) printf("%s%u", i ? "," : "", made[at].data[i]); printf("};\n"); at++; return 0;
    }
    struct code k5 = codes[at++]; ID3D11ComputeShader *cs; CK(d->lpVtbl->CreateComputeShader(d, k5.data, k5.size, NULL, &cs));
    ID3D11Buffer *out, *raw, *str, *st, *cb; ID3D11UnorderedAccessView *u[3]; UINT fill[N]; for (int i = 0; i < N; i++) fill[i] = FULL;
    D3D11_BUFFER_DESC bd = {N * 4, D3D11_USAGE_DEFAULT, D3D11_BIND_UNORDERED_ACCESS, 0, D3D11_RESOURCE_MISC_BUFFER_STRUCTURED, 4}; UINT zero[N] = {0}; D3D11_SUBRESOURCE_DATA sd = {zero};
    CK(ID3D11Device_CreateBuffer(d, &bd, &sd, &out)); CK(ID3D11Device_CreateUnorderedAccessView(d, (ID3D11Resource *)out, NULL, &u[0])); sd.pSysMem = fill; bd.StructureByteStride = 16;
    CK(ID3D11Device_CreateBuffer(d, &bd, &sd, &str)); CK(ID3D11Device_CreateUnorderedAccessView(d, (ID3D11Resource *)str, NULL, &u[2])); bd.StructureByteStride = 0; bd.MiscFlags = D3D11_RESOURCE_MISC_BUFFER_ALLOW_RAW_VIEWS;
    CK(ID3D11Device_CreateBuffer(d, &bd, &sd, &raw)); D3D11_UNORDERED_ACCESS_VIEW_DESC ud = {DXGI_FORMAT_R32_TYPELESS, D3D11_UAV_DIMENSION_BUFFER, .Buffer = {0, N, D3D11_BUFFER_UAV_FLAG_RAW}}; CK(ID3D11Device_CreateUnorderedAccessView(d, (ID3D11Resource *)raw, &ud, &u[1]));
    UINT k[4] = {0x3f800000, 1}; D3D11_BUFFER_DESC kd = {16, D3D11_USAGE_DEFAULT, D3D11_BIND_CONSTANT_BUFFER}; sd.pSysMem = k; CK(ID3D11Device_CreateBuffer(d, &kd, &sd, &cb));
    D3D11_BUFFER_DESC rd = {N * 4, D3D11_USAGE_STAGING, 0, D3D11_CPU_ACCESS_READ}; CK(ID3D11Device_CreateBuffer(d, &rd, NULL, &st));
    ID3D11DeviceContext_ClearState(c); ID3D11DeviceContext_CSSetShader(c, cs, NULL, 0); ID3D11DeviceContext_CSSetConstantBuffers(c, 0, 1, &cb); ID3D11DeviceContext_CSSetUnorderedAccessViews(c, 0, counters ? 1 : 3, u, NULL); ID3D11DeviceContext_Dispatch(c, 1, 1, 1);
    int bad = 0; ID3D11Buffer *look[3] = {out, raw, str}; char seen[256] = ""; int n = 0;
    for (int i = 0; i < 3; i++) {
        D3D11_MAPPED_SUBRESOURCE m; ID3D11DeviceContext_CopyResource(c, (ID3D11Resource *)st, (ID3D11Resource *)look[i]); CK(ID3D11DeviceContext_Map(c, (ID3D11Resource *)st, 0, D3D11_MAP_READ, 0, &m));
        for (int j = 0; j < N; j++) { UINT v = ((UINT *)m.pData)[j]; if (v != (i ? FULL : want[j])) { bad = 1; if (n < 200) n += sprintf(seen + n, " %c%d=%x", "orw"[i], j, v); } }
        ID3D11DeviceContext_Unmap(c, (ID3D11Resource *)st, 0);
    }
    printf("%s %s%s\n", bad ? "FAIL" : "ok  ", name, seen); return bad;
}
int main(int argc, char **argv) {
    dump = argc > 1;
    int bad = 0; setvbuf(stdout, NULL, _IONBF, 0); CK(D3D11CreateDevice(NULL, D3D_DRIVER_TYPE_HARDWARE, NULL, 0, NULL, 0, D3D11_SDK_VERSION, &d, NULL, &c));
    for (int i = 0; i < (int)(sizeof T / sizeof *T); i++) bad |= run(T[i].name, T[i].decl, T[i].body, T[i].want, 0);
    static const UINT writes[N] = {1, 0, 1}, counts[N] = {1, 0, 2}, sized[N] = {0};  // the compiler answers o[2] from the value just written
    bad |= run("writes and atomics on empty outputs", "RWTexture2D<uint> a:register(u1); RWTexture2DArray<float4> b:register(u2); RWTexture3D<float4> e:register(u3); RWBuffer<uint> f:register(u4); RWByteAddressBuffer g:register(u5); RWStructuredBuffer<S> h:register(u6);",
        "uint v; a[uint2(0,0)]=3; a[uint2(far,9)]=3; InterlockedAdd(a[uint2(0,0)],1,v); b[uint3(0,0,0)]=1; b[uint3(5,far,1)]=1; e[uint3(0,0,0)]=1; f[0]=2; f[far]=2; InterlockedAdd(f[one],1,v); g.Store4(0,1); g.Store(far,1); g.InterlockedAdd(0,1,v); o[1]=v; h[0].b=1; h[far].c=1; o[2]=h[0].b+g.Load(0); o[0]=1;", writes, 1);
    bad |= run("counters of empty outputs", "AppendStructuredBuffer<S> a:register(u1); ConsumeStructuredBuffer<S> b:register(u2); RWStructuredBuffer<S> e:register(u3);",
        "S s={1,2,3,4}; a.Append(s); a.Append(s); S q=b.Consume(); o[1]=q.a+q.d; uint i=e.IncrementCounter(); e[i]=s; o[2]=e[i].b; o[0]=1;", counts, 1);
    bad |= run("sizes of empty outputs", "RWTexture2D<uint> a:register(u1); RWTexture2DArray<float4> b:register(u2); RWTexture3D<float4> e:register(u3); RWBuffer<uint> f:register(u4); RWByteAddressBuffer g:register(u5);",
        "uint x,y,z; a.GetDimensions(x,y); o[0]=x+y; b.GetDimensions(x,y,z); o[1]=x+y+z; e.GetDimensions(x,y,z); o[2]=x+y+z; f.GetDimensions(x); o[3]=x; g.GetDimensions(x); o[4]=x;", sized, 1);
    if (dump) { printf("static const struct code codes[] = {"); for (int i = 0; i < at; i++) printf("{sizeof code%d, code%d},", i, i); printf("};\n"); }
    return bad;
}
