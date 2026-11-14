import ContentCollectionsAcquisition
func unavailable(_ session: ContentSourceSession) async { _ = await session.abort() }
