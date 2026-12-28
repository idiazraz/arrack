/* What a scene switch does: loader threads fill, check and free GPU memory on their own queues while another thread draws. About 12 s, light GPU work. */
#define COBJMACROS
#define INITGUID
#include <windows.h>
#include <d3d11.h>
#include <d3d12.h>
#include <d3dcompiler.h>
#include <stdio.h>
#include <stdlib.h>
static ID3D12Device *d; static volatile LONG stop, bad, rounds, frames, made;
#define CK(x) do { HRESULT h_ = (x); if (FAILED(h_)) { printf("FAIL %s %08lx\n", #x, h_); InterlockedIncrement(&bad); stop = 1; return 0; } } while (0)
typedef struct { ID3D12CommandQueue *q; ID3D12CommandAllocator *a; ID3D12GraphicsCommandList *l; ID3D12Fence *f; UINT64 v; HANDLE e; } C;
static int make(C *c, int type) { D3D12_COMMAND_QUEUE_DESC qd = {type}; c->v = 0; c->e = CreateEventA(0, 0, 0, 0);
    CK(ID3D12Device_CreateCommandQueue(d, &qd, &IID_ID3D12CommandQueue, (void **)&c->q)); CK(ID3D12Device_CreateCommandAllocator(d, type, &IID_ID3D12CommandAllocator, (void **)&c->a));
    CK(ID3D12Device_CreateCommandList(d, 0, type, c->a, NULL, &IID_ID3D12GraphicsCommandList, (void **)&c->l)); CK(ID3D12Device_CreateFence(d, 0, 0, &IID_ID3D12Fence, (void **)&c->f)); return 1; }
static int go(C *c) { CK(ID3D12GraphicsCommandList_Close(c->l)); ID3D12CommandQueue_ExecuteCommandLists(c->q, 1, (ID3D12CommandList **)&c->l); ID3D12CommandQueue_Signal(c->q, c->f, ++c->v); ID3D12Fence_SetEventOnCompletion(c->f, c->v, c->e);
    if (WaitForSingleObject(c->e, 5000)) { printf("FAIL work didn't finish\n"); ExitProcess(3); } ID3D12CommandAllocator_Reset(c->a); ID3D12GraphicsCommandList_Reset(c->l, c->a, NULL); return 1; }
static ID3D12Resource *res(int heap, int dim, UINT64 w, UINT h, UINT mips, int fmt, int state, int flags) { D3D12_HEAP_PROPERTIES hp = {heap}; D3D12_RESOURCE_DESC rd = {dim, 0, w, h, 1, mips, fmt, {1, 0}, dim == D3D12_RESOURCE_DIMENSION_BUFFER ? D3D12_TEXTURE_LAYOUT_ROW_MAJOR : D3D12_TEXTURE_LAYOUT_UNKNOWN, flags};
    ID3D12Resource *r = 0; HRESULT hr = ID3D12Device_CreateCommittedResource(d, &hp, 0, &rd, state, NULL, &IID_ID3D12Resource, (void **)&r); if (FAILED(hr)) { printf("FAIL create %08lx\n", hr); InterlockedIncrement(&bad); stop = 1; } else InterlockedIncrement(&made); return r; }
#define BUF(h, n, s) res(h, D3D12_RESOURCE_DIMENSION_BUFFER, n, 1, 1, 0, s, 0)
static void bar(C *c, ID3D12Resource *r, int a, int b) { D3D12_RESOURCE_BARRIER x = {0}; x.Transition.pResource = r; x.Transition.Subresource = ~0u; x.Transition.StateBefore = a; x.Transition.StateAfter = b; ID3D12GraphicsCommandList_ResourceBarrier(c->l, 1, &x); }
static DWORD WINAPI load(void *p) { UINT id = (UINT)(UINT_PTR)p, rnd = id * 7919 + 1; C c; if (!make(&c, id & 1 ? D3D12_COMMAND_LIST_TYPE_COPY : D3D12_COMMAND_LIST_TYPE_DIRECT)) return 0;
    enum { K = 24 }; const UINT S = 1 << 19; ID3D12Resource *up = BUF(D3D12_HEAP_TYPE_UPLOAD, S * K, D3D12_RESOURCE_STATE_GENERIC_READ), *dn = BUF(D3D12_HEAP_TYPE_READBACK, S * K, D3D12_RESOURCE_STATE_COPY_DEST); DWORD *u, *r; if (!up || !dn) return 0; CK(ID3D12Resource_Map(up, 0, NULL, (void **)&u)); CK(ID3D12Resource_Map(dn, 0, NULL, (void **)&r));
    while (!stop) { ID3D12Resource *g[K], *t[K]; UINT n[K], tag = InterlockedIncrement(&rounds) << 8;
        for (int i = 0; i < K; i++) { rnd = rnd * 1103515245 + 12345; n[i] = 256 + (rnd >> 8) % (S - 256) / 256 * 256; for (UINT k = 0; k < n[i] / 4; k += 64) u[i * (S / 4) + k] = tag + i + k; if (!(g[i] = BUF(D3D12_HEAP_TYPE_DEFAULT, n[i], D3D12_RESOURCE_STATE_COPY_DEST))) return 0;
            int rt = i % 6 == 0; if (!(t[i] = res(D3D12_HEAP_TYPE_DEFAULT, D3D12_RESOURCE_DIMENSION_TEXTURE2D, 64 << (rnd >> 20) % 4, 64 << (rnd >> 24) % 4, 1, DXGI_FORMAT_R8G8B8A8_UNORM, D3D12_RESOURCE_STATE_COMMON, rt ? D3D12_RESOURCE_FLAG_ALLOW_RENDER_TARGET : 0))) return 0; }
        for (int i = 0; i < K; i++) ID3D12GraphicsCommandList_CopyBufferRegion(c.l, g[i], 0, up, i * S, n[i]);
        for (int i = 0; i < K; i++) { bar(&c, g[i], D3D12_RESOURCE_STATE_COPY_DEST, D3D12_RESOURCE_STATE_COPY_SOURCE); ID3D12GraphicsCommandList_CopyBufferRegion(c.l, dn, i * S, g[i], 0, n[i]); }
        if (!go(&c)) return 0;
        for (int i = 0; i < K; i++) { UINT w = 0; for (UINT k = 0; k < n[i] / 4; k += 64) w += r[i * (S / 4) + k] != tag + i + k; if (w && InterlockedIncrement(&bad) < 5) printf("FAIL loader %u: %u wrong values in buffer %d\n", id, w, i); }
        for (int i = 0; i < K; i++) { ID3D12Resource_Release(g[i]); ID3D12Resource_Release(t[i]); } }
    return 0; }
static const char src[] = "float4 vs(uint i:SV_VertexID):SV_Position{return float4(float2((i<<1)&2,i&2)*2-1,0,1);} float4 ps():SV_Target{return 1;} RWStructuredBuffer<uint> u:register(u0); [numthreads(16,1,1)] void cs(uint3 i:SV_DispatchThreadID){u[i.x]=i.x;}";
#define P(b) ID3D10Blob_GetBufferPointer(b), ID3D10Blob_GetBufferSize(b)
static DWORD WINAPI draw(void *p) { C c; if (!make(&c, 0)) return 0;
    D3D12_ROOT_PARAMETER rp = {D3D12_ROOT_PARAMETER_TYPE_UAV}; D3D12_ROOT_SIGNATURE_DESC sd = {1, &rp}; ID3DBlob *b, *e, *vb, *pb, *kb; ID3D12RootSignature *rs; ID3D12PipelineState *ps, *cs; CK(D3D12SerializeRootSignature(&sd, D3D_ROOT_SIGNATURE_VERSION_1, &b, &e)); CK(d->lpVtbl->CreateRootSignature(d, 0, P(b), &IID_ID3D12RootSignature, (void **)&rs));
    CK(D3DCompile(src, sizeof src - 1, 0, 0, 0, "vs", "vs_5_0", 0, 0, &vb, &e)); CK(D3DCompile(src, sizeof src - 1, 0, 0, 0, "ps", "ps_5_0", 0, 0, &pb, &e)); CK(D3DCompile(src, sizeof src - 1, 0, 0, 0, "cs", "cs_5_0", 0, 0, &kb, &e));
    D3D12_GRAPHICS_PIPELINE_STATE_DESC g = {rs, {P(vb)}, {P(pb)}}; g.BlendState.RenderTarget[0].RenderTargetWriteMask = 15; g.SampleMask = ~0u; g.RasterizerState.FillMode = D3D12_FILL_MODE_SOLID; g.RasterizerState.CullMode = D3D12_CULL_MODE_NONE; g.PrimitiveTopologyType = D3D12_PRIMITIVE_TOPOLOGY_TYPE_TRIANGLE; g.NumRenderTargets = 1; g.RTVFormats[0] = DXGI_FORMAT_R8G8B8A8_UNORM; g.SampleDesc.Count = 1; CK(ID3D12Device_CreateGraphicsPipelineState(d, &g, &IID_ID3D12PipelineState, (void **)&ps));
    D3D12_COMPUTE_PIPELINE_STATE_DESC k = {rs, {P(kb)}}; CK(ID3D12Device_CreateComputePipelineState(d, &k, &IID_ID3D12PipelineState, (void **)&cs)); ID3D12Resource *ub = res(D3D12_HEAP_TYPE_DEFAULT, D3D12_RESOURCE_DIMENSION_BUFFER, 4096, 1, 1, 0, D3D12_RESOURCE_STATE_UNORDERED_ACCESS, D3D12_RESOURCE_FLAG_ALLOW_UNORDERED_ACCESS); if (!ub) return 0; D3D12_DESCRIPTOR_HEAP_DESC hd = {D3D12_DESCRIPTOR_HEAP_TYPE_RTV, 1}; ID3D12DescriptorHeap *h; CK(ID3D12Device_CreateDescriptorHeap(d, &hd, &IID_ID3D12DescriptorHeap, (void **)&h)); D3D12_CPU_DESCRIPTOR_HANDLE v; h->lpVtbl->GetCPUDescriptorHandleForHeapStart(h, &v);
    while (!stop) { ID3D12Resource *t[4]; for (int i = 0; i < 4; i++) { if (!(t[i] = res(D3D12_HEAP_TYPE_DEFAULT, D3D12_RESOURCE_DIMENSION_TEXTURE2D, 256, 256, 1, DXGI_FORMAT_R8G8B8A8_UNORM, D3D12_RESOURCE_STATE_RENDER_TARGET, D3D12_RESOURCE_FLAG_ALLOW_RENDER_TARGET))) return 0; ID3D12Device_CreateRenderTargetView(d, t[i], NULL, v); float col[4] = {1, 0, 0, 1}; ID3D12GraphicsCommandList_ClearRenderTargetView(c.l, v, col, 0, NULL); D3D12_VIEWPORT vp = {0, 0, 256, 256, 0, 1}; ID3D12GraphicsCommandList_RSSetViewports(c.l, 1, &vp); ID3D12GraphicsCommandList_OMSetRenderTargets(c.l, 1, &v, FALSE, NULL);
            D3D12_RECT sc = {0, 0, 256, 256}; ID3D12GraphicsCommandList_RSSetScissorRects(c.l, 1, &sc); ID3D12GraphicsCommandList_SetPipelineState(c.l, ps); ID3D12GraphicsCommandList_SetGraphicsRootSignature(c.l, rs); ID3D12GraphicsCommandList_IASetPrimitiveTopology(c.l, D3D_PRIMITIVE_TOPOLOGY_TRIANGLELIST); ID3D12GraphicsCommandList_DrawInstanced(c.l, 3, 1, 0, 0);
            ID3D12GraphicsCommandList_SetPipelineState(c.l, cs); ID3D12GraphicsCommandList_SetComputeRootSignature(c.l, rs); ID3D12GraphicsCommandList_SetComputeRootUnorderedAccessView(c.l, 0, ID3D12Resource_GetGPUVirtualAddress(ub)); ID3D12GraphicsCommandList_Dispatch(c.l, 4, 1, 1); }
        if (!go(&c)) return 0; for (int i = 0; i < 4; i++) ID3D12Resource_Release(t[i]); InterlockedIncrement(&frames); }
    return 0; }
static DWORD WINAPI eleven(void *p) { int n = 0; while (!stop) { ID3D11Device *e = 0; ID3D11DeviceContext *x = 0; HRESULT h = D3D11CreateDevice(NULL, D3D_DRIVER_TYPE_HARDWARE, 0, 0, NULL, 0, D3D11_SDK_VERSION, &e, NULL, &x); if (FAILED(h)) { printf("FAIL d3d11 %08lx\n", h); bad++; return 0; }
        if (n & 1) { float c[4] = {0}; D3D11_TEXTURE2D_DESC td = {64, 64, 1, 1, DXGI_FORMAT_R8G8B8A8_UNORM, {1, 0}, 0, D3D11_BIND_RENDER_TARGET}; ID3D11Texture2D *t; ID3D11RenderTargetView *v; ID3D11Device_CreateTexture2D(e, &td, NULL, &t); ID3D11Device_CreateRenderTargetView(e, (ID3D11Resource *)t, NULL, &v); ID3D11DeviceContext_ClearRenderTargetView(x, v, c); ID3D11RenderTargetView_Release(v); ID3D11Texture2D_Release(t); }
        ID3D11DeviceContext_Release(x); ID3D11Device_Release(e); n++; Sleep(300); } printf("info %d DX11 devices opened and closed\n", n); return 0; }
int main(void) { setvbuf(stdout, NULL, _IONBF, 0); char *w = getenv("PARTS"); if (!w) w = "ld1"; if (FAILED(D3D12CreateDevice(NULL, D3D_FEATURE_LEVEL_11_0, &IID_ID3D12Device, (void **)&d))) return 1; HANDLE t[6]; int n = 0;
    if (strchr(w, 'l')) for (int i = 0; i < 4; i++) t[n++] = CreateThread(0, 0, load, (void *)(UINT_PTR)(i + 1), 0, 0); if (strchr(w, 'd')) t[n++] = CreateThread(0, 0, draw, 0, 0, 0); if (strchr(w, '1')) t[n++] = CreateThread(0, 0, eleven, 0, 0, 0);
    for (int i = 0; i < 120 && !stop; i++) Sleep(100); stop = 1; WaitForMultipleObjects(n, t, TRUE, 6000); printf("%s scene switch (%s): %ld rounds, %ld frames, %ld resources, %ld problems\n", bad ? "FAIL" : "ok  ", w, rounds, frames, made, bad); return !!bad; }
