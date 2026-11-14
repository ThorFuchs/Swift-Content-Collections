#ifndef SCC_CCONTENTMEDIA_H
#define SCC_CCONTENTMEDIA_H

#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

/* Private framing observation only. It neither invokes libpng nor qualifies an
 * image, verifies CRCs, decodes pixels or issues a Content receipt. */
typedef enum {
    SCC_MEDIA_PNG_FRAME_OK = 0,
    SCC_MEDIA_PNG_FRAME_REJECTED = 1,
    SCC_MEDIA_PNG_FRAME_LIMIT = 2,
    SCC_MEDIA_PNG_FRAME_CANCELLED = 3,
    SCC_MEDIA_PNG_FRAME_INVALID_CONFIGURATION = 4
} scc_media_png_frame_status;

/* Called synchronously before each chunk observation. It must not escape this
 * call; returning nonzero stops scanning without publishing an observation. */
typedef int (*scc_media_png_checkpoint)(void *context);

typedef struct {
    uint64_t max_input_bytes;
    uint64_t max_chunk_observations;
} scc_media_png_frame_limits;

typedef struct {
    uint64_t chunks;
} scc_media_png_frame_observation;

scc_media_png_frame_status scc_media_png_frame_scan_v1(
    const uint8_t *bytes, size_t length, scc_media_png_frame_limits limits,
    scc_media_png_checkpoint checkpoint, void *context,
    scc_media_png_frame_observation *observation);

#ifdef __cplusplus
}
#endif
#endif
