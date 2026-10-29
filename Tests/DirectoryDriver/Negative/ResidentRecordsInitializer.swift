import ContentCollectionsStorage
import ContentCollectionsCore
func forbidden(_ root:ContentArtifactRecord,_ directory:ContentArtifactRecord,_ pair:_SCCRootArtifactPair) -> _SCCResidentArtifactRecords {.init(root,directory,identity:nil,pair:pair,index:nil)}
