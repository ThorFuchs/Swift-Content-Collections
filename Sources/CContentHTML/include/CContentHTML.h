#ifndef SCC_CCONTENTHTML_H
#define SCC_CCONTENTHTML_H

#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

/* Private bounded output buffer, not a parser, sanitizer or HTML receipt.
 * The caller owns and has already reserved the storage for the whole call. */
typedef enum {
    SCC_HTML_OUTPUT_OK = 0,
    SCC_HTML_OUTPUT_LIMIT = 1,
    SCC_HTML_OUTPUT_CANCELLED = 2,
    SCC_HTML_OUTPUT_INVALID = 3,
    SCC_HTML_OUTPUT_CLOSED = 4,
    SCC_HTML_OUTPUT_REENTRANT = 5
} scc_html_output_status;

/* Synchronous and nonescaping; return OK, LIMIT, CANCELLED or INVALID.
 * The executing owner retains any more detailed causal ledger failure. */
typedef scc_html_output_status (*scc_html_output_checkpoint)(void *context);

typedef struct {
    uint8_t *buffer;
    size_t capacity;
    size_t limit;
    size_t quantum;
    size_t length;
    scc_html_output_checkpoint checkpoint;
    void *context;
    scc_html_output_status failure;
    int state;
    int busy;
} scc_html_output;

scc_html_output_status scc_html_output_init(scc_html_output *output, uint8_t *buffer,
    size_t capacity, size_t limit, size_t quantum, scc_html_output_checkpoint checkpoint, void *context);
scc_html_output_status scc_html_output_append(scc_html_output *output, const uint8_t *bytes, size_t length);
scc_html_output_status scc_html_output_finish(scc_html_output *output, size_t *length);

#ifdef __cplusplus
}
#endif
#endif
