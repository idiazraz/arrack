// Finds functions in a loaded x86_64 Mach-O image by the strings they use.
#pragma once
#include <mach-o/loader.h>
#include <stddef.h>
#include <stdint.h>
typedef struct {
    const struct mach_header_64 *mh; intptr_t slide;
    const uint8_t *text; size_t text_size;       // __TEXT,__text
    const char *cstr; size_t cstr_size;          // __TEXT,__cstring
    uintptr_t *funcs; size_t nfuncs;             // sorted function starts
} ark_image;
int ark_open(ark_image *im, const struct mach_header_64 *mh, intptr_t slide);
// Address of a whole C string, or 0 if it is missing or not unique.
uintptr_t ark_string(const ark_image *im, const char *s);
// Fills out[] with the addresses of RIP-relative LEAs that load `target`; returns the total.
size_t ark_lea_refs(const ark_image *im, uintptr_t target, uintptr_t *out, size_t max);
// Start and end of the function containing `at`.
uintptr_t ark_func(const ark_image *im, uintptr_t at, uintptr_t *end);
// The single function that uses the string, or 0 if there isn't exactly one.
uintptr_t ark_func_by_string(const ark_image *im, const char *s);
