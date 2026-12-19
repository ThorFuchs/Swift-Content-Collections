# Using Content Collections without Liquid

Depend on the core alone when you only need loaded, validated content.

## Overview

The Liquid adapter (`ContentCollectionsLiquid`) and the `swift-content` tool sit behind the
package traits `Liquid` and `CLI`. Both are on by default. Turn them off and SwiftPM
resolves neither Swift-Liquid nor swift-argument-parser:

```swift
dependencies: [
    .package(url: "https://github.com/ThorFuchs/Swift-Content-Collections.git",
             branch: "main", traits: []),
],
targets: [
    .target(name: "App", dependencies: [
        .product(name: "ContentCollections", package: "Swift-Content-Collections"),
        .product(name: "ContentCollectionsMarkdown", package: "Swift-Content-Collections"),
    ]),
]
```

The format products (`ContentCollectionsMarkdown`, `ContentCollectionsYAML`,
`ContentCollectionsTOML`, `ContentCollectionsCSV`) need no trait. The example package
`Examples/CoreOnly` builds this way, and CI checks that it resolves no gated dependency.
