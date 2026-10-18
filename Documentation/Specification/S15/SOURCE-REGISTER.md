# S15 exact public source inspection

64 exact UTF8 source snapshots were fetched at immutable Git revisions. The checker verifies their Git blob identities. Source files include selected manifests/native public headers/build options/licenses and actual Liquid/Vapor interfaces. No Content implementation or complete vendored engine was built. The 3.7MB Wuffs generated C leaf is recorded by its upstream tree/blob identity for later verified vendoring; it is not falsely counted as a copied source snapshot.

| Repository/path | Exact commit |
|---|---|
| [ThorFuchs/Swift-JSON/Package.swift](https://github.com/ThorFuchs/Swift-JSON/blob/1a0306d076a08c8c43281f91412a11cd744ff3f6/Package.swift) | `1a0306d076a08c8c43281f91412a11cd744ff3f6` |
| [apple/swift-nio/Package.swift](https://github.com/apple/swift-nio/blob/6db9d9abd92ad7399b8a564cafbb87d3507245fa/Package.swift) | `6db9d9abd92ad7399b8a564cafbb87d3507245fa` |
| [apple/swift-nio-ssl/Package.swift](https://github.com/apple/swift-nio-ssl/blob/15e0b9e495786807272dd4891fa4bac76aa43034/Package.swift) | `15e0b9e495786807272dd4891fa4bac76aa43034` |
| [apple/swift-crypto/Package.swift](https://github.com/apple/swift-crypto/blob/1c80d3aff53fedc445b60692980cb4f19a618657/Package.swift) | `1c80d3aff53fedc445b60692980cb4f19a618657` |
| [karwa/swift-url/Package.swift](https://github.com/karwa/swift-url/blob/9306a962396a50d7d88e924afcd7ec67226763db/Package.swift) | `9306a962396a50d7d88e924afcd7ec67226763db` |
| [apple/swift-atomics/Package.swift](https://github.com/apple/swift-atomics/blob/0442cb5a3f98ab802acb777929fdb446bda11a34/Package.swift) | `0442cb5a3f98ab802acb777929fdb446bda11a34` |
| [apple/swift-collections/Package.swift](https://github.com/apple/swift-collections/blob/35a1edcb8ebd2bfe251d587f0b69e62af28f508c/Package.swift) | `35a1edcb8ebd2bfe251d587f0b69e62af28f508c` |
| [apple/swift-system/Package.swift](https://github.com/apple/swift-system/blob/869129b7bf4ecc57b97d0193ad29690ca2134750/Package.swift) | `869129b7bf4ecc57b97d0193ad29690ca2134750` |
| [apple/swift-asn1/Package.swift](https://github.com/apple/swift-asn1/blob/3b6410f7dee09eb33cdd26260c5fd47fda19b0e2/Package.swift) | `3b6410f7dee09eb33cdd26260c5fd47fda19b0e2` |
| [apple/swift-certificates/Package.swift](https://github.com/apple/swift-certificates/blob/ff86b924ead66f853b8baf91f3c41926a8f36177/Package.swift) | `ff86b924ead66f853b8baf91f3c41926a8f36177` |
| [karwa/swift-checkit/Package.swift](https://github.com/karwa/swift-checkit/blob/f2b91bd4ec068a0ab8a73051c0077d1e1b614b43/Package.swift) | `f2b91bd4ec068a0ab8a73051c0077d1e1b614b43` |
| [ThorFuchs/Swift-JSON/LICENSE](https://github.com/ThorFuchs/Swift-JSON/blob/1a0306d076a08c8c43281f91412a11cd744ff3f6/LICENSE) | `1a0306d076a08c8c43281f91412a11cd744ff3f6` |
| [apple/swift-nio/LICENSE.txt](https://github.com/apple/swift-nio/blob/6db9d9abd92ad7399b8a564cafbb87d3507245fa/LICENSE.txt) | `6db9d9abd92ad7399b8a564cafbb87d3507245fa` |
| [apple/swift-nio-ssl/LICENSE.txt](https://github.com/apple/swift-nio-ssl/blob/15e0b9e495786807272dd4891fa4bac76aa43034/LICENSE.txt) | `15e0b9e495786807272dd4891fa4bac76aa43034` |
| [apple/swift-crypto/LICENSE.txt](https://github.com/apple/swift-crypto/blob/1c80d3aff53fedc445b60692980cb4f19a618657/LICENSE.txt) | `1c80d3aff53fedc445b60692980cb4f19a618657` |
| [karwa/swift-url/LICENSE](https://github.com/karwa/swift-url/blob/9306a962396a50d7d88e924afcd7ec67226763db/LICENSE) | `9306a962396a50d7d88e924afcd7ec67226763db` |
| [apple/swift-nio/Sources/NIOPosix/Bootstrap.swift](https://github.com/apple/swift-nio/blob/6db9d9abd92ad7399b8a564cafbb87d3507245fa/Sources/NIOPosix/Bootstrap.swift) | `6db9d9abd92ad7399b8a564cafbb87d3507245fa` |
| [apple/swift-nio/Sources/NIOHTTP1/HTTPDecoder.swift](https://github.com/apple/swift-nio/blob/6db9d9abd92ad7399b8a564cafbb87d3507245fa/Sources/NIOHTTP1/HTTPDecoder.swift) | `6db9d9abd92ad7399b8a564cafbb87d3507245fa` |
| [pnggroup/libpng/png.h](https://github.com/pnggroup/libpng/blob/18ea3e9404a09f42d92f952a4c0d1dd3d688182a/png.h) | `18ea3e9404a09f42d92f952a4c0d1dd3d688182a` |
| [pnggroup/libpng/LICENSE.md](https://github.com/pnggroup/libpng/blob/18ea3e9404a09f42d92f952a4c0d1dd3d688182a/LICENSE.md) | `18ea3e9404a09f42d92f952a4c0d1dd3d688182a` |
| [pnggroup/libpng/pnglibconf.h.prebuilt](https://github.com/pnggroup/libpng/blob/18ea3e9404a09f42d92f952a4c0d1dd3d688182a/pnglibconf.h.prebuilt) | `18ea3e9404a09f42d92f952a4c0d1dd3d688182a` |
| [madler/zlib/zlib.h](https://github.com/madler/zlib/blob/767c4c947852e143f582c85f14cf573411df1b35/zlib.h) | `767c4c947852e143f582c85f14cf573411df1b35` |
| [madler/zlib/LICENSE](https://github.com/madler/zlib/blob/767c4c947852e143f582c85f14cf573411df1b35/LICENSE) | `767c4c947852e143f582c85f14cf573411df1b35` |
| [libjpeg-turbo/libjpeg-turbo/src/jpeglib.h](https://github.com/libjpeg-turbo/libjpeg-turbo/blob/2fa570c514a4b0e70342ef8b32ce1cda21b85710/src/jpeglib.h) | `2fa570c514a4b0e70342ef8b32ce1cda21b85710` |
| [libjpeg-turbo/libjpeg-turbo/LICENSE.md](https://github.com/libjpeg-turbo/libjpeg-turbo/blob/2fa570c514a4b0e70342ef8b32ce1cda21b85710/LICENSE.md) | `2fa570c514a4b0e70342ef8b32ce1cda21b85710` |
| [google/wuffs/example/gifplayer/gifplayer.c](https://github.com/google/wuffs/blob/2a6876f8bbd36cda1f29472fb67fe7792fad4a0e/example/gifplayer/gifplayer.c) | `2a6876f8bbd36cda1f29472fb67fe7792fad4a0e` |
| [google/wuffs/LICENSE](https://github.com/google/wuffs/blob/2a6876f8bbd36cda1f29472fb67fe7792fad4a0e/LICENSE) | `2a6876f8bbd36cda1f29472fb67fe7792fad4a0e` |
| [google/wuffs/LICENSE-APACHE](https://github.com/google/wuffs/blob/2a6876f8bbd36cda1f29472fb67fe7792fad4a0e/LICENSE-APACHE) | `2a6876f8bbd36cda1f29472fb67fe7792fad4a0e` |
| [google/wuffs/LICENSE-MIT](https://github.com/google/wuffs/blob/2a6876f8bbd36cda1f29472fb67fe7792fad4a0e/LICENSE-MIT) | `2a6876f8bbd36cda1f29472fb67fe7792fad4a0e` |
| [webmproject/libwebp/src/webp/decode.h](https://github.com/webmproject/libwebp/blob/0464ce36981fc8169f69923eb6957dd46848967a/src/webp/decode.h) | `0464ce36981fc8169f69923eb6957dd46848967a` |
| [webmproject/libwebp/src/webp/demux.h](https://github.com/webmproject/libwebp/blob/0464ce36981fc8169f69923eb6957dd46848967a/src/webp/demux.h) | `0464ce36981fc8169f69923eb6957dd46848967a` |
| [webmproject/libwebp/COPYING](https://github.com/webmproject/libwebp/blob/0464ce36981fc8169f69923eb6957dd46848967a/COPYING) | `0464ce36981fc8169f69923eb6957dd46848967a` |
| [AOMediaCodec/libavif/include/avif/avif.h](https://github.com/AOMediaCodec/libavif/blob/b1e4d339c1ff5b547664c85f1713279f4997d694/include/avif/avif.h) | `b1e4d339c1ff5b547664c85f1713279f4997d694` |
| [AOMediaCodec/libavif/LICENSE](https://github.com/AOMediaCodec/libavif/blob/b1e4d339c1ff5b547664c85f1713279f4997d694/LICENSE) | `b1e4d339c1ff5b547664c85f1713279f4997d694` |
| [AOMediaCodec/libavif/CMakeLists.txt](https://github.com/AOMediaCodec/libavif/blob/b1e4d339c1ff5b547664c85f1713279f4997d694/CMakeLists.txt) | `b1e4d339c1ff5b547664c85f1713279f4997d694` |
| [videolan/dav1d/include/dav1d/dav1d.h](https://github.com/videolan/dav1d/blob/d7a83f6e0f9360188a38ceae0883f3d132d87b47/include/dav1d/dav1d.h) | `d7a83f6e0f9360188a38ceae0883f3d132d87b47` |
| [videolan/dav1d/COPYING](https://github.com/videolan/dav1d/blob/d7a83f6e0f9360188a38ceae0883f3d132d87b47/COPYING) | `d7a83f6e0f9360188a38ceae0883f3d132d87b47` |
| [videolan/dav1d/meson_options.txt](https://github.com/videolan/dav1d/blob/d7a83f6e0f9360188a38ceae0883f3d132d87b47/meson_options.txt) | `d7a83f6e0f9360188a38ceae0883f3d132d87b47` |
| [yaml/libyaml/include/yaml.h](https://github.com/yaml/libyaml/blob/90a56d4500aa1a1798514c5cb55c3ad4cb095f94/include/yaml.h) | `90a56d4500aa1a1798514c5cb55c3ad4cb095f94` |
| [marzer/tomlplusplus/include/toml%2B%2B/impl/preprocessor.hpp](https://github.com/marzer/tomlplusplus/blob/1e8829b793b66ad17011732a146b8077d379b011/include/toml%2B%2B/impl/preprocessor.hpp) | `1e8829b793b66ad17011732a146b8077d379b011` |
| [libexpat/libexpat/expat/CMakeLists.txt](https://github.com/libexpat/libexpat/blob/628f49ba13f789b2f94e678367c8d5da474c12bc/expat/CMakeLists.txt) | `628f49ba13f789b2f94e678367c8d5da474c12bc` |
| [github/cmark-gfm/CMakeLists.txt](https://github.com/github/cmark-gfm/blob/27d942c8b0a62d192f616e5bf3578f4b6a89e180/CMakeLists.txt) | `27d942c8b0a62d192f616e5bf3578f4b6a89e180` |
| [lexbor/lexbor/CMakeLists.txt](https://github.com/lexbor/lexbor/blob/f4cbbcd91359a0ec9499e3ce7e263de629482d61/CMakeLists.txt) | `f4cbbcd91359a0ec9499e3ce7e263de629482d61` |
| [sqlite/sqlite/VERSION](https://github.com/sqlite/sqlite/blob/43a48f77585a88940c727f33682151418f544059/VERSION) | `43a48f77585a88940c727f33682151418f544059` |
| [yaml/libyaml/License](https://github.com/yaml/libyaml/blob/90a56d4500aa1a1798514c5cb55c3ad4cb095f94/License) | `90a56d4500aa1a1798514c5cb55c3ad4cb095f94` |
| [marzer/tomlplusplus/LICENSE](https://github.com/marzer/tomlplusplus/blob/1e8829b793b66ad17011732a146b8077d379b011/LICENSE) | `1e8829b793b66ad17011732a146b8077d379b011` |
| [libexpat/libexpat/expat/COPYING](https://github.com/libexpat/libexpat/blob/628f49ba13f789b2f94e678367c8d5da474c12bc/expat/COPYING) | `628f49ba13f789b2f94e678367c8d5da474c12bc` |
| [github/cmark-gfm/COPYING](https://github.com/github/cmark-gfm/blob/27d942c8b0a62d192f616e5bf3578f4b6a89e180/COPYING) | `27d942c8b0a62d192f616e5bf3578f4b6a89e180` |
| [lexbor/lexbor/LICENSE](https://github.com/lexbor/lexbor/blob/f4cbbcd91359a0ec9499e3ce7e263de629482d61/LICENSE) | `f4cbbcd91359a0ec9499e3ce7e263de629482d61` |
| [sqlite/sqlite/manifest.uuid](https://github.com/sqlite/sqlite/blob/43a48f77585a88940c727f33682151418f544059/manifest.uuid) | `43a48f77585a88940c727f33682151418f544059` |
| [sqlite/sqlite/LICENSE.md](https://github.com/sqlite/sqlite/blob/43a48f77585a88940c727f33682151418f544059/LICENSE.md) | `43a48f77585a88940c727f33682151418f544059` |
| [sqlite/sqlite/tool/mksqlite3c.tcl](https://github.com/sqlite/sqlite/blob/43a48f77585a88940c727f33682151418f544059/tool/mksqlite3c.tcl) | `43a48f77585a88940c727f33682151418f544059` |
| [karwa/swift-checkit/LICENSE](https://github.com/karwa/swift-checkit/blob/f2b91bd4ec068a0ab8a73051c0077d1e1b614b43/LICENSE) | `f2b91bd4ec068a0ab8a73051c0077d1e1b614b43` |
| [apple/swift-nio-ssl/Sources/NIOSSL/NIOSSLClientHandler.swift](https://github.com/apple/swift-nio-ssl/blob/15e0b9e495786807272dd4891fa4bac76aa43034/Sources/NIOSSL/NIOSSLClientHandler.swift) | `15e0b9e495786807272dd4891fa4bac76aa43034` |
| [ThorFuchs/Swift-Liquid/Sources/Liquid/LiquidRenderMetrics.swift](https://github.com/ThorFuchs/Swift-Liquid/blob/80fc06cfe3ab4bda764c088df489b14d3a7882a7/Sources/Liquid/LiquidRenderMetrics.swift) | `80fc06cfe3ab4bda764c088df489b14d3a7882a7` |
| [ThorFuchs/Swift-Liquid/Package.swift](https://github.com/ThorFuchs/Swift-Liquid/blob/80fc06cfe3ab4bda764c088df489b14d3a7882a7/Package.swift) | `80fc06cfe3ab4bda764c088df489b14d3a7882a7` |
| [ThorFuchs/Swift-Liquid-Vapor/Package.swift](https://github.com/ThorFuchs/Swift-Liquid-Vapor/blob/2bdfb66df1884d36050aedf62b06209983d43436/Package.swift) | `2bdfb66df1884d36050aedf62b06209983d43436` |
| [ThorFuchs/Swift-Liquid/Sources/Liquid/LiquidValue.swift](https://github.com/ThorFuchs/Swift-Liquid/blob/80fc06cfe3ab4bda764c088df489b14d3a7882a7/Sources/Liquid/LiquidValue.swift) | `80fc06cfe3ab4bda764c088df489b14d3a7882a7` |
| [ThorFuchs/Swift-Liquid/Sources/Liquid/LiquidEngine.swift](https://github.com/ThorFuchs/Swift-Liquid/blob/80fc06cfe3ab4bda764c088df489b14d3a7882a7/Sources/Liquid/LiquidEngine.swift) | `80fc06cfe3ab4bda764c088df489b14d3a7882a7` |
| [ThorFuchs/Swift-Liquid/Sources/Liquid/LiquidLimits.swift](https://github.com/ThorFuchs/Swift-Liquid/blob/80fc06cfe3ab4bda764c088df489b14d3a7882a7/Sources/Liquid/LiquidLimits.swift) | `80fc06cfe3ab4bda764c088df489b14d3a7882a7` |
| [ThorFuchs/Swift-Liquid-Vapor/Documentation/References/UPSTREAM_LOCK.json](https://github.com/ThorFuchs/Swift-Liquid-Vapor/blob/2bdfb66df1884d36050aedf62b06209983d43436/Documentation/References/UPSTREAM_LOCK.json) | `2bdfb66df1884d36050aedf62b06209983d43436` |
| [ThorFuchs/Swift-Liquid-Vapor/Sources/LiquidVapor/LiquidVaporRenderer.swift](https://github.com/ThorFuchs/Swift-Liquid-Vapor/blob/2bdfb66df1884d36050aedf62b06209983d43436/Sources/LiquidVapor/LiquidVaporRenderer.swift) | `2bdfb66df1884d36050aedf62b06209983d43436` |
| [ThorFuchs/Swift-Liquid-Vapor/Sources/LiquidVapor/LiquidVaporTemplates.swift](https://github.com/ThorFuchs/Swift-Liquid-Vapor/blob/2bdfb66df1884d36050aedf62b06209983d43436/Sources/LiquidVapor/LiquidVaporTemplates.swift) | `2bdfb66df1884d36050aedf62b06209983d43436` |
| [ThorFuchs/Swift-Liquid-Vapor/Sources/LiquidVapor/LiquidVaporContextEncoder.swift](https://github.com/ThorFuchs/Swift-Liquid-Vapor/blob/2bdfb66df1884d36050aedf62b06209983d43436/Sources/LiquidVapor/LiquidVaporContextEncoder.swift) | `2bdfb66df1884d36050aedf62b06209983d43436` |

Selected-release commit observations and current sibling head observations are recorded separately. Native source snapshot selection does not imply a stable vendor release or release-security certification. Full notice/component inventory and generated sources are actual build tasks.
