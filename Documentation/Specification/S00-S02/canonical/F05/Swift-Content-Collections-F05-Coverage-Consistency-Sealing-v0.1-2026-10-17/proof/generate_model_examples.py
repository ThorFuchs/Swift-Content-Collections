"""Generate 13 illustrative model seals from earlier target fixtures.
Source receipts are SYNTHETIC, not actual attestations of original input files.
"""
from __future__ import annotations
from pathlib import Path
import sys,json
HERE=Path(__file__).resolve().parent;ROOT=HERE.parent
sys.path.insert(0,str(HERE))
from f05_model import SourceExpectation,SourceReceipt,BranchExpectation,BranchReceipt,GenerationPlan,ActivationStore,digest

def main():
    out=ROOT/'fixtures/model-evidence';out.mkdir(exist_ok=True)
    modes=json.loads((ROOT/'fixtures/e2e/ROOT-MODES.json').read_text())['rootModes']
    for case in sorted(modes):
        root=json.loads((ROOT/'fixtures/e2e'/f'{case}-target.json').read_text())
        branches=tuple(BranchExpectation(name,mode,('example-source',),'authored' if case=='UC-10' else 'bootstrap')
                       for name,mode in sorted(modes[case].items()))
        receipts=[]
        for b in branches:
            schema_path=(ROOT/'fixtures/adversarial/authored-catalog.schema.json' if case=='UC-10'
                         else ROOT/'fixtures/f04-illustrative-schemas'/f'{case}-{b.branch_id}-schema.json')
            schema=json.loads(schema_path.read_text())
            receipts.append(BranchReceipt(case,b.branch_id,b.mode,('example-source',),
                                          target_root_hash=digest(root[b.branch_id]),schema_hash=digest(schema),
                                          schema_authority=b.schema_authority,
                                          schema_is_weak=(case=='UC-12')))
        plan=GenerationPlan(f'{case}-illustrative',case,
                             (SourceExpectation('example-source','example-v1','selected-only','selected'),),branches)
        source=(SourceReceipt(case,'example-source','example-v1','selected-only','selected',
                              verified_units=1,selected_units=1,enumeration_closed=False),)
        store=ActivationStore();seal=store.seal(plan,source,tuple(receipts))
        payload={'warning':'SYNTHETIC SOURCE RECEIPT and MODEL seal; not evidence of real source acquisition or Swift implementation',
                 'case':case, 'targetFixture':f'fixtures/e2e/{case}-target.json',
                 'generationModelID':seal.generation_id,'modelManifest':seal.manifest}
        (out/f'{case}-model-seal.json').write_text(json.dumps(payload,indent=2,sort_keys=True)+'\n')
    print('Generated',len(modes),'synthetic case seal samples')

if __name__=='__main__':main()
