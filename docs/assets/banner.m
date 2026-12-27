// Draws banner.png: amber liquor pouring across black. Everything is computed here, no source images.
//   clang -O2 -fobjc-arc -framework Cocoa banner.m -o /tmp/banner && /tmp/banner banner.png
#import <Cocoa/Cocoa.h>
#include <math.h>
#define W 2400
#define H 800
static float fr(float x) { return x - floorf(x); }
static float hash(int x, int y) { return fr(sinf(x * 127.1f + y * 311.7f) * 43758.547f); }
static float noise(float x, float y) {
    int i = floorf(x), j = floorf(y); float u = x - i, v = y - j; u = u * u * u * (u * (u * 6 - 15) + 10); v = v * v * v * (v * (v * 6 - 15) + 10);
    float a = hash(i, j), b = hash(i + 1, j), c = hash(i, j + 1), d = hash(i + 1, j + 1); return a + (b - a) * u + (c - a) * v + (a - b - c + d) * u * v;
}
static float sm(float a, float b, float x) { x = fmaxf(0, fminf(1, (x - a) / (b - a))); return x * x * (3 - 2 * x); }
// How far inside the liquid a point is: above 0 is inside. x runs 0..3, y 0..1.
static float depth(float x, float y) {
    float wx = x + .10f * (noise(x * 2.1f + 3, y * 2.1f) - .5f), wy = y + .16f * (noise(x * 1.7f, y * 1.7f + 9) - .5f) + .055f * (noise(x * 4.6f + 1, y * 2.2f) - .5f);
    float t = 3 - wx, centre = .16f + .66f * sm(.1f, 1.8f, t) + .05f * sinf(t * 4.2f), end = fmaxf(0, 1.98f - t), width = (.40f - .335f * sm(.2f, 1.8f, t)) * sqrtf(fminf(1, end / .55f)) + 1e-4f;   // narrows to the left
    float r = 1 - fabsf(wy - centre) / width; if (end <= 0) r = -1;
    float dx = x - .93f, dy = y - .865f, drop = 1 - sqrtf(dx * dx + dy * dy * 1.25f) / .036f; float ex = x - .845f, ey = y - .905f, d2 = 1 - sqrtf(ex * ex + ey * ey) / .015f;
    return fmaxf(r, fmaxf(drop, d2));
}
static float height(float x, float y) {
    float d = depth(x, y); if (d <= 0) return 0; float e = fminf(1, d * 1.5f), fold = sinf(9 * noise(x * 1.25f + 5, y * 1.6f + 2) + x * 3.0f + y * 2.2f);
    return .17f * sqrtf(1 - (1 - e) * (1 - e)) + .040f * fold * sm(0, .8f, d);
}
static void ramp(float t, float *c) {
    static const float k[][4] = {{0, .02f, .004f, .01f}, {.20f, .20f, .015f, .03f}, {.38f, .62f, .10f, .02f}, {.54f, .96f, .42f, .04f}, {.68f, 1, .74f, .24f}, {.82f, 1, .95f, .78f}, {.91f, .55f, .80f, .86f}, {1, .06f, .20f, .30f}};
    t = fmaxf(0, fminf(.9999f, t)); int i = 0; while (t > k[i + 1][0]) i++; float u = sm(k[i][0], k[i + 1][0], t); for (int j = 0; j < 3; j++) c[j] = k[i][j + 1] * (1 - u) + k[i + 1][j + 1] * u;
}
static void shade(float x, float y, float *c) {
    float gx = x - 2.35f, gy = y - .55f, glow = expf(-(gx * gx * 1.3f + gy * gy * 3.5f) * 1.6f); c[0] = .10f * glow; c[1] = .030f * glow; c[2] = .012f * glow;
    float d = depth(x, y); if (d <= 0) return;
    float e = .002f, nx = (height(x - e, y) - height(x + e, y)) / (2 * e), ny = (height(x, y - e) - height(x, y + e)) / (2 * e), l = 1 / sqrtf(nx * nx + ny * ny + 1); nx *= l; ny *= l; float nz = l;
    float t = .5f + .46f * sinf(2.3f * (-ny * .9f + nx * .55f) + 1.5f * noise(x * 1.1f, y * 1.3f + 4) - .55f), q[3]; ramp(t, q);
    float spec = powf(fmaxf(0, nz * .72f - ny * -.10f + nx * -.45f + ny * -.52f), 26), rim = powf(1 - nz, 2.2f), a = sm(0, .045f, d);
    float col[3] = {q[0] + spec * .85f + rim * .55f, q[1] + spec * .80f + rim * .36f, q[2] + spec * .66f + rim * .20f};
    for (int j = 0; j < 3; j++) c[j] = c[j] * (1 - a) + col[j] * a;
}
static void text(NSString *s, NSFont *f, NSColor *c, CGFloat x, CGFloat y, CGFloat kern) { [s drawAtPoint:NSMakePoint(x, y) withAttributes:@{NSFontAttributeName: f, NSForegroundColorAttributeName: c, NSKernAttributeName: @(kern)}]; }
int main(int argc, char **argv) { @autoreleasepool {
    NSBitmapImageRep *b = [[NSBitmapImageRep alloc] initWithBitmapDataPlanes:NULL pixelsWide:W pixelsHigh:H bitsPerSample:8 samplesPerPixel:4 hasAlpha:YES isPlanar:NO colorSpaceName:NSDeviceRGBColorSpace bytesPerRow:W * 4 bitsPerPixel:32];
    unsigned char *px = b.bitmapData;
    dispatch_apply(H, DISPATCH_APPLY_AUTO, ^(size_t j) { for (int i = 0; i < W; i++) { float s[3] = {0};
        for (int k = 0; k < 9; k++) { float c[3]; shade((i + (k % 3 + .5f) / 3) / H, (j + (k / 3 + .5f) / 3) / H, c); for (int m = 0; m < 3; m++) s[m] += fminf(1, c[m]) / 9; }
        for (int m = 0; m < 3; m++) px[j * W * 4 + i * 4 + m] = 255 * powf(s[m], 1 / 1.25f) + hash(i + m, (int)j) * .9f; px[j * W * 4 + i * 4 + 3] = 255; } });
    [NSGraphicsContext setCurrentContext:[NSGraphicsContext graphicsContextWithBitmapImageRep:b]];
    NSFont *big = [NSFont fontWithName:@"Didot-Italic" size:250] ?: [NSFont fontWithName:@"Baskerville-Italic" size:250], *small = [NSFont fontWithName:@"Baskerville" size:52] ?: [NSFont systemFontOfSize:52];
    text(@"arrack", big, NSColor.whiteColor, 120, 390, -6); text(@"Windows games, straight from Steam on your Mac.", small, [NSColor colorWithWhite:.93 alpha:1], 134, 322, 0);
    return ![[b representationUsingType:NSBitmapImageFileTypePNG properties:@{}] writeToFile:@(argv[1]) atomically:YES];
} }
