#include "lexbor/html/parser.h"
#include "lexbor/html/interfaces/document.h"
#include "lexbor/ns/const.h"
#include "lexbor/tag/const.h"
#include <stdio.h>
#include <string.h>

/* Diagnostic only: unprefixed upstream code, no Content qualifier/receipt. */
typedef struct {
    lxb_html_tokenizer_token_f forward;
    void *forward_context;
    size_t tokens, comments, doctypes;
} probe_callback;

static lxb_html_token_t *observe(lxb_html_tokenizer_t *tokenizer,
                                 lxb_html_token_t *token, void *context) {
    probe_callback *probe = context;
    probe->tokens++;
    if (token->tag_id == LXB_TAG__EM_COMMENT) probe->comments++;
    if (token->tag_id == LXB_TAG__EM_DOCTYPE) probe->doctypes++;
    return probe->forward(tokenizer, token, probe->forward_context);
}

static int probe(const char *name, const char *input, int want_tokenizer_error,
                 int want_tree_error, int want_comment, int want_doctype, int one_byte, int upstream_default) {
    lxb_html_parser_t *parser = lxb_html_parser_create();
    if (parser == NULL) return 0;
    if (lxb_html_parser_init(parser) != LXB_STATUS_OK) return 0;
    lxb_html_parser_scripting_set(parser, false);
    if (lxb_html_parse_fragment_chunk_begin(parser, NULL, LXB_TAG_DIV, LXB_NS_HTML) != LXB_STATUS_OK) return 0;
    lxb_html_tokenizer_t *tokenizer = lxb_html_parser_tokenizer(parser);
    lxb_html_tokenizer_input_validation_set(tokenizer, true);
    /* parser_init opts into keeping duplicates. The strict Content profile must
     * explicitly disable that option; otherwise the error can be invisible. */
    if (!upstream_default) lxb_html_tokenizer_keep_duplicate_set(tokenizer, false);
    probe_callback callback = {tokenizer->callback_token_done, tokenizer->callback_token_ctx, 0, 0, 0};
    if (callback.forward == NULL) return 0;
    lxb_html_tokenizer_callback_token_done_set(tokenizer, observe, &callback);
    size_t length = strlen(input);
    size_t peak_token_errors = 0, peak_tree_errors = 0;
    for (size_t i = 0; i < length;) {
        size_t amount = one_byte ? 1 : length - i;
        if (lxb_html_parse_fragment_chunk_process(parser, (const lxb_char_t *) input + i, amount) != LXB_STATUS_OK) return 0;
        size_t current = lexbor_array_obj_length(tokenizer->parse_errors);
        if (current > peak_token_errors) peak_token_errors = current;
        current = lexbor_array_obj_length(parser->tree->parse_errors);
        if (current > peak_tree_errors) peak_tree_errors = current;
        i += amount;
    }
    lxb_dom_node_t *root = lxb_html_parse_fragment_chunk_end(parser);
    if (root == NULL) return 0;
    size_t token_errors = lexbor_array_obj_length(tokenizer->parse_errors);
    size_t tree_errors = lexbor_array_obj_length(parser->tree->parse_errors);
    if (token_errors > peak_token_errors) peak_token_errors = token_errors;
    if (tree_errors > peak_tree_errors) peak_tree_errors = tree_errors;
    int ok = callback.tokens > 0 && (peak_token_errors > 0) == want_tokenizer_error &&
             (peak_tree_errors > 0) == want_tree_error &&
             (callback.comments > 0) == want_comment && (callback.doctypes > 0) == want_doctype;
    printf("%s tokens=%zu tokenizerErrors=%zu peakTokenizerErrors=%zu treeErrors=%zu peakTreeErrors=%zu comments=%zu doctypes=%zu result=%s\n",
           name, callback.tokens, token_errors, peak_token_errors, tree_errors, peak_tree_errors, callback.comments, callback.doctypes, ok ? "pass" : "fail");
    lxb_html_tokenizer_callback_token_done_set(tokenizer, callback.forward, callback.forward_context);
    lxb_html_document_destroy(lxb_html_interface_document(root->owner_document));
    lxb_html_parser_destroy(parser);
    return ok;
}

int main(void) {
    int ok = 1;
    ok &= probe("LEXBOR_PROBE_001", "<p>Hello</p>", 0, 0, 0, 0, 1, 0);
    ok &= probe("LEXBOR_PROBE_002A", "<p title='a' title='b'>x</p>", 1, 0, 0, 0, 1, 0);
    ok &= probe("LEXBOR_PROBE_002B", "<p title='a' title='b'>x</p>", 1, 0, 0, 0, 0, 0);
    ok &= probe("LEXBOR_PROBE_002_DEFAULT", "<p title='a' title='b'>x</p>", 0, 0, 0, 0, 0, 1);
    ok &= probe("LEXBOR_PROBE_003", "<!--x--><p>x</p>", 0, 0, 1, 0, 1, 0);
    ok &= probe("LEXBOR_PROBE_004", "<!DOCTYPE html><p>x</p>", 0, 1, 0, 1, 1, 0);
    return ok ? 0 : 1;
}
