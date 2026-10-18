# Public API targets and private package changes

All entries are intended Swift contracts, not compiled declarations. C/C++ engine handles never escape their private targets. API ownership is cumulative in registers/api-ownership.json; facade aliases for adapter types are false and users import the owner module.

| Owner | New public API targets | Intended role |
|---|---|---|
| Acquisition | ContentByteInput, ContentPullFormatDecoder, ContentPullDecoderCursor | Restricted single-iterator chunk source and associated-event pull factory/cursor contracts from S10-ADMISSION-AND-DRIVING |
| Formats | ContentJSONDecoder, ContentDelimitedTextDecoder, ContentDelimitedTextConfiguration, ContentTextDecoder | Explicit profile/configuration factories; no accepted record/receipt constructors |
| YAML | ContentYAMLDecoder | Factory for the named YAML document/stream profiles |
| TOML | ContentTOMLDecoder | Factory for toml-json-v1 |
| XML | ContentXMLDecoder | Factory for xml-tree-v1 |
| Markdown | ContentMarkdownDecoder, ContentMarkdownRepresentationRegistration | Front matter/body decoder and explicit registry registration of the two converters |
| Compiler | ContentBuiltinQualificationRegistration | Registers plain/html-text/fragment qualifiers and temporal/URL facet recognizers into host-frozen registries |

Factories accept immutable profile/configuration values, finite limit context and implementation identity, and produce the appropriate typed decoder cursor/pump. A decoder registration declares compatible extractor kinds and event-driving style. YAML/TOML/XML events become exact JSON only after native-kind mapping; Markdown additionally emits unqualified body/resource/hint metadata. These adapter-local event enums stay package-internal unless a real external typed extension use case requires a separately reviewed public type. Public factory registration functions may hide the concrete generic pipeline; they cannot erase it before compatibility validation.

ContentDelimitedTextConfiguration fixes delimiter by csv-v1/tsv-v1 identity, header policy firstRowHeaders or suppliedHeaders([JSONKey]), and declared limits. It has no coercion closures, locale, trim, null sentinel or width-repair options in V1. ContentJSONDecoder chooses document/root-array/NDJSON profile explicitly; sequence framing is not inferred from root contents. ContentTextDecoder chooses document/lines explicitly. New public overload spelling can change for actual Swift 6.4 isolation/type-checking only while preserving these semantics and updating the register.

Private targets added: CContentYAML (LibYAML), CContentTOML (C ABI plus C++17 toml++), CContentXML (Expat), CContentMarkdown (cmark-gfm core), CContentHTML (Lexbor), _ContentURLSupport (Core + WebURL), _ContentHTMLSupport (Core + _ContentURLSupport + CContentHTML). Compiler adds the two support targets; HTTP adds _ContentURLSupport for S11's shared parsed-URL policy boundary. Neither support target imports Compiler, so there is no cycle. Markdown adds Compiler and CContentMarkdown; YAML/TOML/XML add only their private C target. ContentCollectionsFormats keeps Core/Acquisition and public JSON/JSONStreaming. Core still depends solely on JSON. The 16 root products and separate Liquid distribution remain unchanged. Private target names are reserved implementation names, not stable public imports or extra products.

Root resolution accepts the selected WebURL package's transitive manifest dependencies even for clients that do not compile integrations/tests. Native source trees are pinned vendored files inside their private targets, not remote SwiftPM subdirectory dependencies or system-library version guesses. S15/S16 produce explicit source lists/config headers and a reproducible source inventory/patch ledger, not a runtime download/plugin. C++ runtime is required only by TOML/native CLI consumers, not Core. Root cxxLanguageStandard may be set to cxx17 without enabling public Swift C++ interop. Avoid unsafe SwiftPM flags that prevent downstream package consumption.

Compiler's built-in fragment support deliberately compiles HTML/URL dependencies; Core/Schema/Acquisition/Storage consumers do not. Markdown product now compiles Compiler, including its actual future JSONTransform dependency. A separate decoder-only product is not part of the 16-product V1 roster. This is the concrete choice within S02's permitted edge, not a claim that importing Markdown is currently buildable before JSONTransform exists.
