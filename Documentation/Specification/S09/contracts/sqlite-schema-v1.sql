-- S09 V1 coordination DDL. Applying this is not a native durability qualification.
-- Native creation sets/checks profile pragmas separately, before normal access.
CREATE TABLE store_info (
 singleton INTEGER PRIMARY KEY CHECK(singleton=1),
 store_id BLOB NOT NULL CHECK(length(store_id)=16),
 lock_nonce BLOB NOT NULL CHECK(length(lock_nonce)=16),
 profile_revision BLOB NOT NULL CHECK(length(profile_revision)=32),
 schema_version INTEGER NOT NULL CHECK(schema_version=1),
 maintenance_required INTEGER NOT NULL CHECK(maintenance_required IN(0,1))
) STRICT;
CREATE TABLE sessions (
 session_id BLOB PRIMARY KEY CHECK(length(session_id)=16),
 owner_nonce BLOB NOT NULL CHECK(length(owner_nonce)=16),
 profile_revision BLOB NOT NULL CHECK(length(profile_revision)=32)
) WITHOUT ROWID, STRICT;
CREATE TABLE objects (
 object_id BLOB PRIMARY KEY CHECK(length(object_id)=32),
 object_kind INTEGER NOT NULL CHECK(object_kind IN(1,2)),
 frame BLOB NOT NULL CHECK(length(frame) BETWEEN 7 AND 65600)
) WITHOUT ROWID, STRICT;
CREATE TABLE object_edges (
 parent_id BLOB NOT NULL REFERENCES objects(object_id) ON DELETE CASCADE,
 slot BLOB NOT NULL CHECK(length(slot)=8),
 child_id BLOB NOT NULL REFERENCES objects(object_id) ON DELETE RESTRICT,
 PRIMARY KEY(parent_id,slot)
) WITHOUT ROWID, STRICT;
CREATE INDEX object_edges_child ON object_edges(child_id);
CREATE TABLE blob_layouts (
 blob_id BLOB PRIMARY KEY CHECK(length(blob_id)=32),
 byte_root BLOB NOT NULL REFERENCES objects(object_id) ON DELETE RESTRICT,
 byte_length BLOB NOT NULL CHECK(length(byte_length)=8),
 node_count BLOB NOT NULL CHECK(length(node_count)=8),
 verification_profile BLOB NOT NULL CHECK(length(verification_profile)=32)
) WITHOUT ROWID, STRICT;
CREATE TABLE artifact_records (
 revision_id BLOB PRIMARY KEY CHECK(length(revision_id)=32),
 descriptor_blob BLOB NOT NULL REFERENCES blob_layouts(blob_id) ON DELETE RESTRICT,
 payload_blob BLOB NOT NULL REFERENCES blob_layouts(blob_id) ON DELETE RESTRICT,
 kind TEXT NOT NULL CHECK(length(kind)>0),
 format TEXT NOT NULL CHECK(length(format)>0)
) WITHOUT ROWID, STRICT;
CREATE TABLE artifact_dependencies (
 parent_revision BLOB NOT NULL REFERENCES artifact_records(revision_id) ON DELETE CASCADE,
 ordinal BLOB NOT NULL CHECK(length(ordinal)=8),
 role BLOB NOT NULL CHECK(length(role) BETWEEN 1 AND 8192),
 child_revision BLOB NOT NULL REFERENCES artifact_records(revision_id) ON DELETE RESTRICT,
 PRIMARY KEY(parent_revision,role,ordinal)
) WITHOUT ROWID, STRICT;
CREATE INDEX artifact_dependencies_child ON artifact_dependencies(child_revision);
CREATE TABLE generations (
 generation_id BLOB PRIMARY KEY CHECK(length(generation_id)=16),
 build_id BLOB NOT NULL UNIQUE CHECK(length(build_id)=16),
 scope_id BLOB NOT NULL CHECK(length(scope_id) BETWEEN 1 AND 8192),
 state INTEGER NOT NULL CHECK(state BETWEEN 0 AND 4),
 ever_activated INTEGER NOT NULL CHECK(ever_activated IN(0,1)),
 manifest_revision BLOB CHECK(manifest_revision IS NULL OR length(manifest_revision)=32)
) WITHOUT ROWID, STRICT;
CREATE TABLE scopes (
 scope_id BLOB PRIMARY KEY CHECK(length(scope_id) BETWEEN 1 AND 8192),
 selection_epoch BLOB NOT NULL CHECK(length(selection_epoch)=8),
 active_generation BLOB REFERENCES generations(generation_id) ON DELETE RESTRICT,
 authority_revision BLOB NOT NULL CHECK(length(authority_revision)=32),
 authority_artifact BLOB NOT NULL REFERENCES artifact_records(revision_id) ON DELETE RESTRICT
) WITHOUT ROWID, STRICT;
CREATE TABLE preparations (
 preparation_id BLOB PRIMARY KEY CHECK(length(preparation_id)=16),
 owner_session BLOB REFERENCES sessions(session_id) ON DELETE SET NULL,
 generation_id BLOB NOT NULL UNIQUE REFERENCES generations(generation_id) ON DELETE RESTRICT,
 state INTEGER NOT NULL CHECK(state BETWEEN 0 AND 3),
 expected_context BLOB NOT NULL CHECK(length(expected_context) BETWEEN 1 AND 65536)
) WITHOUT ROWID, STRICT;
CREATE TABLE stage_objects (
 preparation_id BLOB NOT NULL REFERENCES preparations(preparation_id) ON DELETE CASCADE,
 object_id BLOB NOT NULL REFERENCES objects(object_id) ON DELETE RESTRICT,
 PRIMARY KEY(preparation_id,object_id)
) WITHOUT ROWID, STRICT;
CREATE TABLE stage_artifacts (
 preparation_id BLOB NOT NULL REFERENCES preparations(preparation_id) ON DELETE CASCADE,
 revision_id BLOB NOT NULL REFERENCES artifact_records(revision_id) ON DELETE RESTRICT,
 PRIMARY KEY(preparation_id,revision_id)
) WITHOUT ROWID, STRICT;
CREATE TABLE generation_artifacts (
 generation_id BLOB NOT NULL REFERENCES generations(generation_id) ON DELETE RESTRICT,
 revision_id BLOB NOT NULL REFERENCES artifact_records(revision_id) ON DELETE RESTRICT,
 PRIMARY KEY(generation_id,revision_id)
) WITHOUT ROWID, STRICT;
CREATE TABLE generation_roots (
 generation_id BLOB NOT NULL REFERENCES generations(generation_id) ON DELETE RESTRICT,
 role BLOB NOT NULL CHECK(length(role) BETWEEN 1 AND 8192),
 object_id BLOB NOT NULL REFERENCES objects(object_id) ON DELETE RESTRICT,
 PRIMARY KEY(generation_id,role,object_id)
) WITHOUT ROWID, STRICT;
CREATE TABLE seals (
 generation_id BLOB PRIMARY KEY REFERENCES generations(generation_id) ON DELETE RESTRICT,
 manifest_revision BLOB NOT NULL CHECK(length(manifest_revision)=32),
 manifest_blob BLOB NOT NULL REFERENCES blob_layouts(blob_id) ON DELETE RESTRICT,
 read_catalog_blob BLOB NOT NULL REFERENCES blob_layouts(blob_id) ON DELETE RESTRICT,
 root_set_digest BLOB NOT NULL CHECK(length(root_set_digest)=32),
 envelope BLOB NOT NULL CHECK(length(envelope) BETWEEN 1 AND 65536),
 envelope_digest BLOB NOT NULL CHECK(length(envelope_digest)=32)
) WITHOUT ROWID, STRICT;
CREATE TABLE pins (
 pin_id BLOB PRIMARY KEY CHECK(length(pin_id)=16),
 session_id BLOB NOT NULL REFERENCES sessions(session_id) ON DELETE RESTRICT,
 generation_id BLOB NOT NULL REFERENCES generations(generation_id) ON DELETE RESTRICT
) WITHOUT ROWID, STRICT;
CREATE INDEX pins_generation ON pins(generation_id);
CREATE TABLE retentions (
 retention_id BLOB PRIMARY KEY CHECK(length(retention_id)=16),
 generation_id BLOB NOT NULL REFERENCES generations(generation_id) ON DELETE RESTRICT,
 retention_kind INTEGER NOT NULL CHECK(retention_kind IN(0,1)),
 reason BLOB NOT NULL CHECK(length(reason) BETWEEN 1 AND 8192)
) WITHOUT ROWID, STRICT;
CREATE INDEX retentions_generation ON retentions(generation_id);
CREATE TABLE activation_requests (
 request_id BLOB PRIMARY KEY CHECK(length(request_id)=16),
 scope_id BLOB NOT NULL REFERENCES scopes(scope_id) ON DELETE RESTRICT,
 generation_id BLOB NOT NULL REFERENCES generations(generation_id) ON DELETE RESTRICT,
 binding_digest BLOB NOT NULL CHECK(length(binding_digest)=32),
 request_bytes BLOB NOT NULL CHECK(length(request_bytes) BETWEEN 1 AND 65536),
 owner_session BLOB REFERENCES sessions(session_id) ON DELETE SET NULL,
 disposition INTEGER NOT NULL CHECK(disposition IN(0,1,2)),
 receipt_bytes BLOB CHECK(receipt_bytes IS NULL OR length(receipt_bytes) BETWEEN 1 AND 65536),
 rejection_bytes BLOB CHECK(rejection_bytes IS NULL OR length(rejection_bytes) BETWEEN 1 AND 65536),
 CHECK((disposition=0 AND receipt_bytes IS NULL AND rejection_bytes IS NULL)
    OR (disposition=1 AND receipt_bytes IS NOT NULL AND rejection_bytes IS NULL)
    OR (disposition=2 AND receipt_bytes IS NULL AND rejection_bytes IS NOT NULL))
) WITHOUT ROWID, STRICT;
CREATE INDEX requests_generation ON activation_requests(generation_id,disposition);
CREATE TABLE maintenance (
 singleton INTEGER PRIMARY KEY CHECK(singleton=1),
 epoch_id BLOB NOT NULL CHECK(length(epoch_id)=16),
 phase INTEGER NOT NULL CHECK(phase BETWEEN 1 AND 6),
 cursor_bytes BLOB CHECK(cursor_bytes IS NULL OR length(cursor_bytes)<=65536)
) STRICT;
CREATE TABLE gc_marks (
 epoch_id BLOB NOT NULL CHECK(length(epoch_id)=16),
 entity_kind INTEGER NOT NULL CHECK(entity_kind IN(1,2,3)),
 entity_id BLOB NOT NULL CHECK(length(entity_id)=32),
 PRIMARY KEY(epoch_id,entity_kind,entity_id)
) WITHOUT ROWID, STRICT;
CREATE TRIGGER objects_immutable BEFORE UPDATE ON objects BEGIN SELECT RAISE(ABORT,'immutable_object'); END;
CREATE TRIGGER layouts_immutable BEFORE UPDATE ON blob_layouts BEGIN SELECT RAISE(ABORT,'immutable_layout'); END;
CREATE TRIGGER artifacts_immutable BEFORE UPDATE ON artifact_records BEGIN SELECT RAISE(ABORT,'immutable_artifact'); END;
CREATE TRIGGER seals_immutable BEFORE UPDATE ON seals BEGIN SELECT RAISE(ABORT,'immutable_seal'); END;
