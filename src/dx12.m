// DXMT for DX12 names whole heaps by calling useResource with usage 0; this turns that into useHeap.
#import <Metal/Metal.h>
#import <mach-o/dyld.h>
#import <objc/runtime.h>
#import <objc/message.h>
extern const void *_dyld_get_shared_cache_range(size_t *);
static void (*render_use)(id, SEL, id, MTLResourceUsage, MTLRenderStages);
static void (*compute_use)(id, SEL, id, MTLResourceUsage);
// Usage 0x100 means "resource" is a list of everything a pass needs. The driver searches all that a pass has named
// for each useResource, which gets slow with hundreds of them, so do the two things it then does directly.
// Low bits of each entry: 0 written, 1 only read, 2 heap.
enum { kResourceList = 0x100 };
extern void IOAccelResourceListAddResource(void *list, void *resource, uint32_t usage);
extern void MTLResourceListAddResource(void *list, id resource);
static bool lists_work; static SEL accel_list, keep_list; static Class texture_class; static ptrdiff_t texture_members;
static void name_one(id encoder, bool render, uint64_t entry) {
    id r = (id)(entry & ~3ull); MTLResourceUsage usage = (entry & 3) == 1 ? MTLResourceUsageRead : MTLResourceUsageRead | MTLResourceUsageWrite;
    if ((entry & 3) == 2) { if (render) [(id<MTLRenderCommandEncoder>)encoder useHeap:(id)r stages:MTLRenderStageVertex | MTLRenderStageFragment]; else [(id<MTLComputeCommandEncoder>)encoder useHeap:(id)r]; }
    else if (render) [(id<MTLRenderCommandEncoder>)encoder useResource:r usage:usage stages:MTLRenderStageVertex | MTLRenderStageFragment | MTLRenderStageObject | MTLRenderStageMesh];
    else [(id<MTLComputeCommandEncoder>)encoder useResource:r usage:usage];
}
static void name_all(id encoder, bool render, const uint64_t *list) {
    void *accel = NULL, *keep = NULL;
    if (lists_work) { id b = [encoder performSelector:@selector(commandBuffer)]; accel = ((void *(*)(id, SEL))objc_msgSend)(b, accel_list); keep = ((void *(*)(id, SEL))objc_msgSend)(b, keep_list); }
    // The driver also notes per pass whether anything is written and whether a texture may be compressed, so it gets
    // the first of each the normal way.
    bool written = false, compressed = false;
    for (uint64_t i = 1; i <= list[0]; i++) {
        uint64_t entry = list[i]; unsigned kind = entry & 3; char *r = (char *)(entry & ~3ull); bool slow = !accel || !keep;
        if (!kind && !written) slow = written = true;
        if (!slow && kind != 2 && object_getClass((id)r) == texture_class) {
            uint32_t flags = *(uint32_t *)(r + texture_members + 0x40);
            if (!render && (flags & 1u << 26)) slow = true; // compute work may need it unpacked first, which the driver does here
            else if (render && !compressed && (flags & 1u << 31)) slow = compressed = true;
        }
        if (!slow && kind == 2) r = *(char **)(r + 0x38); // the heap's own resource
        if (slow || !r || *(int64_t *)(r + 0x20 + 0x28) < 0) { name_one(encoder, render, entry); continue; } // or it's shared with something else
        IOAccelResourceListAddResource(accel, r + 0x20 + 0x20, kind != 1);
        MTLResourceListAddResource(keep, (id)r);
    }
}
static bool at(const char *c, const char *ivar, ptrdiff_t offset) { Ivar v = class_getInstanceVariable(objc_getClass(c), ivar); return v && ivar_getOffset(v) == offset; }
static void render_heap(id self, SEL sel, id r, MTLResourceUsage u, MTLRenderStages s) {
    static int test = -1; if (test < 0) test = getenv("ARRACK_TEST_FAULT") ? 1 : 0; if (test == 1) { test = 0; volatile size_t n = strlen((const char *)(uintptr_t)16); (void)n; }
    if (u == kResourceList) { name_all(self, true, (const uint64_t *)r); return; }
    if (u) render_use(self, sel, r, u, s); else [(id<MTLRenderCommandEncoder>)self useHeap:r stages:s]; }
static void compute_heap(id self, SEL sel, id r, MTLResourceUsage u) {
    if (u == kResourceList) { name_all(self, false, (const uint64_t *)r); return; }
    if (u) compute_use(self, sel, r, u); else [(id<MTLComputeCommandEncoder>)self useHeap:r]; }
// With ARRACK_GPU_LOG, says where Metal gave up: which call left a pass open, or could not start one.
#import <execinfo.h>
#import <signal.h>
#import <sys/ucontext.h>
static void (*real_dealloc)(id, SEL);
static _Thread_local void *leaked_pass[40]; static _Thread_local int leaked_depth;
static void noted_dealloc(id self, SEL sel) { leaked_depth = backtrace(leaked_pass, 40); real_dealloc(self, sel); leaked_depth = 0; }
// Notes when a pass is started while the thread's last one is still open, and what that one drew into.
static id (*real_begin)(id, SEL, MTLRenderPassDescriptor *); static void (*real_end)(id, SEL);
static _Thread_local struct { const void *pass, *buffer; unsigned long w, h, rw, rh, layers, samples, color[8], depth, stencil, uses; bool visibility; } open_pass;
static void describe_pass(const char *what) {
    fprintf(stderr, "arrack: %s: %lux%lu, set to %lux%lu, layers %lu, samples %lu, depth %lu, stencil %lu, visibility %d, colors", what, open_pass.w, open_pass.h, open_pass.rw, open_pass.rh, open_pass.layers, open_pass.samples, open_pass.depth, open_pass.stencil, open_pass.visibility);
    for (int i = 0; i < 8; i++) fprintf(stderr, " %lu", open_pass.color[i]);
    fputs("\n", stderr);
}
static struct sigaction was_abort;
static void on_abort(int sig, siginfo_t *info, void *context) {
    fputs("arrack: stopped by an assertion at\n", stderr);
    describe_pass(open_pass.pass ? "last pass, still open" : "last pass, closed");
    if (leaked_depth) backtrace_symbols_fd(leaked_pass, leaked_depth, 2);
    else { void *here[40]; backtrace_symbols_fd(here, backtrace(here, 40), 2); }
    if (was_abort.sa_flags & SA_SIGINFO) was_abort.sa_sigaction(sig, info, context); // Wine's own
    else sigaction(SIGABRT, &was_abort, NULL);
}
// Wine turns a bad memory access inside a Mac library into an error code nobody checks, so say where it was.
static uintptr_t system_from, system_to; static struct sigaction was_fault[2];
__attribute__((no_stack_protector)) static void on_fault(int sig, siginfo_t *info, void *context) {
    uintptr_t at = ((ucontext_t *)context)->uc_mcontext->__ss.__rip; static _Atomic int left = 6;
    if (at >= system_from && at < system_to && left-- > 0) {
        void *here[48]; int n = backtrace(here, 48); char line[96];
        int len = snprintf(line, sizeof line, "arrack: bad memory access at %p, address %p\n", (void *)at, info->si_addr); write(2, line, len); backtrace_symbols_fd(here, n, 2); describe_pass(open_pass.pass ? "in this pass" : "after this pass");
    }
    was_fault[sig == SIGBUS].sa_sigaction(sig, info, context);
}
static id noted_begin(id self, SEL sel, MTLRenderPassDescriptor *p) {
    static _Atomic int left = 5;
    if (open_pass.pass && open_pass.buffer == self && left-- > 0) describe_pass("a pass was left open");
    id e = real_begin(self, sel, p); id<MTLTexture> any = p.depthAttachment.texture ?: p.stencilAttachment.texture;
    for (int i = 0; i < 8; i++) { id<MTLTexture> t = p.colorAttachments[i].texture; open_pass.color[i] = t.pixelFormat; if (t) any = t; }
    open_pass.pass = e; open_pass.buffer = self; open_pass.w = any.width; open_pass.h = any.height; open_pass.rw = p.renderTargetWidth; open_pass.rh = p.renderTargetHeight; open_pass.layers = p.renderTargetArrayLength; open_pass.samples = p.defaultRasterSampleCount; open_pass.depth = p.depthAttachment.texture.pixelFormat; open_pass.stencil = p.stencilAttachment.texture.pixelFormat; open_pass.visibility = p.visibilityResultBuffer != nil;
    if (!e) fputs("arrack: Metal refused to start a pass\n", stderr);
    return e;
}
static void noted_end(id self, SEL sel) { real_end(self, sel); if (open_pass.pass == self) open_pass.pass = NULL; }
static void note_passes(void) { @autoreleasepool {
    id<MTLDevice> d = MTLCreateSystemDefaultDevice(); id<MTLCommandQueue> q = [d newCommandQueue]; id<MTLCommandBuffer> b = [q commandBuffer];
    MTLTextureDescriptor *t = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatRGBA8Unorm width:16 height:16 mipmapped:NO]; t.usage = MTLTextureUsageRenderTarget; t.storageMode = MTLStorageModePrivate;
    MTLRenderPassDescriptor *p = [MTLRenderPassDescriptor renderPassDescriptor]; id<MTLTexture> x = [d newTextureWithDescriptor:t]; p.colorAttachments[0].texture = x; id<MTLRenderCommandEncoder> e = [b renderCommandEncoderWithDescriptor:p]; [e endEncoding];
    Method m = class_getInstanceMethod([b class], @selector(renderCommandEncoderWithDescriptor:)), n = class_getInstanceMethod([e class], @selector(endEncoding));
    if (m && n) { real_begin = (void *)method_getImplementation(m); method_setImplementation(m, (IMP)noted_begin); real_end = (void *)method_getImplementation(n); method_setImplementation(n, (IMP)noted_end); }
    [x release]; [q release]; [d release]; } }
static void look(void) {
    if (!lists_work && !getenv("ARRACK_SLOW_LISTS")) { // all of this is private to the driver, so make sure it's laid out as expected
        Class b = objc_getClass("MTLIOAccelCommandBuffer"); accel_list = sel_registerName("ioAccelResourceList"); keep_list = sel_registerName("akResourceList");
        texture_class = objc_getClass("GFX10_MtlTexture"); Ivar m = class_getInstanceVariable(texture_class, "m_members"); if (m) texture_members = ivar_getOffset(m);
        lists_work = m && at("MTLIOAccelResource", "_res", 0x20) && at("GFX10_MtlHeap", "_resource", 0x38) && class_getInstanceMethod(b, accel_list) && class_getInstanceMethod(b, keep_list);
        if (lists_work) fputs("arrack: fast resource lists\n", stderr);
    }
    static bool noted; Method e = noted || !getenv("ARRACK_NOTE_FAULTS") ? NULL : class_getInstanceMethod(objc_getClass("_MTLCommandEncoder"), sel_registerName("dealloc"));
    if (e) { noted = true; note_passes(); real_dealloc = (void *)method_getImplementation(e); method_setImplementation(e, (IMP)noted_dealloc);
        struct sigaction a = {.sa_sigaction = on_abort, .sa_flags = SA_SIGINFO | SA_ONSTACK}; sigaction(SIGABRT, NULL, &was_abort); a.sa_mask = was_abort.sa_mask; sigaction(SIGABRT, &a, NULL);
        size_t size = 0; system_from = (uintptr_t)_dyld_get_shared_cache_range(&size); system_to = system_from + size;
        for (int i = 0; i < 2; i++) { int sig = i ? SIGBUS : SIGSEGV; sigaction(sig, NULL, &was_fault[i]); if (!(was_fault[i].sa_flags & SA_SIGINFO)) continue; struct sigaction f = was_fault[i]; f.sa_sigaction = on_fault; sigaction(sig, &f, NULL); } }
    static const char *const gen[] = {"GFX10", "GFX9", "GFX8", "GFX7", "GFX6"}; char n[64]; Method m; Class c;
    for (int i = 0; i < 5 && !(render_use && compute_use); i++) {
        snprintf(n, sizeof n, "%s_MtlRenderCmdEncoder", gen[i]);
        if (!render_use && (c = objc_getClass(n)) && (m = class_getInstanceMethod(c, @selector(useResource:usage:stages:)))) { render_use = (void *)method_getImplementation(m); method_setImplementation(m, (IMP)render_heap); }
        snprintf(n, sizeof n, "%s_MtlComputeCmdEncoder", gen[i]);
        if (!compute_use && (c = objc_getClass(n)) && (m = class_getInstanceMethod(c, @selector(useResource:usage:)))) { compute_use = (void *)method_getImplementation(m); method_setImplementation(m, (IMP)compute_heap); if (getenv("ARRACK_NOTE_FAULTS")) fputs("arrack: naming whole heaps\n", stderr); }
    }
}
// The driver, with these classes in it, is loaded when a program first asks for a device.
static id<MTLDevice> default_device(void) { id<MTLDevice> d = MTLCreateSystemDefaultDevice(); look(); return d; }
static NSArray<id<MTLDevice>> *all_devices(void) { NSArray *a = MTLCopyAllDevices(); look(); return a; }
__attribute__((used, section("__DATA,__interpose"))) static struct { const void *now, *was; } swap[] = {{default_device, MTLCreateSystemDefaultDevice}, {all_devices, MTLCopyAllDevices}};
