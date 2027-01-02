#include <astcenc.h>
#include <cstdio>
#include <vector>

using Byte = unsigned char;

static void halve_alpha(Byte *alpha, unsigned side) {
    for (unsigned y = 0; y < side / 2; ++y) {
        for (unsigned x = 0; x < side / 2; ++x) {
            const Byte *p = alpha + 2 * (y * side + x);
            alpha[y * (side / 2) + x] = (p[0] + p[1] + p[side] + p[side + 1] + 2) / 4;
        }
    }
}

static bool pack(astcenc_context *ctx) {
    constexpr unsigned size = 1080 * 1080;
    std::vector<Byte> alpha(size), rgba(4 * size), blocks(size);
    astcenc_swizzle channels{ASTCENC_SWZ_R, ASTCENC_SWZ_G, ASTCENC_SWZ_B, ASTCENC_SWZ_A};
    for (unsigned i = 0; i < 100; ++i) {
        if (fread(alpha.data(), 1, size, stdin) != size) return false;
        for (unsigned side = 1080; side >= 135; side /= 2) {
            for (unsigned j = 0; j < side * side; ++j) {
                rgba[4*j] = 160 + i % 90;
                rgba[4*j + 1] = 55 + i;
                rgba[4*j + 2] = 200 - i;
                rgba[4*j + 3] = alpha[j];
            }
            void *pixels = rgba.data();
            astcenc_image image{side, side, 1, ASTCENC_TYPE_U8, &pixels};
            unsigned cols = (side + 5) / 6;
            unsigned bytes = cols * cols * 16;
            if (astcenc_compress_image(ctx, &image, &channels, blocks.data(), bytes, 0)) return false;
            if (astcenc_compress_reset(ctx)) return false;
            if (fwrite(blocks.data(), 1, bytes, stdout) != bytes) return false;
            if (side > 135) halve_alpha(alpha.data(), side);
        }
    }
    return fflush(stdout) == 0;
}

int main() {
    astcenc_config config{};
    if (astcenc_config_init(ASTCENC_PRF_LDR, 6, 6, 1, ASTCENC_PRE_FASTEST, 0, &config)) return 1;
    astcenc_context *ctx;
    if (astcenc_context_alloc(&config, 1, &ctx)) return 1;
    bool ok = pack(ctx);
    astcenc_context_free(ctx);
    return ok ? 0 : 1;
}
