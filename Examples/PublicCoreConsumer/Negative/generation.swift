import ContentCollectionsCore
func forbidden() throws { _ = try ContentGenerationID(verifiedBytes: Array(repeating: 1, count: 16)) }
