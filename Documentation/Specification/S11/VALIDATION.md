# Static packet validation

verify_packet.py validates JSON syntax/exact numeric fixture text, requirement/scenario/profile/fixture references, cumulative API ownership, the acyclic graph and unchanged root products/Core dependency boundary, canonical CIDR syntax, fixed source fact fields/types, primary Git blob identities, retained S10 hash/ZIP CRC, local Markdown links and complete file checksums. Final packaging separately checks ZIP CRC and every archived byte against the directory.

No network request to fixture destinations, filesystem confinement test, SQLite query execution, Swift compilation, TLS/HTTP parser execution, new architecture runtime proof or native fault test is performed by this checker. All provider/lifetime cases remain expected_not_executed and scenarios planned_not_executed. The observed static result is validation-result.json; it must never be reported as provider runtime qualification.
