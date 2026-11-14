import ContentCollectionsCore
import ContentCollectionsAcquisition
import JSON

extension ContentSourceRecord {
    /// Returns the exact JSON value of the implemented memory-document route.
    /// The record owns the admitted value; an independently retained raw JSON
    /// export is host-owned. Other record profiles must provide their own
    /// qualified payload projection before this method can accept them.
    public func jsonPayload() throws -> JSON {
        guard let owner = payloadOwner as? _ContentMemoryJSONRootRecord else {
            throw ContentFailure(code:.incompatibleAdapterProfile,phase:.acquisition)
        }
        return owner.value
    }
}
