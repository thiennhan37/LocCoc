# ADR-025: Offline SNAP evaluation for friend recommendations

Date: 2026-12-13. Status: accepted for the user-requested evaluation.

## Context

LocCoc ranks two-hop candidates by distinct common friends, then fills the
remaining 500 slots with three-hop candidates ranked by path count. Functional
tests do not measure recovery of known friendships on real-world graphs.

## Decision

Add an isolated NumPy-based evaluator under `evaluation/friend_recommendation/`.
Download only the public SNAP combined anonymous edge list on explicit
`--download`. Never seed Auth/UserService, connect to business databases, or
create fake product accounts. Preserve source citation, download SHA-256,
split fingerprints, production-source hash and all run parameters.

Use fixed 80/20 undirected edge splits (seeds 42, 2026, 2027). Remove every
held-out edge in both directions before candidate generation and scoring.
Evaluate all endpoints of held-out edges, including zero-degree training users.
Match production's two-hop-first, path-count, 500-cap and UUID tie ordering under
the explicit assumption that every dataset node is active and discoverable.
Compare fixed rankers without tuning on the test set. Report top-K ranking,
candidate recall, coverage, degree strata and variation between splits.

## Consequences

This measures static link reconstruction, not future acceptance, identity search,
privacy enforcement, or API/database performance. SNAP ego-network sampling and
unknown nonedges limit transfer to LocCoc. Production behavior stays unchanged.
The SNAP landing page provides download/citation but no explicit reuse license;
document that distinction and the separate Zenodo mirror's CC0 metadata without
claiming that the mirror grants rights to every upstream artifact. Do not bundle
raw data in Git. See the technical specification for full protocol and sources.
