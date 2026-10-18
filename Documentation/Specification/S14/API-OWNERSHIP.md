# S14 public ownership

registers/api-ownership.json contains 239 cumulative type targets. Existing 228 rows are byte-value unchanged from S13. Eleven new pure Core contracts are listed with semantic signatures in specification/S14-COMPATIBILITY-AND-APIS.md. Existing ContentBudgetContext/Metric/Lease/Failure keep their Core ownership and gain the specified allowance/snapshot refinements. ContentCleanupReport stays in Acquisition; other owners use the common Core cleanup disposition without importing Acquisition.

Root products remain 16 and targets 26, including the existing private C/digest/URL/HTML support. Concrete synchronized ledgers belong to executing services within existing dependency edges. Storage reading/export never depends on Compiler. Liquid/Vapor remain separate repositories. Restricted authority/issuer transitions remain controlled by their actual producer/verifier even though observation records are copyable public values.
