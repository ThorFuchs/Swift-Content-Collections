"""Generate review-only F05 scenario registry; NEVER treated as executed tests."""
from __future__ import annotations
from pathlib import Path
ROOT=Path(__file__).resolve().parent.parent
categories={
'Coverage':[
('Whole-file CSV with pruned columns reaches physical EOF','Accept whole-source after full syntax and completion receipts','model'),
('CSV selected prefix contains all requested rows but unread malformed suffix','Reject whole-source claim despite useful prefix','model/Swift future'),
('Selected remote page set closes exactly','Allow only selected-scope policy; record page scope','model'),
('Requested whole catalog but provider has no enumerable terminal boundary','Reject as unprovable','future'),
('Provider EOF with incomplete decoder final buffer','No source completion','model'),
('Decoder complete but extractor not finalized','No source completion','model'),
('Source cancellation after provisional branch output','Abort candidate; retain prior active','model'),
('Folder scan reports unchanged but newly added file changes membership','Require snapshot/inventory evidence or conservative invalidation','F03 model; future'),
('Empty header-only CSV with terminal source receipt','Admit zero records under authored records mode','model/F04'),
('JSON subtree selected without verifying sibling syntax','Do not advertise whole-document coverage','model'),
('Duplicate fan-out delivery of a selected record','Reject target dispatch receipt','F02 model; future'),
('Physically pruned binary file claims skipped bytes validated','Reject unsupported verification claim','future'),
],
'Integrity':[
('Observed local SHA-256 exists with no trusted expected digest','Report observed bytes only, not externally verified integrity','model'),
('Trusted expected digest matches all completed bytes','Allow declared verified-integrity predicate','model'),
('Trusted expected digest mismatches','Reject source','future transport; model flag'),
('HTTP response ends before required trailer or Content-Digest check','Reject transport completion','model'),
('Declared Content-Length matches partial first chunk only','Do not certify stream completion','future'),
('Repr-Digest for range reconstruction checked against right representation','Distinguish representation integrity from content bytes','future'),
('Blob digest matches while plan/selector changes','Invalidate/re-qualify dependent target','F02/F03 model; future'),
('Corrupted sealed artifact on activation','Reject manifest/artifact closure; no pointer change','model manifest tamper; blob future'),
],
'Consistency':[
('Two independent successful HTTP pages with no snapshot token','Accept only per-response observed policy','model'),
('Strict coordinated snapshot required but sources have no witness','Reject with consistencyInsufficient','model'),
('Two sources expose identical unverified snapshot strings','Reject as insufficient host attestation','model'),
('Trusted coordinator witness covers both source IDs and revisions','Accept strict coordinated policy (model assumption of witness truth)','model'),
('Trusted witness covers only first of two sources','Reject strict coordinated policy','model'),
('One file digest checked after prior capture','Establish byte equality only, not source freshness','future'),
('Revision-pinned HTTP response lacks provider revision evidence','Reject revision-pin requirement','model'),
('Source revision token changes during pagination','Reject under pinned-revision policy','future'),
('SQLite read transaction uses one consistent source snapshot','Accept single-source snapshot when provider proves transaction scope','SQLite mechanism; provider future'),
('SQLite related tables read in separate transactions','No source-snapshot claim without coordination','future'),
('Strict freshness requested without qualifying freshness attestation','Reject, do not infer freshness from last modified','model'),
('Replayed mutable URL returns identical content under trusted checksum','Can claim equality of checked bytes, not common remote snapshot','F02; future'),
],
'Fanout and materialization':[
('One JSON source feeds document+two record collections','Require three branch receipts before seal','model/atlas'),
('Only two of three declared fan-out branches finish','Reject whole candidate','model'),
('One branch receives another branches pruned field','Reject branch-view isolation','F02 model; Swift future'),
('Same source read under incompatible decoder profiles','Split projection groups or qualified byte-stage; never reinterpret silently','F02; future'),
('Branch accepts transformed prefix but upstream tail invalid','No whole-source seal','model'),
('Native selection omits field needed by JSONTransform','Plan failure instead of treating as null','F02; future'),
('Transform returns scalar under records root','Reject shape regardless of schema inference','atlas/F04'),
('Record-window streaming plus global sort hits disk budget','Fail finite resource gate, not truncate','F03; future'),
('Source replay from mutable URL differs from first pass','Reject mixing revisions','F02; future'),
],
'Schema authority':[
('Authored target schema validates completed root','Independent conformance receipt required','model/atlas'),
('Authored target schema rejects changed price type','Reject, do not fall back to inference','F04 fixture; future Swift'),
('First inferred schema is synthesized from completed target','Synthesis integrity receipt, not source correctness','F04 model/F05 model'),
('Empty records target yields weak object-item schema','Allow only if declared inference-strength policy permits','F04/F05 model'),
('Bootstrap lacks inference-strength report','Reject bootstrap acceptance','model'),
('Target conforms to frozen inferred schema','Permit later refresh with same schema authority','model'),
('Refresh silently produces new schema revision','Reject unless explicit schema evolution','model'),
('Two concurrent first bootstraps race','Only one CAS activation; losing build rebase or fail','model/SQLite'),
('Schema resources external $ref are missing from sealed closure','Reject even if validation was previously cached','future'),
('Effective descriptor variant condition changes','Invalidate descriptor evidence based on actual schema evaluation','F04; future'),
],
'Semantic qualification':[
('SKU keys duplicated under a valid JSON Schema','Reject identity uniqueness','model'),
('Post references missing author','Reject semantic qualification','model'),
('View references deleted entry','Reject view qualification','model'),
('Required Markdown HTML conversion fails','Reject representation receipt','model'),
('Prepared HTML in text context reused in JS attribute','Context policy must fail in publisher/representation contract','future'),
('New derived owning content bypasses target schema','Reject owning content qualification','F03; future'),
('Nested XML document has mixed content order','Require fidelity-preserving JSON profile','atlas; future'),
('Declared identity from pathname missing on in-memory source','Explicitly fail or use authored fallback','F01; future'),
('Source facts input not authorized by host','Reject binding prior to transform','F01; future'),
('Required asset blob has no verified digest','Reject artifact closure','future'),
],
'Dependency closure':[
('Ancestor metadata changes child page defaults','Invalidate all affected descendants','F03 model'),
('Previously nonexistent nearer meta file is created','Negative dependency invalidates affected pages','F03 model'),
('Missing optional author becomes present','Absence dependency invalidates join','F03 model'),
('New post outranks last latest-posts view member','Membership dependency invalidates view','F03 model'),
('Schema policy changes with same target JSON','Invalidate schema/descriptor-dependent results','F04; future'),
('Source decoder projection version changes with same bytes','Invalidate dependent materializations','F02/F03; future'),
('Dependency proof cannot be resolved precisely','Conservatively recompute larger stage','F03 model'),
('Cache contains matching content hash but stale author join','Do not promote cache entry without dependency closure','F03; future'),
('All F03 input scopes and reference views settled','Permit dependency receipt for seal','model'),
],
'Seal and activation':[
('All declared sources/branches/schema/semantics settled','Produce immutable sealed candidate','model'),
('Sealed candidate exists but activation not called','Active pointer stays at earlier generation','model'),
('Source receipt refers to different build ID','Reject mismatched proof chain','model'),
('Fan-out branch set contains undeclared extra output','Reject unexpected receipt set','model'),
('Manifest mutated after sealing','Detect changed digest; block activation','model'),
('Concurrent writers both expect G0','One CAS winner; one conflict','model/SQLite'),
('Content + schema pins committed in one SQLite transaction','No readers observe mixed schema/manifest state','SQLite'),
('Attempt to activate fabricated seal ID','Reject unknown/corrupted seal','model'),
('Schema authority changed in refresh without explicit evolution','Reject prior to seal','model'),
('One target qualified, sibling failed in same atomic group','Never activate subset','model'),
('Activation conflict after successful seal','No forced last-wins activation','model/SQLite'),
('Reactivating identical immutable candidate','Require explicit idempotency semantics','future'),
],
'Reader pinning and recovery':[
('Reader pins G0 before writer activates G1','Reader continues seeing G0 across all collections','model/SQLite'),
('New reader starts after G1 commit','Reader sees G1 and its schema pins','SQLite'),
('Process exits before SQLite transaction COMMIT','Old manifest, pins and pointer survive in tested environment','SQLite abrupt exit'),
('Process exits after COMMIT before response','New manifest, pins and pointer visible on reopen','SQLite abrupt exit'),
('Orphan staged blob from failed candidate remains','Not externally visible, safely collectible','future'),
('GC triggered with pinned superseded generation','Retain pinned generation and its artifacts','model'),
('GC runs after last pin release','May collect superseded generation per policy','model'),
('Crash after seal before activation','Candidate remains noncurrent; recovery/GC rules apply','model/SQLite future'),
('SQLite attached two databases in WAL','Do not claim cross-file atomicity','official SQLite docs'),
('External blob missing after pointer commit','Integrity failure; do not serve incomplete handle','future'),
('Power is cut mid-transaction on target platform','Must independently qualify durability assumptions','future'),
('Reader lease exists only in dead process','Recover lease correctly; no premature delete or leaks','future'),
],
'Publisher and security':[
('Content activated but HTML route collision occurs','Publisher release fails separately','future'),
('Content activated but CDN upload fails','Do not call Content Generation invalid; publisher handles rollback','future'),
('Two versions read by independent user requests','Allowed, each request pinned internally','architecture'),
('Private signed URL appears in public manifest','Reject/redact secret-bearing content','model partial; security future'),
('Provider attempts out-of-grant file access','Reject at source-grant boundary','F01 acquisition; future'),
('Stage diagnostic exceeds bounded log memory','Fail/limit diagnostics under quota','future'),
('Catalog export uses source freshness claim without time policy','Do not claim latest data','model'),
('Undeclared source domain schema fails on harmless raw input','No mandatory source-schema validation by default','architecture'),
],
}
count=sum(len(v) for v in categories.values())
lines=[f'# F-05 — Qualification Matrix ({count} proposed scenarios)',
       '', '**Status:** architecture acceptance scenarios, **NOT** '+str(count)+' executed implementation tests. The separate Python model and SQLite oracles report their own actual test counts.\n',
       'Each scenario has a testable expected outcome and an evidence-status label. `model` = current focused logical oracle; `SQLite` = current local SQLite proof; `future` = Swift/provider/backend integration remains to be implemented. Crosswalk references cite predecessor architecture rather than newly run proofs.\n']
n=0
for cat, items in categories.items():
    lines.append('## '+cat+'\n')
    lines.append('| ID | Adversarial input / condition | Expected gate outcome | Evidence status |')
    lines.append('|---|---|---|---|')
    for title,outcome,evidence in items:
        n+=1
        lines.append(f'| F05-Q{n:03d} | {title} | {outcome} | {evidence} |')
    lines.append('')
lines += ['## Acceptance direction', '',
          'The default is fail-closed: any missing required receipt, inconsistent plan/build identity, unsupported consistency requirement, target qualification failure, invalid immutable artifact, or activation conflict cannot publish partial content. Where a weaker declared policy is accepted (e.g. selected-scope remote pages), the actual scope and consistency evidence remain visible in the seal.','',
          'The logical qualification suite must eventually be realized as real Swift 6.4 cross-platform tests against the public source adapters, JSONTransform, Schema compiler, semantic qualifiers and durable generation backend.','']
(ROOT/'10-QUALIFICATION-MATRIX.md').write_text('\n'.join(lines))
print('scenario count',n,[(x,len(v)) for x,v in categories.items()])
