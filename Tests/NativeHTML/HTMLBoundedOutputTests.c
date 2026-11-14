#include "CContentHTML.h"
#include "lexbor/html/parser.h"
#include "lexbor/html/interfaces/document.h"
#include "lexbor/html/serialize.h"
#include "lexbor/ns/const.h"
#include "lexbor/tag/const.h"
#include <stdio.h>
#include <string.h>

static int failures;
#define CHECK(condition) do { if (!(condition)) { \
    fprintf(stderr, "failure at line %d: %s\n", __LINE__, #condition); failures++; \
} } while (0)

typedef struct { size_t calls, cancel_at; scc_html_output *reenter; } gate;
static scc_html_output_status checkpoint(void *context) {
    gate *g = context;
    g->calls++;
    if (g->reenter != NULL) {
        scc_html_output *output = g->reenter; g->reenter = NULL;
        CHECK(scc_html_output_append(output, NULL, 0) == SCC_HTML_OUTPUT_REENTRANT);
    }
    return g->cancel_at != 0 && g->calls >= g->cancel_at ? SCC_HTML_OUTPUT_CANCELLED : SCC_HTML_OUTPUT_OK;
}
static scc_html_output_status limit_checkpoint(void *context) { (void)context; return SCC_HTML_OUTPUT_LIMIT; }
static lxb_status_t writer(const lxb_char_t *data, size_t length, void *context) {
    return scc_html_output_append(context, data, length) == SCC_HTML_OUTPUT_OK ? LXB_STATUS_OK : LXB_STATUS_ERROR;
}

int main(void) {
    uint8_t buffer[4096], input[3072];
    scc_html_output output; size_t length;
    gate g = {0,0,NULL};
    memset(buffer,0,sizeof(buffer)); memset(input,'x',sizeof(input));
    CHECK(scc_html_output_init(&output,buffer,sizeof(buffer),5,1024,checkpoint,&g) == SCC_HTML_OUTPUT_OK);
    CHECK(scc_html_output_append(&output,(const uint8_t *)"abc",3) == SCC_HTML_OUTPUT_OK);
    CHECK(scc_html_output_append(&output,(const uint8_t *)"de",2) == SCC_HTML_OUTPUT_OK);
    CHECK(scc_html_output_finish(&output,&length) == SCC_HTML_OUTPUT_OK && length == 5 && memcmp(buffer,"abcde",5) == 0);
    CHECK(scc_html_output_append(&output,(const uint8_t *)"x",1) == SCC_HTML_OUTPUT_CLOSED);
    printf("HTML_OUTPUT_001 exact multi-write output and close\n");

    g = (gate){0,0,NULL}; memset(buffer,0,sizeof(buffer));
    CHECK(scc_html_output_init(&output,buffer,sizeof(buffer),4,1024,checkpoint,&g) == SCC_HTML_OUTPUT_OK);
    CHECK(scc_html_output_append(&output,(const uint8_t *)"abc",3) == SCC_HTML_OUTPUT_OK);
    CHECK(scc_html_output_append(&output,(const uint8_t *)"de",2) == SCC_HTML_OUTPUT_LIMIT && buffer[3] == 0);
    length = 99; CHECK(scc_html_output_finish(&output,&length) == SCC_HTML_OUTPUT_LIMIT && length == 0);
    CHECK(scc_html_output_append(&output,NULL,0) == SCC_HTML_OUTPUT_LIMIT);
    CHECK(scc_html_output_init(&output,buffer,sizeof(buffer),10,1024,limit_checkpoint,NULL) == SCC_HTML_OUTPUT_OK);
    CHECK(scc_html_output_append(&output,(const uint8_t *)"x",1) == SCC_HTML_OUTPUT_LIMIT);
    CHECK(scc_html_output_finish(&output,&length) == SCC_HTML_OUTPUT_LIMIT && length == 0);
    printf("HTML_OUTPUT_002 limit failure is atomic and latched\n");

    g = (gate){0,0,NULL};
    CHECK(scc_html_output_init(&output,NULL,0,0,1024,checkpoint,&g) == SCC_HTML_OUTPUT_OK);
    CHECK(scc_html_output_append(&output,NULL,0) == SCC_HTML_OUTPUT_OK);
    CHECK(scc_html_output_finish(&output,&length) == SCC_HTML_OUTPUT_OK && length == 0);
    CHECK(scc_html_output_init(&output,buffer,1,2,1024,checkpoint,&g) == SCC_HTML_OUTPUT_INVALID);
    CHECK(scc_html_output_init(&output,buffer,sizeof(buffer),1,1024,NULL,&g) == SCC_HTML_OUTPUT_INVALID);
    CHECK(scc_html_output_init(&output,buffer,sizeof(buffer),1,0,checkpoint,&g) == SCC_HTML_OUTPUT_INVALID);
    CHECK(scc_html_output_init(&output,buffer,sizeof(buffer),1,1025,checkpoint,&g) == SCC_HTML_OUTPUT_INVALID);
    CHECK(scc_html_output_init(&output,NULL,1,1,1024,checkpoint,&g) == SCC_HTML_OUTPUT_INVALID);
    CHECK(scc_html_output_init(&output,buffer,8388609,8388609,1024,checkpoint,&g) == SCC_HTML_OUTPUT_INVALID);
    g = (gate){0,0,NULL}; CHECK(scc_html_output_init(&output,buffer,sizeof(buffer),0,1024,checkpoint,&g) == SCC_HTML_OUTPUT_OK);
    CHECK(scc_html_output_append(&output,input,1) == SCC_HTML_OUTPUT_LIMIT);
    g = (gate){0,0,NULL}; CHECK(scc_html_output_init(&output,buffer,sizeof(buffer),10,1024,checkpoint,&g) == SCC_HTML_OUTPUT_OK);
    CHECK(scc_html_output_append(&output,NULL,1) == SCC_HTML_OUTPUT_INVALID);
    printf("HTML_OUTPUT_003 zero capacity and invalid configuration\n");

    memset(buffer,0,sizeof(buffer)); g = (gate){0,3,NULL};
    CHECK(scc_html_output_init(&output,buffer,sizeof(buffer),sizeof(buffer),1024,checkpoint,&g) == SCC_HTML_OUTPUT_OK);
    CHECK(scc_html_output_append(&output,input,sizeof(input)) == SCC_HTML_OUTPUT_CANCELLED);
    CHECK(output.length == 1024 && buffer[1023] == 'x' && buffer[1024] == 0);
    length = 99; CHECK(scc_html_output_finish(&output,&length) == SCC_HTML_OUTPUT_CANCELLED && length == 0);
    g = (gate){0,0,NULL}; CHECK(scc_html_output_init(&output,buffer,sizeof(buffer),10,1024,checkpoint,&g) == SCC_HTML_OUTPUT_OK);
    CHECK(scc_html_output_append(&output,input,1) == SCC_HTML_OUTPUT_OK); g.cancel_at = g.calls + 1;
    CHECK(scc_html_output_finish(&output,&length) == SCC_HTML_OUTPUT_CANCELLED && length == 0);
    memset(buffer,0,sizeof(buffer)); g = (gate){0,3,NULL};
    CHECK(scc_html_output_init(&output,buffer,sizeof(buffer),sizeof(buffer),7,checkpoint,&g) == SCC_HTML_OUTPUT_OK);
    CHECK(scc_html_output_append(&output,input,sizeof(input)) == SCC_HTML_OUTPUT_CANCELLED);
    CHECK(output.length == 7 && buffer[6] == 'x' && buffer[7] == 0);
    printf("HTML_OUTPUT_004 cancellation within copy and before publication\n");

    g = (gate){0,0,NULL}; CHECK(scc_html_output_init(&output,buffer,sizeof(buffer),10,1024,checkpoint,&g) == SCC_HTML_OUTPUT_OK);
    g.reenter = &output;
    CHECK(scc_html_output_append(&output,input,1) == SCC_HTML_OUTPUT_REENTRANT);
    CHECK(scc_html_output_finish(&output,&length) == SCC_HTML_OUTPUT_REENTRANT && length == 0);
    g = (gate){0,0,NULL}; CHECK(scc_html_output_init(&output,buffer,sizeof(buffer),10,1024,checkpoint,&g) == SCC_HTML_OUTPUT_OK);
    CHECK(scc_html_output_append(&output,buffer,1) == SCC_HTML_OUTPUT_INVALID);
    printf("HTML_OUTPUT_005 reentry and overlapping input refused\n");

    /* This runs the pinned actual serializer. It proves output-buffer behavior
     * only: the test does not qualify the parsed tree or grant HTML trust. */
    static const char html[] = "<p>A &amp; B</p>";
    lxb_html_parser_t *parser = lxb_html_parser_create();
    if (parser == NULL) { fprintf(stderr,"parser allocation failed\n"); return 1; }
    if (lxb_html_parser_init(parser) != LXB_STATUS_OK) { fprintf(stderr,"parser initialization failed\n"); return 1; }
    lxb_dom_node_t *root = lxb_html_parse_fragment_by_tag_id(parser,NULL,LXB_TAG_DIV,LXB_NS_HTML,
        (const lxb_char_t *)html,sizeof(html)-1);
    CHECK(root != NULL);
    if (root != NULL) {
        g = (gate){0,0,NULL}; CHECK(scc_html_output_init(&output,buffer,sizeof(buffer),sizeof(html)-1,1024,checkpoint,&g) == SCC_HTML_OUTPUT_OK);
        CHECK(lxb_html_serialize_deep_cb(root,writer,&output) == LXB_STATUS_OK);
        CHECK(scc_html_output_finish(&output,&length) == SCC_HTML_OUTPUT_OK && length == sizeof(html)-1 && memcmp(buffer,html,length) == 0);
        g = (gate){0,0,NULL}; CHECK(scc_html_output_init(&output,buffer,sizeof(buffer),sizeof(html)-2,1024,checkpoint,&g) == SCC_HTML_OUTPUT_OK);
        CHECK(lxb_html_serialize_deep_cb(root,writer,&output) != LXB_STATUS_OK);
        CHECK(scc_html_output_finish(&output,&length) == SCC_HTML_OUTPUT_LIMIT && length == 0);
        lxb_html_document_destroy(lxb_html_interface_document(root->owner_document));
    }
    lxb_html_parser_destroy(parser);
    printf("HTML_OUTPUT_006 actual Lexbor serialization and limit propagation\n");
    if (failures) { fprintf(stderr,"%d failures\n",failures); return 1; }
    return 0;
}
