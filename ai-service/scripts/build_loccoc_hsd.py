"""Build the private LocCoc-HSD v1.0 splits from cached ViHSD and local v2/v3."""
import argparse
import csv
import hashlib
import json
import random
import re
import unicodedata
from collections import Counter, defaultdict
from dataclasses import dataclass
from pathlib import Path
from tempfile import TemporaryDirectory
from zipfile import ZIP_DEFLATED, ZipFile

import numpy as np
from huggingface_hub import hf_hub_download
from rapidfuzz import fuzz, process

DATA = Path(__file__).resolve().parents[1] / "data"
REVISION = "88e81b36ca376867640dad9df295e0f7d499ab80"
SPLITS = ("train", "validation", "test")
SEED = 42


@dataclass(frozen=True)
class Row:
    source: str
    row_id: int
    text: str
    label: int

    @property
    def key(self):
        return " ".join(unicodedata.normalize("NFC", self.text).casefold().split())


def plain(text):
    letters = unicodedata.normalize("NFD", text.casefold().replace("đ", "d"))
    return " ".join(re.findall("[a-z0-9]+", "".join(c for c in letters if not unicodedata.combining(c))))


def digest(path):
    return hashlib.sha256(path.read_bytes().replace(b"\r\n", b"\n")).hexdigest()


def read(path, source):
    with path.open(encoding="utf-8-sig", newline="") as stream:
        for number, record in enumerate(csv.DictReader(stream), 1):
            row = Row(source, number, record["free_text"], int(record["label_id"]))
            if row.label not in (0, 1, 2) or "\ufffd" in row.text:
                raise ValueError((source, number))
            yield row


def similar(left, right, cutoff):
    for start in range(0, len(left), 128):
        scores = process.cdist(left[start:start + 128], right, scorer=fuzz.ratio,
                               score_cutoff=cutoff, dtype=np.float32, workers=4)
        for i, j in zip(*np.nonzero(scores)):
            yield start + int(i), int(j)


def prepare_vihsd(hashes):
    result, audit, previous = {}, {}, set()
    for split, original in zip(SPLITS, ("train", "dev", "test")):
        filename = original + ".csv"
        path = Path(hf_hub_download("uitnlp/vihsd", filename, repo_type="dataset",
                                   revision=REVISION, local_files_only=True))
        hashes[filename] = digest(path)
        rows = list(read(path, "vihsd"))
        filled = [r for r in rows if r.text.strip()]
        candidates = [r for r in filled if r.key not in previous]
        excluded = set()
        if previous:
            keys = [r.key for r in candidates]
            excluded = {i for i, _ in similar(keys, sorted(previous), 86)}
        result[split] = [r for i, r in enumerate(candidates) if i not in excluded]
        audit[split] = dict(raw=len(rows), blank=len(rows) - len(filled),
                            duplicate_prior=len(filled) - len(candidates), similar_prior=len(excluded),
                            kept=len(result[split]))
        previous.update(r.key for r in filled)
        print(split, audit[split], flush=True)
    return result, audit, previous


def groups_for(rows, pairs):
    parent = list(range(len(rows)))

    def root(i):
        while i != parent[i]:
            parent[i] = parent[parent[i]]
            i = parent[i]
        return i

    def join(i, j):
        parent[root(i)] = root(j)

    indices = {(r.source, r.row_id): i for i, r in enumerate(rows)}
    for pair in pairs:
        off = indices["v3", int(pair["offensive_id"])]
        hate = indices["v3", int(pair["hate_id"])]
        if (rows[off].text, rows[hate].text) != (pair["offensive_text"], pair["hate_text"]):
            raise ValueError("Invalid contrast pair " + pair["pair_id"])
        join(off, hate)

    keys = [plain(r.text) for r in rows]
    if len(set(keys)) != len(rows) or "" in keys:
        raise ValueError("Duplicate or empty synthetic key")
    phrases = {}
    for i, key in enumerate(keys):
        words = key.split()
        for pos in range(len(words) - 5):
            phrase = tuple(words[pos:pos + 6])
            join(i, phrases.setdefault(phrase, i))
    for i, j in similar(keys, keys, 80):
        if i < j:
            join(i, j)
    groups = defaultdict(list)
    for i, row in enumerate(rows):
        groups[root(i)].append(row)
    return list(groups.values())


def stratify(groups):
    """Assign linked examples together, then fill exact source/label quotas using singletons."""
    rng = random.Random(SEED)
    rng.shuffle(groups)
    target = Counter((r.source, r.label) for g in groups for r in g)
    weights = (0.8, 0.1, 0.1)
    remaining = [Counter({k: round(n * w) for k, n in target.items()}) for w in weights]
    result = [[] for _ in weights]
    for group in sorted(groups, key=len, reverse=True):
        counts = Counter((r.source, r.label) for r in group)
        options = [i for i in range(3) if counts <= remaining[i]]
        if not options:
            raise ValueError("Cannot fit synthetic groups into source/label quotas")
        rng.shuffle(options)
        # Balance the fraction of each quota still available, including mixed-label groups.
        chosen = max(options, key=lambda i: sum(
            n * remaining[i][k] / (weights[i] * target[k]) for k, n in counts.items()))
        result[chosen].extend(group)
        remaining[chosen].subtract(counts)
    if any(any(c.values()) for c in remaining):
        raise ValueError("Unfilled split quota")
    return dict(zip(SPLITS, result))


def build(output):
    hashes = {}
    splits, audit, vihsd_keys = prepare_vihsd(hashes)
    extra = []
    for source in ("v2", "v3"):
        path = DATA / f"loccoc_moderation_train_{source}.csv"
        hashes[path.name] = digest(path)
        extra.extend(read(path, source))
    pair_path = DATA / "loccoc_v3_pairs.csv"
    hashes[pair_path.name] = digest(pair_path)
    with pair_path.open(encoding="utf-8-sig", newline="") as stream:
        pairs = list(csv.DictReader(stream))
    if len(extra) != 4520 or len(pairs) != 110:
        raise ValueError("Unexpected LocCoc input counts")
    if next(similar([plain(r.text) for r in extra], sorted({plain(k) for k in vihsd_keys}), 86), None):
        raise ValueError("LocCoc/ViHSD overlap")
    groups = groups_for(extra, pairs)
    synthetic = stratify(groups)
    manifest = dict(version="LocCoc-HSD v1.0", seed=SEED, vihsd_revision=REVISION,
                    labels=["CLEAN", "OFFENSIVE", "HATE"], inputs_sha256_lf=hashes,
                    vihsd_filter=audit, loccoc_groups=len(groups), contrast_pairs=len(pairs),
                    largest_group=max(map(len, groups)), splits={})
    for split, rows in splits.items():
        rows.extend(synthetic[split])
        random.Random(f"{SEED}:{split}").shuffle(rows)
        path = output / f"{split}.csv"
        with path.open("w", encoding="utf-8-sig", newline="") as stream:
            writer = csv.writer(stream, lineterminator="\n")
            writer.writerow(["source", "row_id", "free_text", "label_id"])
            writer.writerows((r.source, r.row_id, r.text, r.label) for r in rows)
        counts = Counter((r.source, r.label) for r in rows)
        sources = {src: [counts[src, k] for k in range(3)] for src in ("vihsd", "v2", "v3")}
        manifest["splits"][split] = dict(rows=len(rows), by_source=sources,
                                         sha256=hashlib.sha256(path.read_bytes()).hexdigest())
        print(split, len(rows), sources)
    (output / "dataset_manifest.json").write_text(
        json.dumps(manifest, indent=2) + "\n", encoding="utf-8", newline="\n")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("destination", type=Path, help="Private folder outside Git")
    output = parser.parse_args().destination.resolve()
    if output.is_relative_to(Path(__file__).resolve().parents[2]):
        raise ValueError("Choose a private destination outside the repository")
    output.mkdir(parents=True, exist_ok=True)
    with TemporaryDirectory(dir=output) as tmp:
        staging = Path(tmp) / "dataset"
        staging.mkdir()
        build(staging)
        archive = Path(tmp) / "loccoc-hsd-v1.0.zip"
        with ZipFile(archive, "w", compression=ZIP_DEFLATED) as bundle:
            for file in sorted(staging.iterdir()):
                bundle.write(file, file.name)
        dest = output / "dataset"
        if dest.exists():
            for file in staging.iterdir():
                if (dest / file.name).read_bytes() != file.read_bytes():
                    raise ValueError("Existing dataset differs. Use a new destination.")
        else:
            staging.rename(dest)
        archive.replace(output / archive.name)


if __name__ == "__main__":
    main()
