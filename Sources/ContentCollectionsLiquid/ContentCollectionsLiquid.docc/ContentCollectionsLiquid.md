# ``ContentCollectionsLiquid``

Render a content snapshot with Swift-Liquid 4.

## Overview

``ContentLiquid`` projects a `ContentSnapshot` once into Liquid values. Use its ordinary
context for plain templates, or its resident system-value environment for the closed-system
profile with `.$value`, `.$html` and `.$descriptor` decorations. Both default to Swift-Liquid's
`.site` limits, which hold a site of about 1,000 Markdown entries.

```swift
import ContentCollections
import ContentCollectionsLiquid

let liquid = try ContentLiquid(snapshot: snapshot)
let html = try await liquid.engine().render(template: source, context: liquid.context)
```

This module is built only with the package trait `Liquid`, which is on by default.
