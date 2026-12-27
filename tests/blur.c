/* Draws 64x64 pixels with a game's blur shader and a chosen blur size, and prints the time and a checksum.
 *   blur.exe shader.cso size [draws]     draws: repeat it to measure the cost, 900 is about one 2560x1440 screen
 * Without the loop limit in our d3d11.dll a huge size hangs the GPU for the whole Mac: only use one with it on. */
#define COBJMACROS
#include <windows.h>
#include <d3d11.h>
#include <d3dcompiler.h>
#include <stdio.h>
#include <stdlib.h>
#define N 64
#define CK(x) do { HRESULT h_ = (x); if (FAILED(h_)) { printf("FAIL %s %08lx\n", #x, h_); return 1; } } while (0)
static const char src[] = "struct O{float4 p:SV_Position;float4 a:TEXCOORD0;float4 b:TEXCOORD1;float3 c:TEXCOORD2;nointerpolation uint4 d:TEXCOORD3;float4 e:TEXCOORD4;};"
 "O vs(uint i:SV_VertexID){O o;float2 u=float2((i<<1)&2,i&2);o.p=float4(u*float2(2,-2)+float2(-1,1),0,1);o.a=0;o.b=float4(u,u);o.c=float3(u,0);o.d=uint4(0,0,0,6);o.e=1;return o;}";
int main(int argc, char **argv) {
    setvbuf(stdout, NULL, _IONBF, 0); float size = atof(argv[2]);
    static char code[1 << 20]; FILE *f = fopen(argv[1], "rb"); if (!f) { puts("FAIL no shader"); return 1; } size_t len = fread(code, 1, sizeof code, f); fclose(f);
    ID3D11Device *d; ID3D11DeviceContext *c; CK(D3D11CreateDevice(NULL, D3D_DRIVER_TYPE_HARDWARE, NULL, 0, NULL, 0, D3D11_SDK_VERSION, &d, NULL, &c));
    ID3DBlob *b, *e = NULL; if (FAILED(D3DCompile(src, sizeof src - 1, NULL, NULL, NULL, "vs", "vs_4_0", 0, 0, &b, &e))) { puts(e ? (char *)ID3D10Blob_GetBufferPointer(e) : "FAIL compile"); return 1; }
    ID3D11VertexShader *vs; ID3D11PixelShader *ps; CK(ID3D11Device_CreateVertexShader(d, ID3D10Blob_GetBufferPointer(b), ID3D10Blob_GetBufferSize(b), NULL, &vs)); CK(ID3D11Device_CreatePixelShader(d, code, len, NULL, &ps));
    static float cb[2048][4]; cb[0][0] = 8; cb[7][2] = -1; cb[1][0] = cb[1][1] = cb[1][2] = cb[1][3] = 1;   // brush data at 8, no colour matrix
    cb[8][0] = size; cb[8][1] = 1.f / N; cb[8][2] = 0; for (int i = 0; i < 4; i++) cb[9][i] = -1;                          // blur size and direction, no clamping
    D3D11_BUFFER_DESC bd = {sizeof cb, D3D11_USAGE_DEFAULT, D3D11_BIND_CONSTANT_BUFFER}; D3D11_SUBRESOURCE_DATA sd = {cb}; ID3D11Buffer *buf; CK(ID3D11Device_CreateBuffer(d, &bd, &sd, &buf));
    static DWORD px[N * N]; for (int i = 0; i < N * N; i++) px[i] = 0xff000000 | (((i % N) / 8 + i / N / 8) & 1 ? 0xe0a040 : 0x102030);
    D3D11_TEXTURE2D_DESC td = {N, N, 1, 1, DXGI_FORMAT_R8G8B8A8_UNORM, {1, 0}, D3D11_USAGE_DEFAULT, D3D11_BIND_SHADER_RESOURCE}; sd.pSysMem = px; sd.SysMemPitch = N * 4;
    ID3D11Texture2D *in, *rt, *st; ID3D11ShaderResourceView *sv; ID3D11RenderTargetView *rv; CK(ID3D11Device_CreateTexture2D(d, &td, &sd, &in)); CK(ID3D11Device_CreateShaderResourceView(d, (ID3D11Resource *)in, NULL, &sv));
    td.BindFlags = D3D11_BIND_RENDER_TARGET; CK(ID3D11Device_CreateTexture2D(d, &td, NULL, &rt)); CK(ID3D11Device_CreateRenderTargetView(d, (ID3D11Resource *)rt, NULL, &rv));
    td.Usage = D3D11_USAGE_STAGING; td.BindFlags = 0; td.CPUAccessFlags = D3D11_CPU_ACCESS_READ; CK(ID3D11Device_CreateTexture2D(d, &td, NULL, &st));
    D3D11_SAMPLER_DESC smd = {D3D11_FILTER_MIN_MAG_MIP_LINEAR, 3, 3, 3, .MaxLOD = 1000, .MaxAnisotropy = 1, .ComparisonFunc = 1}; ID3D11SamplerState *sm; CK(ID3D11Device_CreateSamplerState(d, &smd, &sm));
    D3D11_RASTERIZER_DESC rd = {D3D11_FILL_SOLID, D3D11_CULL_NONE, .DepthClipEnable = TRUE}; ID3D11RasterizerState *rs; CK(ID3D11Device_CreateRasterizerState(d, &rd, &rs));
    ID3D11ShaderResourceView *svs[4] = {sv, sv, sv, sv}; ID3D11SamplerState *sms[4] = {sm, sm, sm, sm}; D3D11_VIEWPORT vp = {0, 0, N, N, 0, 1}; float black[4] = {0};
    ID3D11DeviceContext_ClearRenderTargetView(c, rv, black); ID3D11DeviceContext_OMSetRenderTargets(c, 1, &rv, NULL); ID3D11DeviceContext_RSSetViewports(c, 1, &vp); ID3D11DeviceContext_RSSetState(c, rs);
    ID3D11DeviceContext_IASetPrimitiveTopology(c, D3D11_PRIMITIVE_TOPOLOGY_TRIANGLELIST); ID3D11DeviceContext_VSSetShader(c, vs, NULL, 0); ID3D11DeviceContext_PSSetShader(c, ps, NULL, 0);
    ID3D11DeviceContext_PSSetConstantBuffers(c, 0, 1, &buf); ID3D11DeviceContext_PSSetShaderResources(c, 0, 4, svs); ID3D11DeviceContext_PSSetSamplers(c, 0, 4, sms);
    ID3D11DeviceContext_Draw(c, 3, 0); ID3D11DeviceContext_CopyResource(c, (ID3D11Resource *)st, (ID3D11Resource *)rt);
    LARGE_INTEGER q, t0, t1; QueryPerformanceFrequency(&q); D3D11_MAPPED_SUBRESOURCE m;
    if (argc > 3) { /* the first draw also builds the shader, so time the second one */
        CK(ID3D11DeviceContext_Map(c, (ID3D11Resource *)st, 0, D3D11_MAP_READ, 0, &m)); ID3D11DeviceContext_Unmap(c, (ID3D11Resource *)st, 0);
        for (int i = 0; i < atoi(argv[3]); i++) ID3D11DeviceContext_Draw(c, 3, 0); ID3D11DeviceContext_CopyResource(c, (ID3D11Resource *)st, (ID3D11Resource *)rt);
    }
    QueryPerformanceCounter(&t0); CK(ID3D11DeviceContext_Map(c, (ID3D11Resource *)st, 0, D3D11_MAP_READ, 0, &m)); QueryPerformanceCounter(&t1);
    unsigned h = 2166136261u, lit = 0; DWORD mid = 0; for (int y = 0; y < N; y++) for (int x = 0; x < N; x++) { DWORD p = ((DWORD *)((BYTE *)m.pData + y * m.RowPitch))[x]; h = (h ^ p) * 16777619; lit += !!p; if (x == 32 && y == 32) mid = p; }
    printf("size %g: pixels %08x, %u of %d drawn, middle %08lx, %.1f ms\n", size, h, lit, N * N, mid, (t1.QuadPart - t0.QuadPart) * 1000. / q.QuadPart); return 0;
}
