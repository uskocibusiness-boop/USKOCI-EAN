# R10 source recovery after executor loss

Status: RECOVERED_SOURCE_ONLY; GENERATED APPLY PACKAGE NOT YET RESTORED.

The executor returned502 on 2026-12-14 and the functions runtime explicitly reported loss of stored values. Source was reconstructed from the author's complete earlier tool inputs/readouts and saved directly through the GitHub connector on a new branch from 79ff313143562e83417889a61fd02a49d0f090b5. The owner branch was not moved.

## Independently verified recovered bytes

- Original qualified795 SQL was fetched from the committed native archive: SHA256 45ecd0aef19191bd25eed0425bc85ec7e0a6e3ef9524dbdac4344ad0900c3f68.
- The recovered consent component SHA256 is exactly4a75ae95e715089a239b6be6e5e96eb3ca328e765440c99ed65d7c95668ec6c7. This also verifies its original runtime.sql, build.py and definitions.sql through the component file pins.
- Combined production definitions SHA256 is exactly556538ee504de5e496e69d2879eb7964bc8b0f5bae928a0cddbae8fdc6f9817a, identical to the value recorded before the loss. All9 changed and2 new production definitions are preserved.
- Four client files were rebuilt from the exact earlier diff against identical baseline blobs. Each resulting full Git blob SHA matches the previously recorded diff prefix; full new SHA256 values are recorded separately.
- The other builders, harvest, projector and regression sources were reconstructed from complete prior source/tool inputs. Their current hashes are recorded; no unsupported original full-hash equivalence is claimed.
- GitHub readback verified all17 initial recovered files against the recovery buffers and their Git blob SHA. Six CJS sources passed V8 parsing only. This did not execute Node tests or SQL.

## Inputs still missing from the original completed package

Original combined preimage.json, expected-catalog-delta.json, generated preflight/forward/rollback/readback SQL, combined manifest.json, local runtime proof files and qualification wrapper are not fully available in the retained author history. They were not fabricated.

Historical expected hashes remain in the preserved strict builder. In particular:
- preimage: bdbb2429897c831776e34794b9b78f400e79301d6dca70ed8b73ceb8cd19195f
- delta: 67f1d4f4f9056ec79a0611469fc18f1764f7ca74b92f865a2ad6ee6b33f17161
- combined manifest: b044a5d650d1c35df1e37b446d3e29ca29c5cd078a90d8cb2d5e42e2ca2061b7

Regeneration must use the qualified795 archive, exact consent component and exact AI component, then either reproduce these hashes or produce a separately identified reviewed reconstruction. It must not weaken a pin merely because a file was lost. The new source-only branch is not ready for apply.

The AI90d author independently restored its original source and available original RED/GREEN proofs on work/recovery-ai90d-source-20261214, commit42d39b373a460a9bc80ed225b0aea9545f9bf7ee. Its manifest13129d3a and definitionsb502019b are unchanged. That folder is not duplicated here.

No runtime tests were re-executed during this recovery. No native, hosted, DEV, policy activation or source attestation occurred. Earlier reported test results are historical conversation evidence; missing raw logs are not recreated as proof.
