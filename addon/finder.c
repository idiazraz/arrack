#include "finder.h"
#include <stdlib.h>
#include <string.h>

int ark_open(ark_image *im, const struct mach_header_64 *mh, intptr_t slide) {
    memset(im, 0, sizeof *im);
    if (mh->magic != MH_MAGIC_64 || mh->cputype != CPU_TYPE_X86_64) return 0;
    im->mh = mh; im->slide = slide;
    const struct linkedit_data_command *starts = NULL; const struct segment_command_64 *linkedit = NULL;
    const struct load_command *lc = (void *)(mh + 1);
    for (uint32_t i = 0; i < mh->ncmds; i++, lc = (void *)((char *)lc + lc->cmdsize)) {
        if (lc->cmd == LC_FUNCTION_STARTS) starts = (void *)lc;
        if (lc->cmd != LC_SEGMENT_64) continue;
        const struct segment_command_64 *sg = (void *)lc;
        if (!strcmp(sg->segname, SEG_LINKEDIT)) linkedit = sg;
        const struct section_64 *s = (void *)(sg + 1);
        for (uint32_t k = 0; k < sg->nsects; k++, s++) {
            if (strcmp(s->segname, SEG_TEXT)) continue;
            if (!strcmp(s->sectname, SECT_TEXT)) { im->text = (void *)(s->addr + slide); im->text_size = s->size; }
            if (!strcmp(s->sectname, "__cstring")) { im->cstr = (void *)(s->addr + slide); im->cstr_size = s->size; }
        }
    }
    if (!im->text || !im->cstr || !starts || !linkedit) return 0;
    const uint8_t *p = (void *)(linkedit->vmaddr + slide + starts->dataoff - linkedit->fileoff), *e = p + starts->datasize;
    im->funcs = malloc(starts->datasize * sizeof *im->funcs);
    if (!im->funcs) return 0;
    uintptr_t at = (uintptr_t)mh;
    while (p < e) {
        uint64_t d = 0; int sh = 0; uint8_t b;
        do { b = *p++; d |= (uint64_t)(b & 0x7f) << sh; sh += 7; } while ((b & 0x80) && p < e);
        if (!d) break;
        im->funcs[im->nfuncs++] = at += d;
    }
    return im->nfuncs > 0;
}

uintptr_t ark_string(const ark_image *im, const char *s) {
    size_t n = strlen(s) + 1; const char *p = im->cstr, *e = p + im->cstr_size; uintptr_t hit = 0;
    while (p < e && (p = memmem(p, (size_t)(e - p), s, n))) {
        if (p == im->cstr || !p[-1]) { if (hit) return 0; hit = (uintptr_t)p; }
        p += n;
    }
    return hit;
}

size_t ark_lea_refs(const ark_image *im, uintptr_t target, uintptr_t *out, size_t max) {
    size_t n = 0; const uint8_t *t = im->text;
    for (size_t i = 0; i + 7 <= im->text_size; i++) {
        // REX.W LEA r64,[rip+disp32]
        if ((t[i] & 0xFB) != 0x48 || t[i + 1] != 0x8D || (t[i + 2] & 0xC7) != 0x05) continue;
        int32_t d; memcpy(&d, t + i + 3, 4);
        if ((uintptr_t)(t + i + 7) + (intptr_t)d != target) continue;
        if (n < max) out[n] = (uintptr_t)(t + i);
        n++;
    }
    return n;
}

uintptr_t ark_func(const ark_image *im, uintptr_t at, uintptr_t *end) {
    size_t lo = 0, hi = im->nfuncs;
    while (lo < hi) { size_t m = (lo + hi) / 2; if (im->funcs[m] <= at) lo = m + 1; else hi = m; }
    if (!lo) return 0;
    if (end) *end = lo < im->nfuncs ? im->funcs[lo] : (uintptr_t)im->text + im->text_size;
    return im->funcs[lo - 1];
}

uintptr_t ark_func_by_string(const ark_image *im, const char *s) {
    uintptr_t str = ark_string(im, s), refs[32], fn = 0;
    size_t n = str ? ark_lea_refs(im, str, refs, 32) : 0;
    if (!n || n > 32) return 0;
    for (size_t i = 0; i < n; i++) { uintptr_t f = ark_func(im, refs[i], NULL); if (fn && f != fn) return 0; fn = f; }
    return fn;
}
