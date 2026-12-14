# CI agent recovery evidence — 14 December 2026

The executor became unavailable and the functions runtime explicitly reported that its previous stored values were lost. This directory contains a new, truthful recovery record. It does not assert that the earlier scratch files or their original manifests were recovered.

`readonly-lab-visible-tool-transcript.json` was transcribed from the complete visible tool-response messages still available in the agent's conversation, including their original untrusted-data envelope identifiers. It is not reconstructed from a compacted summary. Its JSON serialization is a new recovery artifact and is not claimed to have an earlier scratch-file hash. The observations are historical, at 22:47 UTC on 13 December; no new hosted query was issued during this recovery.

The separate AI90d three-definition review had completed before the interruption. The then-current legal-consent component was read preliminarily without a concrete blocker. The frozen combined R10 package, reported manifest `b044a5d6…`, was never read by this reviewer: there is no final combined package signoff, no retained combined source bytes and no claim of native successor qualification from this review.

The complete native795 archive is already durable in base commit `79ff313143562e83417889a61fd02a49d0f090b5`, under `scripts/lab/fresh-install-20261211/ci/run-49173065999/`; it is not duplicated here. This recovery branch changes evidence files only. It does not alter an owner branch, runtime source, LAB, DEV, policies or deployment state.
