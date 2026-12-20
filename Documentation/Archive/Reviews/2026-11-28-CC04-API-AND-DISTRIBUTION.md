# CC04 API and distribution review

This is a review of the declarations exported by the package manifests, not an
API freeze. The proposed classifications apply to the public members of each
listed type as well as the types themselves. CC06 must resolve the open items
before freezing 1.x. No declaration is removed in CC04.

## Surface inventory

| Surface | Classification and review |
| --- | --- |
| `ContentConfiguration`, `ContentCollectionDefinition`, `ContentMode`, `ContentSource`, `ContentIDStrategy`, `ContentReference`, `ContentReferences`, `ContentFormatRegistry` and manifest initializers | Intended v1 configuration API. Manifest declarations and Swift definitions share execution semantics; manifest transforms are explicitly file-backed. The manifest offers the established finite defaults, not every Swift-only per-definition native limit. |
| `ContentMaterializationDefinition`, `ContentTransformSource`, `ContentReferenceBinding` and its `MissingPolicy` | Intended v1 preparation API. The retained string initializer means inline source; the `transform` property is now `.inline` or `.file`, a documented pre-1.0 migration. Binding names, declaration order and exact pointer identity are contractual. |
| `ContentLimits`, `ContentMaterializationLimits`, native `JSONTransformLimits` parameters | Intended policies; CC06 must review defaults, integer types, native dependency exposure and source/binary compatibility. These are finite logical limits, not an RSS or elapsed-time guarantee. |
| `ContentLoader`, `ContentStore`, `ContentSnapshot`, `ContentGeneration`, `ContentRecords`, `ContentEntry`, `ContentBody`, `ContentPropertyAnnotations` | Intended v1 loading and immutable snapshot API. Exact JSON values, source order, optional IDs, exact ID/key identity and snapshot-local authored annotations are contractual. Generation inputs and overlapping core publication remain CC05 reviews. |
| `ContentViewDefinition`, `ContentView`, `ContentView.Group`, `ContentFilter`, `ContentMissingPolicy`, `ContentSortKey` and its ordering/missing enums | Intended v1 view API. Keep missing/null and ordering policies explicit; views may read prepared records. |
| `ContentError`, `ContentError.Code`, `ContentLocation`, `ContentLoadFailure` | Intended v1 diagnostics. Cancellation remains `CancellationError`, not a fabricated content diagnostic; CC06 must review the exhaustiveness and compatibility of public error codes. |
| `ContentFormat`, `ContentFormatContext`, `ContentDecodedItem`, `ContentLineMap`, `JSONContentFormat` and its `Layout`, `ContentFrontmatterDecoder` | Intended extension surface, subject to CC06 review of whether all context and line-map details, including exposed Swift-JSON types, must be stable. Keep only one format abstraction. |
| `MarkdownContentFormat`, `YAMLContentFormat` and `Layout`, `YAMLFrontmatterDecoder`, `TOMLContentFormat`, `CSVContentFormat` and its `EmptyCell`/`Typing`; their `ContentFormat` and `ContentFormatRegistry` convenience extensions | Intended v1 format products and configuration entry points. Their underlying Markdown, YAML, TOML and CSV dependencies remain separate portfolio libraries. |
| `ContentLiquid`, `ContentLiquidError`, `NumberPolicy`, `Projection`, `Options`, `MarkdownPolicy`, `MarkdownPolicyError`, `entry`, `filters`, `engine`, and the resident-environment overloads | Intended adapter API, subject to the distribution decision. Ordinary Liquid projection remains supported. Resident descriptors and Markdown representations require explicit selection and native admission limits. CC06 should review overload ergonomics without adding another value model. |
| `swift-content` check/export options, output, atomic replacement and exit codes | Intended command interface: 0 success, 1 content/output failure, 2 usage/configuration/compilation failure, 130 cancellation. CLI spelling and structured diagnostics need the same compatibility review as Swift APIs. |
| `ContentCLI`, `CLIStreams`, `CLIExit` | Implementation detail: the `ContentCLI` target is not a distributable library product. Its public declarations support the executable and tests; consider package-level access in CC06 rather than promising them as consumer API. |

The adapter exposes ordinary `LiquidValue` projection and the released
`LiquidSystemEnvironment` separately. Neither adapter API supplies a general
HTML sanitizer. `ContentBody` contains prepared source and HTML; a host's
explicit Markdown policy establishes the trust boundary. The reference host's
URL filter is application policy, not a new library API.

## Disposable external consumer spike

Two Git-based experimental candidates were made **outside the checkout**, from
CC04 commit `34caf16b1693bde9844b5d4a2e9a19f8cc2c4ebd`. Their temporary tags
exist only in those disposable local repositories; no tag or release was pushed:

| Experiment | Local qualification tag and revision | Manifest-only change |
| --- | --- | --- |
| A: optional root product | `cc04-qualification-optional` at `5466fd26da1afc723da91160feee0c29ee092071` | Add Swift-Liquid dependency and an adapter target/product pointing at the existing integration sources. |
| B: separate package | `cc04-qualification-adapter` at `80733c5217c584c0383c0827ff8aecb5f9f20273` | Copy the adapter into a temporary Git package and replace its `../..` path with the exact root candidate revision. |

For each option, a separate SwiftPM executable outside the checkout resolved its
own `Package.resolved`, imported the core and adapter products, loaded a real
schema-validated JSON record and rendered `External consumer` through the
closed-system resident Liquid engine. The root and adapter candidate URLs were
local Git URLs; the portfolio dependencies were resolved from their published
remote repositories. This proves composition and execution of the two package
shapes, not a published network distribution. The temporary named local package
aliases produced SwiftPM deprecation warnings; public package identities should
use the modern URL-based form.

Both consumer lockfiles resolved Swift-JSON 1.10.0
`564ca8ce5ea057edc847666c4223da20084fc59c`, Swift-Liquid 2.0.0
`390016a96a64a558bdc7844a0a456bf601156307`, Swift-GFM 1.1.0
`9a4176be3bda0953f4ddb91ec63de77d1ad230fa`, Swift-YAML 0.1.1
`352d5ff5b690ab3079ef2926c7240b9c780f0fb0`, Swift-TOML 0.1.1
`5c84c99ed6cea042a86ab1ce6a1086ec7b62db40`, Swift-CSV 0.1.1
`d44ae18a97aad5ca563930ee2a75dcdf4c582631`, swift-argument-parser 1.8.2
`6a52f3251125d74daf04fcbd5e6f08a75d074382`, swift-crypto 5.2.0
`b0b1963823fe828065ef49c09c8c9489f43cf7be`, and swift-asn1 1.7.5
`97fd57437fc94cfa6b62f2b8f84c50f433534e17`. B additionally resolved the
root candidate at `34caf16b1693bde9844b5d4a2e9a19f8cc2c4ebd` and its adapter
candidate above. These independently resolved versions are not edits to the
repository's qualification lockfiles.

Two additional core-only consumer resolutions tested package-graph effects.
With A, SwiftPM still resolved Swift-Liquid 2.0.0 even though the consumer chose
only `ContentCollections`; with B's root package it did not resolve Liquid.
This is a resolution result, not a claim about binary linking.

**Recommendation for CC06:** publish the adapter as a separately consumable,
independently versioned package, with a compatible released core requirement.
This preserves a Liquid-free core-only dependency graph and independent adapter
release cadence, at the cost of a separate repository/release and coordinated
compatibility testing. The current nested `../..` package is only a development
arrangement: a standalone Git checkout does not contain that relative core.
Choosing A would avoid a split and use one version, but adds Liquid to root
package resolution. No split or distribution manifest change is authorized by
this spike. CC06 must approve the hosting, published core and adapter version
requirements, external consumer qualification and release order.

## Remaining acceptance criteria

**CC05** should demonstrate finite admission while reading manifests and base
content, including oversized and non-regular inputs; specify and test the
filesystem confinement and concurrent-mutation model; bound traversal of base
references and temporary resident-tree construction; deterministically test
cancellation immediately before publication and overlapping core reloads; and
review generation encoding against exact identity, ordering and relevant policy
changes. Preserve prior snapshots on every failure. The CC04 host ticket is
host-local and does not settle the separate core-reload contract.

**CC06** should obtain approval for the adapter's actual hosting and compatible
version requirements, qualify its real public package URL and clean external
consumers, document the chosen release order, resolve the API review exceptions
above, complete DocC and README coverage, and freeze the public Swift and CLI
contracts. RC1 must qualify the exact release candidates and their resolved
dependency graphs across the supported platforms. Publishing 1.0.0 remains a
separate control-tower decision; a static publisher remains post-v1.
