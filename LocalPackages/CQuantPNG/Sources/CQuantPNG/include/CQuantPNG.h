#ifndef CQUANTPNG_H
#define CQUANTPNG_H

#include <stddef.h>

#ifdef __cplusplus
extern "C" {
#endif

/// Quantize a straight (un-premultiplied) sRGB RGBA8888 image to an 8-bit indexed (palette) PNG
/// using libimagequant, and encode it with libspng. Unlike the awxkee wrapper's speed-only API,
/// this exposes libimagequant's real quality controls:
///   - quality_min / quality_max: libimagequant target quality range, 0...100 (pass min 0 so it
///     never fails to produce output; max caps fidelity).
///   - max_colors: palette size cap, 2...256 (ignored if outside that range).
///   - speed: libimagequant speed/quality tradeoff, 1 (best) ... 10 (fastest).
/// Returns a malloc'd PNG buffer (set *out_len) that the caller must release with cquant_free(),
/// or NULL on failure (with *out_len = 0).
unsigned char *cquant_encode_png8(const unsigned char *rgba, int width, int height,
                                  int quality_min, int quality_max, int max_colors,
                                  int speed, size_t *out_len);

/// Free a buffer returned by cquant_encode_png8.
void cquant_free(unsigned char *ptr);

#ifdef __cplusplus
}
#endif

#endif /* CQUANTPNG_H */
