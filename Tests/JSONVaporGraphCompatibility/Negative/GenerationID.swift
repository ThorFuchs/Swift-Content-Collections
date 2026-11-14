import ContentCollectionsCore

// An external consumer cannot mint an accepted generation identifier.
let forged = try ContentGenerationID(verifiedBytes: Array(repeating: 1, count: 16))
print(forged)
