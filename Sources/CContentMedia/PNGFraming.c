#include "CContentMedia.h"
#include <string.h>

/* This is the bounded framing gate required before the real libpng decoder.
 * Its success is not a media qualification and never substitutes for CRC,
 * decompression, semantic validation or complete png_read_end. */
scc_media_png_frame_status scc_media_png_frame_scan_v1(
    const uint8_t *bytes, size_t length, scc_media_png_frame_limits limits,
    scc_media_png_checkpoint checkpoint, void *context,
    scc_media_png_frame_observation *observation)
{
    static const uint8_t signature[8] = {137, 80, 78, 71, 13, 10, 26, 10};
    uint64_t chunks = 0;
    size_t offset = sizeof(signature);
    int have_header = 0, have_data = 0;

    if (observation == NULL) return SCC_MEDIA_PNG_FRAME_INVALID_CONFIGURATION;
    observation->chunks = 0;
    if (checkpoint == NULL || (bytes == NULL && length != 0) ||
        limits.max_input_bytes > UINT64_C(8388608) ||
        limits.max_chunk_observations > UINT64_C(65536)) {
        return SCC_MEDIA_PNG_FRAME_INVALID_CONFIGURATION;
    }
    if (checkpoint(context) != 0) return SCC_MEDIA_PNG_FRAME_CANCELLED;
    if ((uint64_t)length > limits.max_input_bytes) return SCC_MEDIA_PNG_FRAME_LIMIT;
    if (length < sizeof(signature) || memcmp(bytes, signature, sizeof(signature)) != 0)
        return SCC_MEDIA_PNG_FRAME_REJECTED;

    while (offset < length) {
        size_t remaining = length - offset;
        uint32_t payload;
        const uint8_t *type;
        if (chunks >= limits.max_chunk_observations) return SCC_MEDIA_PNG_FRAME_LIMIT;
        if (checkpoint(context) != 0) return SCC_MEDIA_PNG_FRAME_CANCELLED;
        if (remaining < 12) return SCC_MEDIA_PNG_FRAME_REJECTED;
        payload = ((uint32_t)bytes[offset] << 24) | ((uint32_t)bytes[offset + 1] << 16) |
                  ((uint32_t)bytes[offset + 2] << 8) | (uint32_t)bytes[offset + 3];
        if ((uint64_t)payload > (uint64_t)(remaining - 12)) return SCC_MEDIA_PNG_FRAME_REJECTED;
        type = bytes + offset + 4;
        chunks += 1;
        if (memcmp(type, "acTL", 4) == 0 || memcmp(type, "fcTL", 4) == 0 || memcmp(type, "fdAT", 4) == 0)
            return SCC_MEDIA_PNG_FRAME_REJECTED;
        if (!have_header) {
            if (memcmp(type, "IHDR", 4) != 0 || payload != 13) return SCC_MEDIA_PNG_FRAME_REJECTED;
            have_header = 1;
        } else if (memcmp(type, "IHDR", 4) == 0) {
            return SCC_MEDIA_PNG_FRAME_REJECTED;
        }
        if (memcmp(type, "IDAT", 4) == 0) have_data = 1;
        offset += 12 + (size_t)payload; /* payload is bounded by remaining above */
        if (memcmp(type, "IEND", 4) == 0) {
            if (payload != 0 || !have_data || offset != length) return SCC_MEDIA_PNG_FRAME_REJECTED;
            if (checkpoint(context) != 0) return SCC_MEDIA_PNG_FRAME_CANCELLED;
            observation->chunks = chunks;
            return SCC_MEDIA_PNG_FRAME_OK;
        }
    }
    return SCC_MEDIA_PNG_FRAME_REJECTED;
}
