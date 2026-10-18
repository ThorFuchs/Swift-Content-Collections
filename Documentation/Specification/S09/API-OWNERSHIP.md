# S09 ownership and graph delta

The cumulative API register retains all 135 prior owners and adds the S09 types in the API chapter. No owner moves and no root product is added. Core gains only the opaque immutable ContentPageContinuation. Storage owns codec/verification/coordination/reference-memory implementation; SQLiteStore owns the native backend/configuration and private CSQLite code.

The root node/edge graph and 16 products remain unchanged. registers/module-graph.json explicitly adds the private external Storage -> apple/swift-crypto/Crypto dependency (D-S09-11). Its compatible version/toolchain pin is S15 work. Core still imports only the exact JSON foundation. No public signature exposes Crypto, CSQLite, an OS file descriptor or Compiler-owned executable type.

Public backend protocols exchange bounded unqualified data/replies. Package-controlled verification gates issue accepted Core handles. Cross-module access must be consumer-tested; unchecked public constructors are not an implementation shortcut. The facade keeps explicit aliases/forwards and no @_exported import.

The physical native configuration is not a source grant or parser input. Compiler and host establish the admitted store/backend/profile; source manifests cannot install a backend or enlarge native filesystem authority. In-memory/file-free logical behavior does not establish WASI/other-target Crypto/runtime support; S15 qualifies each target explicitly.
