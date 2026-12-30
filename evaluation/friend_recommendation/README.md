# SNAP friend recommendation benchmark

Run from the repository root, using Python 3.13 and NumPy (the existing AI
development virtual environment already supplies NumPy):

```powershell
npm run test:evaluation:friends
npm run evaluate:friends -- --download
```

For an independent environment, install `requirements.txt` with `python -m pip
install -r evaluation/friend_recommendation/requirements.txt`, then set
`FRIEND_EVAL_PYTHON` to that environment's absolute Python executable path.
The npm launcher defaults to the existing `ai-service/.venv` across Windows/Linux.
Subsequent runs
omit `--download` and reuse the validated local archive. No database, API keys,
Gemini calls or product accounts are needed. Seeds default to 42, 2026, 2027;
K defaults to 5, 10, 20. Parameters are recorded in every report.

Outputs under ignored `evaluation/results/snap-facebook/`:

- `report.json`: provenance, graph/source hashes, protocol, per-seed and aggregate
  metrics, degree strata and offline timing.
- `summary.csv`: means, sample standard deviations and min/max across splits.
- `users-<seed>.csv`: every evaluated user's metrics for every ranker/K.
- `split-<seed>.json`: exact train/test edges for audit/replay.
- `examples-<seed>.json`: anonymous recommendations and hidden-edge matches.

Export aggregate-only Markdown, JSON, CSV and SVG for the documented default
protocol with:

```powershell
& ai-service/.venv/Scripts/python.exe evaluation/friend_recommendation/export_report.py
```

The dated export template describes this specific three-seed experiment. Review
its interpretation and verification notes before reusing it for another run.

Only use these metrics as **static link reconstruction** evidence. Other
nonfriends are unobserved, not verified negative preferences. Current production
ranking is reproduced under all-users-eligible assumptions; privacy and direct
Cypher/API equivalence require separate integration tests. CN/Jaccard/AA compare
rankings within the same 500-candidate pool, while global random considers all
nonfriends. A higher score does not automatically authorize changing production.

The download is intentionally not distributed with the source. See the
[technical spec](../../docs/specs/user/friend-recommendation-evaluation.md) for
dataset provenance, citation, license metadata caveat, formulas and limitations.

## B0–B4 evaluation and isolated runtime verification

Run from the repository root. The environment below is separate from AIService.

```powershell
python -m venv evaluation/results/aa-venv
$py = 'evaluation/results/aa-venv/Scripts/python.exe'
& $py -m pip install -r evaluation/friend_recommendation/requirements-variants.txt
& $py -m unittest discover -s evaluation/friend_recommendation -v
& $py evaluation/friend_recommendation/evaluate_variants.py --download
& $py evaluation/friend_recommendation/evaluate_variants.py --historical
& $py evaluation/friend_recommendation/evaluate_variants.py --dataset highschool-reciprocal --download
npm --prefix libs/common run build
npm --prefix user-service run build
npm --prefix user-service test
```

The new evaluator writes per-seed/per-user metrics, group sample sizes and paired
deltas, positions and three-hop counts, sample deviations and data/code hashes
under `evaluation/results/adamic-adar-*/`. The historical CLI and report keep
their original filenames and ranker meanings. For test and performance runs:

```powershell
$results = (Resolve-Path evaluation/results).Path
& $py evaluation/friend_recommendation/make_cypher_fixture.py "$results/adamic-adar-cypher-fixture.json"
$env:DISCOVERY_TEST_AA_DATA = "$results/adamic-adar-cypher-fixture.json"
$env:DISCOVERY_TEST_AA_GRAPH_PERF = "$results/adamic-adar-neo4j.json"
$env:DISCOVERY_TEST_AA_HTTP_PERF = $results
node scripts/verify-discovery-e2e.mjs --no-file-parallelism

& $py evaluation/friend_recommendation/make_cypher_fixture.py "$results/adamic-adar-snap-cypher-fixture.json" --snap
$env:DISCOVERY_TEST_AA_DATA = "$results/adamic-adar-snap-cypher-fixture.json"
$env:DISCOVERY_TEST_AA_GRAPH_PERF = "$results/adamic-adar-neo4j-snap.json"
Remove-Item Env:DISCOVERY_TEST_AA_HTTP_PERF
node scripts/verify-discovery-e2e.mjs discovery-aa.e2e-spec.ts --no-file-parallelism

$env:DISCOVERY_TEST_AA_COLD_RECHECK = 'true'
$env:DISCOVERY_TEST_AA_GRAPH_PERF = "$results/adamic-adar-neo4j-snap-cold-recheck.json"
node scripts/verify-discovery-e2e.mjs discovery-aa.e2e-spec.ts --no-file-parallelism
Remove-Item Env:DISCOVERY_TEST_AA_COLD_RECHECK

$dockerServer, $cpu, $memory, $arch, $dockerOs, $kernel = (docker info --format '{{.ServerVersion}}|{{.NCPU}}|{{.MemTotal}}|{{.Architecture}}|{{.OperatingSystem}}|{{.KernelVersion}}').Split('|')
@{node=(node --version); docker_server=$dockerServer; cpu_count=[int]$cpu; docker_memory_bytes=[long]$memory; docker_arch=$arch; docker_os=$dockerOs; docker_kernel=$kernel} |
    ConvertTo-Json | Set-Content -Encoding utf8 "$results/adamic-adar-runtime-env.json"
& $py evaluation/friend_recommendation/export_variants.py
```

Use Docker access for the disposable runner. The second runtime run imports
only the training edge topology from seed 3101 using deterministic anonymous
IDs. It selects load users by training degree/near count, with UUID order for
ties. Use the report for the distinction between plan-cold cycles, cache-miss
HTTP, and refresh completion. The Neo4j plan files and per-user output are
local artifacts. See the `docs/reports/2026-12-13-adamic-adar.md`.

## B2 friendship actions on a SNAP training slice

Generate the demo from the pinned archive, then replay the actions through the
authenticated Gateway in disposable PostgreSQL, Neo4j, Redis and Kafka instances.
The fixture uses synthetic profile names and training friendships from split
3101. `top10.csv` records B0/B2 ranks, bridge degrees, offline scores and hidden
edge matches. The replay records what each side can see after each action.

```powershell
$py = 'evaluation/results/aa-venv/Scripts/python.exe'
$out = 'evaluation/results/b2-snap-rerun'
& $py evaluation/friend_recommendation/evaluate_variants.py --output "$out/quality"
& $py evaluation/friend_recommendation/make_b2_social_fixture.py "$out/demo"
$out = (Resolve-Path $out).Path
$env:DISCOVERY_TEST_SNAP_SOCIAL_DATA = "$out/demo/social-fixture.json"
$env:DISCOVERY_TEST_SNAP_SOCIAL_REPORT = "$out/demo/social-run.json"
node scripts/verify-discovery-e2e.mjs social.postgres.e2e-spec.ts --no-file-parallelism -t 'replays B2 friendship actions'
```

For the full train graph equivalence check and the two plan-cold workloads:

```powershell
& $py evaluation/friend_recommendation/make_cypher_fixture.py "$out/snap-graph.json" --snap
$env:DISCOVERY_TEST_AA_DATA = "$out/snap-graph.json"
$env:DISCOVERY_TEST_AA_GRAPH_PERF = "$out/neo4j-measurements.json"
$env:DISCOVERY_TEST_AA_COLD_RECHECK = 'true'
node scripts/verify-discovery-e2e.mjs discovery-aa.e2e-spec.ts --no-file-parallelism
```

See the `docs/reports/2026-12-13-b2-snap-social.md` for the
observed states and latency results.

## Paired B0/B2 replay and full viewer comparison

The `docs/reports/2026-12-16-snap-b0-b2.md` covers the
offline rerun, the three-hop query change and the Gateway checks. From the repo
root, use the environment above. Choose a fresh output directory for each run.

```powershell
$py = 'evaluation/results/aa-venv/Scripts/python.exe'
$out = 'evaluation/results/snap-replay'
& $py -m unittest discover -s evaluation/friend_recommendation -v
$timer = [Diagnostics.Stopwatch]::StartNew()
& $py evaluation/friend_recommendation/evaluate_variants.py --output "$out/quality"
$timer.Elapsed.TotalSeconds.ToString([cultureinfo]::InvariantCulture) | Set-Content -Encoding utf8 "$out/elapsed.txt"
& $py evaluation/friend_recommendation/evaluate_variants.py --dataset highschool-reciprocal --output "$out/small"
& $py evaluation/friend_recommendation/export_b0_b2.py $out "$out/paired" --reference docs/reports/2026-12-16-snap-b0-b2.csv
```

Before exporting, make the local December 13 manifest and reference CSV
available as described in the [reports guide](../../docs/reports/README.md).
The exporter checks split hashes against the December 13 manifest and every
B0/B2 metric against the reference CSV. Omit `--reference` to use the local
original `adamic-adar-snap-facebook/per-split.csv` when available. It refuses
changed inputs or scores. Use a new protocol for a ranking change.

Use a fresh PowerShell session for the following disposable Docker tests.
The graph comparison reads the expected rankings in sorted UUID order. The
JSONL file contains the two-hop and three-hop portions for every viewer,
including isolated viewers. Never point these tests at a persistent database.

```powershell
$py = 'evaluation/results/aa-venv/Scripts/python.exe'
$out = (Resolve-Path 'evaluation/results/snap-replay').Path
& $py evaluation/friend_recommendation/make_cypher_fixture.py "$out/snap.json" --snap --all-viewers
& $py evaluation/friend_recommendation/make_b2_social_fixture.py "$out/demo"
npm --prefix libs/common run build
npm --prefix user-service run build
npm --prefix user-service test
$env:DISCOVERY_TEST_AA_DATA = "$out/snap.json"
$env:DISCOVERY_TEST_AA_GRAPH_PERF = "$out/graph.json"
node scripts/verify-discovery-e2e.mjs discovery-aa.e2e-spec.ts --no-file-parallelism
Remove-Item Env:DISCOVERY_TEST_AA_GRAPH_PERF
$env:DISCOVERY_TEST_ALL_VIEWERS = "$out/snap.jsonl"
$env:DISCOVERY_TEST_SNAP_SOCIAL_DATA = "$out/demo/social-fixture.json"
$env:DISCOVERY_TEST_SNAP_SOCIAL_REPORT = "$out/social.json"
$env:DISCOVERY_TEST_SNAP_B0_REPORT = "$out/social-b0.json"
$env:DISCOVERY_TEST_SNAP_BURSTS = 'true'
node scripts/verify-discovery-e2e.mjs --no-file-parallelism --reporter=verbose

# Repeat the HTTP tests with B2 first in a fresh environment.
$env:DISCOVERY_TEST_SNAP_B2_FIRST = 'true'
$env:DISCOVERY_TEST_SNAP_SOCIAL_REPORT = "$out/reversed-b2.json"
$env:DISCOVERY_TEST_SNAP_B0_REPORT = "$out/reversed-b0.json"
node scripts/verify-discovery-e2e.mjs social.postgres.e2e-spec.ts --no-file-parallelism --reporter=verbose
```

The optional bursts are 100 requests per concurrency level for one viewer,
with an already populated cache. The timing checks do not simulate sustained
traffic from different devices. Run `flutter test --no-pub test/smart_discovery_test.dart`
from `MobileApp` for the client retry behavior.
