#include "CContentMedia.h"
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

/* This executable tests actual framing source, not a decoder or receipt. */
static int failures;
#define CHECK(condition) do { if (!(condition)) { \
    fprintf(stderr, "failure at line %d: %s\n", __LINE__, #condition); failures++; \
} } while (0)

typedef struct { uint64_t calls, cancel_at; } gate;
static int checkpoint(void *context) {
    gate *g = context;
    g->calls++;
    return g->cancel_at != 0 && g->calls >= g->cancel_at;
}
static size_t read_fixture(const char *path, uint8_t *out, size_t capacity) {
    FILE *f = fopen(path, "rb");
    if (!f) { perror(path); exit(2); }
    size_t n = fread(out, 1, capacity, f);
    if (ferror(f) || !feof(f)) { fprintf(stderr, "fixture read failed\n"); exit(2); }
    fclose(f);
    return n;
}
static size_t find_type(const uint8_t *p, size_t n, const char *type) {
    for (size_t i = 8; i + 12 <= n;) {
        uint32_t size = ((uint32_t)p[i] << 24) | ((uint32_t)p[i+1] << 16) |
                        ((uint32_t)p[i+2] << 8) | p[i+3];
        if (memcmp(p+i+4, type, 4) == 0) return i+4;
        if ((uint64_t)size > n-i-12) break;
        i += 12 + size;
    }
    fprintf(stderr, "fixture chunk missing\n"); exit(2);
}
int main(void) {
    const char *base = "Documentation/Specification/S15/fixtures/media/";
    char path[256];
    uint8_t valid[4096], damaged[4096], truncated[4096], trailing[4096];
    snprintf(path, sizeof(path), "%sstatic-2x2.png", base);
    size_t n = read_fixture(path, valid, sizeof(valid));
    snprintf(path, sizeof(path), "%sstatic-2x2-truncated.png", base);
    size_t tn = read_fixture(path, truncated, sizeof(truncated));
    snprintf(path, sizeof(path), "%sstatic-2x2-trailing.png", base);
    size_t xn = read_fixture(path, trailing, sizeof(trailing));
    scc_media_png_frame_limits limits = {8388608, 65536};
    scc_media_png_frame_observation observation = {99};
    gate g = {0, 0};

    CHECK(scc_media_png_frame_scan_v1(valid,n,limits,checkpoint,&g,&observation) == SCC_MEDIA_PNG_FRAME_OK);
    uint64_t chunks = observation.chunks;
    CHECK(chunks >= 3 && g.calls == chunks + 2);
    printf("PNG_FRAME_001 actual fixture framing, chunks=%llu\n", (unsigned long long)chunks);

    g = (gate){0,0}; observation.chunks = 99;
    CHECK(scc_media_png_frame_scan_v1(truncated,tn,limits,checkpoint,&g,&observation) == SCC_MEDIA_PNG_FRAME_REJECTED && observation.chunks == 0);
    g = (gate){0,0}; observation.chunks = 99;
    CHECK(scc_media_png_frame_scan_v1(trailing,xn,limits,checkpoint,&g,&observation) == SCC_MEDIA_PNG_FRAME_REJECTED && observation.chunks == 0);
    for (size_t i = 0; i < n; i++) {
        g = (gate){0,0}; observation.chunks = 99;
        CHECK(scc_media_png_frame_scan_v1(valid,i,limits,checkpoint,&g,&observation) == SCC_MEDIA_PNG_FRAME_REJECTED && observation.chunks == 0);
    }
    memcpy(damaged,valid,n); damaged[8] = 255; damaged[9] = 255; damaged[10] = 255; damaged[11] = 255;
    g = (gate){0,0}; observation.chunks = 99;
    CHECK(scc_media_png_frame_scan_v1(damaged,n,limits,checkpoint,&g,&observation) == SCC_MEDIA_PNG_FRAME_REJECTED && observation.chunks == 0);
    printf("PNG_FRAME_002 truncated, trailing, all prefixes, hostile length\n");

    size_t idat = find_type(valid,n,"IDAT");
    const char *animated[] = {"acTL", "fcTL", "fdAT"};
    for (size_t i = 0; i < 3; i++) {
        memcpy(damaged,valid,n); memcpy(damaged+idat,animated[i],4);
        g = (gate){0,0}; observation.chunks = 99;
        CHECK(scc_media_png_frame_scan_v1(damaged,n,limits,checkpoint,&g,&observation) == SCC_MEDIA_PNG_FRAME_REJECTED && observation.chunks == 0);
    }
    printf("PNG_FRAME_003 all APNG markers rejected\n");

    limits = (scc_media_png_frame_limits){n,chunks}; g = (gate){0,0};
    CHECK(scc_media_png_frame_scan_v1(valid,n,limits,checkpoint,&g,&observation) == SCC_MEDIA_PNG_FRAME_OK);
    limits.max_input_bytes = n-1; g = (gate){0,0}; observation.chunks = 99;
    CHECK(scc_media_png_frame_scan_v1(valid,n,limits,checkpoint,&g,&observation) == SCC_MEDIA_PNG_FRAME_LIMIT && observation.chunks == 0 && g.calls == 1);
    limits = (scc_media_png_frame_limits){n,chunks-1}; g = (gate){0,0}; observation.chunks = 99;
    CHECK(scc_media_png_frame_scan_v1(valid,n,limits,checkpoint,&g,&observation) == SCC_MEDIA_PNG_FRAME_LIMIT && observation.chunks == 0);
    limits.max_chunk_observations = 0; g = (gate){0,0};
    CHECK(scc_media_png_frame_scan_v1(valid,n,limits,checkpoint,&g,&observation) == SCC_MEDIA_PNG_FRAME_LIMIT);
    printf("PNG_FRAME_004 inclusive input and observation limits\n");

    limits = (scc_media_png_frame_limits){n,chunks};
    for (uint64_t i = 1; i <= chunks+2; i++) {
        g = (gate){0,i}; observation.chunks = 99;
        CHECK(scc_media_png_frame_scan_v1(valid,n,limits,checkpoint,&g,&observation) == SCC_MEDIA_PNG_FRAME_CANCELLED && observation.chunks == 0);
    }
    CHECK(scc_media_png_frame_scan_v1(valid,n,limits,NULL,&g,&observation) == SCC_MEDIA_PNG_FRAME_INVALID_CONFIGURATION);
    CHECK(scc_media_png_frame_scan_v1(NULL,n,limits,checkpoint,&g,&observation) == SCC_MEDIA_PNG_FRAME_INVALID_CONFIGURATION);
    CHECK(scc_media_png_frame_scan_v1(valid,n,limits,checkpoint,&g,NULL) == SCC_MEDIA_PNG_FRAME_INVALID_CONFIGURATION);
    scc_media_png_frame_limits invalid = {8388609,65536};
    CHECK(scc_media_png_frame_scan_v1(valid,n,invalid,checkpoint,&g,&observation) == SCC_MEDIA_PNG_FRAME_INVALID_CONFIGURATION);
    invalid = (scc_media_png_frame_limits){8388608,65537};
    CHECK(scc_media_png_frame_scan_v1(valid,n,invalid,checkpoint,&g,&observation) == SCC_MEDIA_PNG_FRAME_INVALID_CONFIGURATION);
    invalid = (scc_media_png_frame_limits){n-1,chunks}; g = (gate){0,1}; observation.chunks = 99;
    CHECK(scc_media_png_frame_scan_v1(valid,n,invalid,checkpoint,&g,&observation) == SCC_MEDIA_PNG_FRAME_CANCELLED && observation.chunks == 0);
    printf("PNG_FRAME_005 deterministic cancellation and invalid configuration\n");

    /* CRC damage is intentionally not claimed as a framing failure: the real
     * libpng backend must reject it before any media qualification exists. */
    memcpy(damaged,valid,n); damaged[n-1] ^= 1; g = (gate){0,0};
    CHECK(scc_media_png_frame_scan_v1(damaged,n,limits,checkpoint,&g,&observation) == SCC_MEDIA_PNG_FRAME_OK);
    printf("PNG_FRAME_006 framing success is not CRC/decoder acceptance\n");
    if (failures) { fprintf(stderr,"%d failures\n",failures); return 1; }
    return 0;
}
