#include "CContentHTML.h"
#include <string.h>

enum { SCC_HTML_OPEN = 1, SCC_HTML_FAILED = 2, SCC_HTML_FINISHED = 3 };

static scc_html_output_status scc_html_output_fail(scc_html_output *output, scc_html_output_status reason) {
    if (output->state != SCC_HTML_FAILED) {
        output->state = SCC_HTML_FAILED;
        output->failure = reason;
    }
    return output->failure;
}

scc_html_output_status scc_html_output_init(scc_html_output *output, uint8_t *buffer,
    size_t capacity, size_t limit, size_t quantum, scc_html_output_checkpoint checkpoint, void *context) {
    if (output == NULL) return SCC_HTML_OUTPUT_INVALID;
    memset(output, 0, sizeof(*output));
    if ((buffer == NULL && capacity != 0) || checkpoint == NULL ||
        limit > capacity || limit > 8388608 || quantum == 0 || quantum > 1024) {
        return scc_html_output_fail(output, SCC_HTML_OUTPUT_INVALID);
    }
    output->buffer = buffer; output->capacity = capacity; output->limit = limit; output->quantum = quantum;
    output->checkpoint = checkpoint; output->context = context; output->state = SCC_HTML_OPEN;
    return SCC_HTML_OUTPUT_OK;
}

static scc_html_output_status scc_html_output_enter(scc_html_output *output) {
    if (output == NULL) return SCC_HTML_OUTPUT_INVALID;
    if (output->state == SCC_HTML_FAILED) return output->failure;
    if (output->state != SCC_HTML_OPEN) return SCC_HTML_OUTPUT_CLOSED;
    if (output->busy) return scc_html_output_fail(output, SCC_HTML_OUTPUT_REENTRANT);
    output->busy = 1;
    return SCC_HTML_OUTPUT_OK;
}

static scc_html_output_status scc_html_output_check(scc_html_output *output) {
    scc_html_output_status observed = output->checkpoint(output->context);
    if (output->state == SCC_HTML_FAILED) return output->failure;
    switch (observed) {
    case SCC_HTML_OUTPUT_OK: return SCC_HTML_OUTPUT_OK;
    case SCC_HTML_OUTPUT_LIMIT:
    case SCC_HTML_OUTPUT_CANCELLED:
    case SCC_HTML_OUTPUT_INVALID: return scc_html_output_fail(output, observed);
    default: return scc_html_output_fail(output, SCC_HTML_OUTPUT_INVALID);
    }
}

scc_html_output_status scc_html_output_append(scc_html_output *output, const uint8_t *bytes, size_t length) {
    scc_html_output_status status = scc_html_output_enter(output);
    if (status != SCC_HTML_OUTPUT_OK) return status;
    if (bytes == NULL && length != 0) { status = scc_html_output_fail(output, SCC_HTML_OUTPUT_INVALID); goto done; }
    status = scc_html_output_check(output);
    if (status != SCC_HTML_OUTPUT_OK) goto done;
    if (output->length > output->limit || output->limit > output->capacity) {
        status = scc_html_output_fail(output, SCC_HTML_OUTPUT_INVALID); goto done;
    }
    if (length > output->limit - output->length) {
        status = scc_html_output_fail(output, SCC_HTML_OUTPUT_LIMIT); goto done;
    }
    /* The serializer supplies independent immutable bytes. Reject overlap so a
     * callback cannot corrupt its own input across the bounded copy quanta. */
    if (length != 0) {
        uintptr_t src = (uintptr_t) bytes, dst = (uintptr_t) output->buffer;
        if (src > UINTPTR_MAX - length || dst > UINTPTR_MAX - output->capacity ||
            (src < dst + output->capacity && dst < src + length)) {
            status = scc_html_output_fail(output, SCC_HTML_OUTPUT_INVALID); goto done;
        }
    }
    for (size_t copied = 0; copied < length;) {
        size_t amount = length - copied;
        if (amount > output->quantum) amount = output->quantum;
        status = scc_html_output_check(output);
        if (status != SCC_HTML_OUTPUT_OK) goto done;
        memcpy(output->buffer + output->length, bytes + copied, amount);
        output->length += amount; copied += amount;
    }
done:
    output->busy = 0;
    return status;
}

scc_html_output_status scc_html_output_finish(scc_html_output *output, size_t *length) {
    if (length == NULL) return SCC_HTML_OUTPUT_INVALID;
    *length = 0;
    scc_html_output_status status = scc_html_output_enter(output);
    if (status != SCC_HTML_OUTPUT_OK) return status;
    status = scc_html_output_check(output);
    if (status == SCC_HTML_OUTPUT_OK) { *length = output->length; output->state = SCC_HTML_FINISHED; }
    output->busy = 0;
    return status;
}
