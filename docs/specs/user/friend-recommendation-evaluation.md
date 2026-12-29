# Friend recommendation evaluation

Date: 2026-12-13. Scope: offline evaluation authorized by the project owner.

This protocol reproduces the historical benchmark. The [Adamic–Adar follow-up](adamic-adar-recommendations.md)
defines the separately versioned candidate selection experiments and launch gates.

## Dataset and provenance

- Official source: https://snap.stanford.edu/data/egonets-Facebook.html
- Download: https://snap.stanford.edu/data/facebook_combined.txt.gz
- Expected graph: 4,039 nodes, 88,234 unique undirected edges, no self loops.
- Archive SHA-256 observed from the official HTTPS download on 2026-12-13:
  `125e84db872eeba443d270c70315c256b0af43a502fcfe51f50621166ad035d7`.
  The CLI pins this value to detect content changes; this is not a
  publisher-signed or independently published checksum.
- Citation: J. McAuley and J. Leskovec, *Learning to Discover Social Circles in
  Ego Networks*, NIPS 2012; SNAP collection: J. Leskovec and A. Krevl, 2014.
- The official page documents anonymization and provides a research citation,
  but does not state an explicit reuse license. A related archive at
  https://zenodo.org/records/58186 labels its `facebook.tar.gz` copy CC0. That
  is separate metadata, not an inferred license for all SNAP content.
- Use anonymous edge topology for this local academic experiment. Keep the
  download ignored by Git and document sources in reports. Do not reconstruct
  identities, upload the data to Gemini, or import it into product accounts.

## Protocol fixed before running

1. Validate integers, self-loops, unique canonical edges and published totals.
2. Shuffle sorted undirected edges with Python Random seeds 42, 2026, 2027.
   Hold out floor(20% of edges); all remaining edges form the input graph.
   No weights or hyperparameters are selected using held-out results.
3. Assign deterministic UUIDv5 values to anonymous node IDs for production-like
   lexicographic tie ordering. Do not create Auth/UserService records.
4. Compute scores using only training adjacency. Evaluate every user with a
   held-out neighbor; retain users isolated by splitting. Existing training
   friends and self never appear in recommendations.
5. Production-topology reference: take up to 500 two-hop candidates ordered by
   common-friend count descending, UUID ascending. Only if fewer than 500 exist,
   append three-hop candidates by length-three path count descending, UUID.
   No hidden edges are visible to candidate generation or scoring. All nodes
   are assumed eligible; SNAP has no LocCoc block/privacy/cooldown attributes.
6. Compare global random and candidate-pool random baselines; common-friend,
   Jaccard and Adamic-Adar reorder the SAME production candidate pool. Two-hop
   scores of zero on three-hop-only nodes tie by UUID. This separates ranker
   effects from retrieval changes. Global random uses all training nonfriends.
7. Report macro Precision@5/10/20 (divide by K even if underfilled), Recall@K,
   binary nDCG@K (ideal includes ALL held-out positives), HitRate@K, candidate
   recall@500, nonempty and full-K coverage. Precision uses known hidden edges
   only; unknown nonedges are unobserved rather than confirmed negatives.
8. Record degree-stratified metrics, per-user CSV, split hashes and seed means,
   sample standard deviation, min/max. Split variability is not a confidence
   interval; these runs reuse the same original graph. Timing covers local
   NumPy ranking, not API/Neo4j latency.

## Deliverables and verification

`evaluation/friend_recommendation/` contains the CLI, dependency declaration,
tests, provenance instructions and reproduction commands. Local data and detailed
results go under `evaluation/data/` and `evaluation/results/`. Aggregate JSON and
the Vietnamese report are local artifacts in the [reports directory](../../reports/README.md).

Verify parser failures, split leakage in both directions, hand-calculated
metrics, path counts versus an independent simple-path enumerator, candidate
cap, 2-hop priority, UUID ties, and zero-degree users. Run the existing graph
client unit tests. Without a running disposable Neo4j, explicitly mark direct
Cypher/API equivalence as unverified; do not label this an E2E acceptance test.
