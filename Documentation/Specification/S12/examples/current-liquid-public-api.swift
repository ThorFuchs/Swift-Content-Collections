// Source-grounded example only. Not compiled/executed in this specification session.
+// Dependency: Liquid at 1c37b11f1487453772aaae9e6be0cfd75ab2af01.
+// Ordinary-values profile; this is not the required closed-system integration.
+import Foundation
+import Liquid
+
+@main
+struct PreparedOrdinaryConsumer {
+    static func main() async throws {
+        let engine = LiquidEngine(
+            limits: LiquidLimits(sourceBytes: 4096, outputBytes: 4096,
+                                 loopIterations: 100, nestingDepth: 16,
+                                 renderSteps: 10000, contextValues: 100),
+            strictFilters: true,
+            referenceTime: Date(timeIntervalSince1970: 0)
+        )
+        let context = LiquidObject([.init("title", .string("Swift & Content"))])
+        let root = "{% render 'card', title: title %}"
+        let partials = ["card.liquid": "<h1>{{ title | escape }}</h1>"]
+        let inspection = try engine.inspectDependencies(
+            template: root, templates: partials, syntaxMode: .strict,
+            analysisLimits: LiquidDependencyLimits(templates: 2, nameBytes: 64, edges: 4)
+        )
+        precondition(inspection.missingReferences.isEmpty)
+        precondition(inspection.dynamicReferences.isEmpty && inspection.cycles.isEmpty)
+        let output = try await engine.render(
+            template: root, context: context, templates: partials, syntaxMode: .strict
+        )
+        precondition(output == "<h1>Swift &amp; Content</h1>")
+        print(output)
+    }
+}
+