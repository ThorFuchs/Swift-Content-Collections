import ContentCollectionsAcquisition
func unavailable(_ session: ContentSourceSession) async throws { _ = try await session.abortFinal() }
