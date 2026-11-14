#include "lexbor/html/parser.h"
#include <stdio.h>

/* Link diagnostic: both symbol families are deliberately present. This is not
 * a Content parser or a qualified namespace inventory for a shipped target. */
extern lxb_html_parser_t *scc_lxb_html_parser_create(void);
extern lxb_status_t scc_lxb_html_parser_init(lxb_html_parser_t *parser);
extern lxb_html_parser_t *scc_lxb_html_parser_destroy(lxb_html_parser_t *parser);

int main(void) {
    lxb_html_parser_t *normal = lxb_html_parser_create();
    lxb_html_parser_t *prefixed = scc_lxb_html_parser_create();
    if (!normal || !prefixed) return 1;
    if (lxb_html_parser_init(normal) != LXB_STATUS_OK ||
        scc_lxb_html_parser_init(prefixed) != LXB_STATUS_OK) return 1;
    lxb_html_parser_destroy(normal);
    scc_lxb_html_parser_destroy(prefixed);
    puts("LEXBOR_LINK_001 original and prefixed parsers initialized and destroyed");
    return 0;
}
