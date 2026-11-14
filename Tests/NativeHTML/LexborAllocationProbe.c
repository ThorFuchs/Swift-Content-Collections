/* Diagnostic only: isolated process, prepared private Lexbor archive.
 * This is not a production allocator or evidence of safe OOM recovery. */
#include "lexbor/html/parser.h"
#include "lexbor/html/interfaces/document.h"
#include "lexbor/core/lexbor.h"
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <stddef.h>

typedef union { max_align_t alignment; size_t size; } allocation_header;
static size_t cap, live, peak, calls, fail_at;
static int denied;

static void *bounded_malloc(size_t size) {
    calls++;
    if ((fail_at && calls == fail_at) || size > SIZE_MAX - sizeof(allocation_header) ||
        live > cap || size + sizeof(allocation_header) > cap - live) {
        denied = 1; return NULL;
    }
    size_t total = size + sizeof(allocation_header);
    allocation_header *header = malloc(total);
    if (!header) { denied = 1; return NULL; }
    header->size = total; live += total; if (live > peak) peak = live;
    return header + 1;
}
static void bounded_free(void *pointer) {
    if (!pointer) return;
    allocation_header *header = (allocation_header *)pointer - 1;
    live -= header->size; free(header);
}
static void *bounded_calloc(size_t count, size_t size) {
    if (count && size > SIZE_MAX / count) { denied = 1; return NULL; }
    size_t bytes = count * size; void *result = bounded_malloc(bytes);
    if (result) memset(result, 0, bytes);
    return result;
}
static void *bounded_realloc(void *pointer, size_t size) {
    if (!pointer) return bounded_malloc(size);
    if (!size) { bounded_free(pointer); return NULL; }
    size_t old = ((allocation_header *)pointer - 1)->size - sizeof(allocation_header);
    void *result = bounded_malloc(size);
    if (!result) return NULL;
    memcpy(result, pointer, old < size ? old : size);
    bounded_free(pointer); return result;
}
int main(int argc, char **argv) {
    if (argc != 3) return 64;
    setbuf(stdout, NULL);
    cap = (size_t)strtoull(argv[1], NULL, 10); fail_at = (size_t)strtoull(argv[2], NULL, 10);
    if (lexbor_memory_setup(bounded_malloc, bounded_realloc, bounded_calloc, bounded_free) != LXB_STATUS_OK) return 65;
    lxb_html_parser_t *parser = lxb_html_parser_create();
    if (!parser) { printf("parser-create-denied calls=%zu live=%zu peak=%zu\n",calls,live,peak); return denied && !live ? 0 : 1; }
    lxb_status_t status = lxb_html_parser_init(parser);
    if (status != LXB_STATUS_OK) {
        printf("parser-init-failed status=%u calls=%zu live=%zu peak=%zu denied=%d\n",(unsigned)status,calls,live,peak,denied);
        lxb_html_parser_destroy(parser);
        printf("after-cleanup live=%zu\n",live);
        return denied && !live ? 0 : 1;
    }
    const char *input = "<p>Hello <strong>world</strong></p>";
    status = lxb_html_parse_fragment_chunk_begin(parser, NULL, LXB_TAG_DIV, LXB_NS_HTML);
    if (status == LXB_STATUS_OK)
        status = lxb_html_parse_fragment_chunk_process(parser, (const lxb_char_t *)input, strlen(input));
    lxb_dom_node_t *root = status == LXB_STATUS_OK ? lxb_html_parse_fragment_chunk_end(parser) : NULL;
    printf("parse root=%s calls=%zu live=%zu peak=%zu denied=%d\n",root ? "yes" : "no",calls,live,peak,denied);
    if (root) lxb_html_document_destroy(lxb_html_interface_document(root->owner_document));
    lxb_html_parser_destroy(parser);
    printf("after-cleanup live=%zu\n",live);
    return root && !denied && !live ? 0 : 1;
}
