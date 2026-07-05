#include "CQuantPNG.h"

#include <stdlib.h>
#include <string.h>

#include "libimagequant.h"
#include "spng.h"

// Mirrors the known-correct liq → spng sequence from the awxkee pngquant.swift package
// (Quantinizer.cpp + PNGEncoder.cpp), but takes explicit quality / max-colors parameters so the
// caller can drive a real quality dial.
unsigned char *cquant_encode_png8(const unsigned char *rgba, int width, int height,
                                  int quality_min, int quality_max, int max_colors,
                                  int speed, size_t *out_len) {
    if (out_len) *out_len = 0;
    if (!rgba || width <= 0 || height <= 0) return NULL;

    // --- libimagequant: quantize to a palette ---
    liq_attr *attr = liq_attr_create();
    if (!attr) return NULL;

    if (speed < 1) speed = 1; if (speed > 10) speed = 10;
    liq_set_speed(attr, speed);
    liq_set_quality(attr, quality_min, quality_max);
    if (max_colors >= 2 && max_colors <= 256) {
        liq_set_max_colors(attr, max_colors);
    }

    liq_image *image = liq_image_create_rgba(attr, rgba, width, height, 0);
    if (!image) { liq_attr_destroy(attr); return NULL; }

    liq_result *res = NULL;
    if (liq_image_quantize(image, attr, &res) != LIQ_OK) {
        liq_image_destroy(image); liq_attr_destroy(attr); return NULL;
    }
    liq_set_dithering_level(res, 1.0);

    size_t npix = (size_t)width * (size_t)height;
    unsigned char *indices = (unsigned char *)malloc(npix);
    if (!indices) {
        liq_result_destroy(res); liq_image_destroy(image); liq_attr_destroy(attr); return NULL;
    }
    if (liq_write_remapped_image(res, image, indices, npix) != LIQ_OK) {
        free(indices); liq_result_destroy(res); liq_image_destroy(image); liq_attr_destroy(attr);
        return NULL;
    }

    const liq_palette *pal = liq_get_palette(res);
    double gamma = liq_get_output_gamma(res);

    // --- libspng: write an indexed PNG (PLTE + tRNS) ---
    spng_ctx *ctx = spng_ctx_new(SPNG_CTX_ENCODER);
    if (!ctx) {
        free(indices); liq_result_destroy(res); liq_image_destroy(image); liq_attr_destroy(attr);
        return NULL;
    }
    spng_set_option(ctx, SPNG_ENCODE_TO_BUFFER, 1);
    // Maximize size reduction for the palette image: highest zlib level, and NO row filtering —
    // PNG filters help truecolor scanlines but usually inflate indexed (palette) data, so optimal
    // PNG-8 encoders use filter "none" for color-type 3.
    spng_set_option(ctx, SPNG_IMG_COMPRESSION_LEVEL, 9);
    spng_set_option(ctx, SPNG_FILTER_CHOICE, SPNG_FILTER_CHOICE_NONE);

    struct spng_ihdr ihdr;
    memset(&ihdr, 0, sizeof(ihdr));
    ihdr.width = (uint32_t)width;
    ihdr.height = (uint32_t)height;
    ihdr.bit_depth = 8;
    ihdr.color_type = SPNG_COLOR_TYPE_INDEXED;
    spng_set_ihdr(ctx, &ihdr);

    struct spng_plte plte;
    struct spng_trns trns;
    memset(&plte, 0, sizeof(plte));
    memset(&trns, 0, sizeof(trns));
    // plte.entries and trns.type3_alpha are fixed [256] arrays; pal->count comes from a vendored
    // binary that just processed untrusted pixel data, so clamp it locally rather than trusting
    // the liq contract — an oversized count would otherwise overflow these stack buffers.
    unsigned int pal_count = pal->count > 256 ? 256 : pal->count;
    for (unsigned int i = 0; i < pal_count; i++) {
        plte.entries[plte.n_entries].red   = pal->entries[i].r;
        plte.entries[plte.n_entries].green = pal->entries[i].g;
        plte.entries[plte.n_entries].blue  = pal->entries[i].b;
        plte.n_entries += 1;
        trns.type3_alpha[trns.n_type3_entries] = pal->entries[i].a;
        trns.n_type3_entries += 1;
    }
    spng_set_plte(ctx, &plte);
    spng_set_gama(ctx, gamma);
    if (trns.n_type3_entries) {
        spng_set_trns(ctx, &trns);
    }

    int enc = spng_encode_image(ctx, indices, npix, SPNG_FMT_PNG, SPNG_ENCODE_FINALIZE);

    free(indices);
    liq_result_destroy(res);
    liq_image_destroy(image);
    liq_attr_destroy(attr);

    if (enc) { spng_ctx_free(ctx); return NULL; }

    size_t png_len = 0;
    int get_err = 0;
    void *png = spng_get_png_buffer(ctx, &png_len, &get_err);
    spng_ctx_free(ctx);

    if (!png || get_err || png_len == 0) {
        if (png) free(png);
        return NULL;
    }
    if (out_len) *out_len = png_len;
    return (unsigned char *)png;
}

void cquant_free(unsigned char *ptr) {
    free(ptr);
}
