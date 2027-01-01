"""Compare CLIP retrieval variants on COCO128, then grade a separate Gemini replay."""

import argparse
import csv
import hashlib
import io
import json
from collections import defaultdict
from pathlib import Path

import numpy as np

from coco_data import CACHE, PILOT, ROOT, SHA256, gallery
from coco_concepts import concepts
from corpus import fold, stable_key
from evaluate import metrics, ranks, summarize, train

REPORTS = ROOT / "docs/reports"
QUERIES = Path(__file__).with_name("coco_queries.tsv")


def load(path):
    return json.loads(path.read_text("utf-8"))


def write(name, result):
    path = REPORTS / ("2026-12-15-coco-" + name + ".json")
    path.write_text(json.dumps(result, indent=2, ensure_ascii=False, allow_nan=False) + "\n", "utf-8")


def relevance(labels, classes):
    return [key for key, tags in labels.items() if set(classes) <= tags]


def query_set(labels):
    groups = defaultdict(list)
    with QUERIES.open(encoding="utf-8") as source:
        for row in csv.DictReader(source, delimiter="\t"):
            classes = sorted(map(int, row["classes"].split(",")))
            relevant = relevance(labels, classes)
            kind = "single" if len(classes) == 1 else "pair"
            if not relevant:
                kind = "absent_" + kind
            groups[kind].append(dict(intent=row["english"], classes=classes, truth=relevant,
                                     kind=kind, vi=row["vietnamese"], plain=fold(row["alternate"])))
    assert {k: len(v) for k, v in groups.items()} == dict(single=24, pair=24, absent_single=8, absent_pair=16)
    rows = []
    for group in groups.values():
        for i, row in enumerate(sorted(group, key=lambda r: stable_key(r["intent"]))):
            # Stratify by support type, retaining both forms of the same intent together.
            row["split"] = ("train", "validation", "test", "test")[i % 4]
            rows.append(row)
    assert len({tuple(row["classes"]) for row in rows}) == 72
    assert len({row[k] for row in rows for k in ("vi", "plain")}) == 144
    return rows


def rewrite(query, preserve_accents=True):
    nouns = concepts(query, preserve_accents)
    return "a photo of " + " and ".join(nouns) if nouns else query


def encode_clip(photos, rows):
    from PIL import Image, ImageOps
    from tokenizers import Tokenizer
    from encode import HASHES, MODEL, normalized, session

    for path, digest in HASHES.items():
        if path.parent == MODEL and hashlib.sha256(path.read_bytes()).hexdigest() != digest:
            raise ValueError(path.name)
    cfg = load(MODEL / "preprocessor_config.json")
    mean, std = (np.array(cfg[k], np.float32) for k in ("image_mean", "image_std"))
    vision = session("vision")
    pixels = []
    for photo in photos.values():
        with Image.open(io.BytesIO(photo)) as image:
            crop = ImageOps.fit(image.convert("RGB"), (224, 224), Image.Resampling.BICUBIC)
            pixels.append(((np.asarray(crop, np.float32) / 255 - mean) / std).transpose(2, 0, 1))
    vectors = normalized(np.vstack([
        vision.run(None, {"pixel_values": np.stack(pixels[i:i+8])})[0]
        for i in range(0, len(pixels), 8)
    ]))
    tokenizer = Tokenizer.from_file(str(MODEL / "tokenizer.json"))
    text = session("text")
    scores = {}
    for row in rows:
        nouns = row["intent"].split("|")
        row["reference"] = "a photo of " + " and ".join(nouns)
        phrases = [row["vi"], row["plain"], row["reference"], *["a photo of " + n for n in nouns]]
        phrases.extend(rewrite(row[k], preserve) for k in ("vi", "plain") for preserve in (True, False))
        for phrase in phrases:
            if phrase in scores:
                continue
            ids = np.array([tokenizer.encode(phrase).ids], dtype=np.int64)
            vector = normalized(text.run(None, {"input_ids": ids})[0])
            scores[phrase] = (vectors @ vector[0]).astype(float)
    return scores


def standardize(values):
    return (values - values.mean()) / max(values.std(), 1e-8)


def prepare(rows, scores, ids):
    cases = []
    for row in rows:
        en = scores[row["reference"]]
        parts = [scores["a photo of " + noun] for noun in row["intent"].split("|")]
        weakest = np.minimum.reduce([standardize(s) for s in parts])
        features = np.column_stack([en, standardize(en), weakest])
        for form in ("vi", "plain"):
            cases.append(dict(row=row, form=form, vi=scores[row[form]], en=en, features=features,
                              lookup=scores[rewrite(row[form], False)], accents=scores[rewrite(row[form])],
                              truth=[ids.index(i) for i in row["truth"]]))
    return cases


def score_order(order, truth):
    values = metrics(order, truth)
    if truth:
        values["top1"] = int(bool(order) and order[0] in truth)
        values["hit5"] = int(bool(set(order[:5]).intersection(truth)))
    return values


def rank(case, variant, model):
    en, vi = case["en"], case["vi"]
    if variant == "A":
        scores = vi
    elif variant in ("lookup", "accents"):
        scores = case[variant]
    elif variant == "B":
        scores = en
    elif variant == "D2_vector":
        scores = np.maximum(1 / (60 + ranks(en)), 1 / (60 + ranks(vi)))
    elif variant == "AND":
        scores = 0.5 * (standardize(en) + case["features"][:, 2])
    elif variant == "LR":
        mean, sd, weights = model
        logits = weights[0] + (case["features"] - mean) / sd @ weights[1:]
        scores = 1 / (1 + np.exp(-logits))
    else:
        raise ValueError(variant)
    # Rerankers can only reorder the top 50 retrieved by the reference phrase.
    source = en if variant in ("AND", "LR") else scores
    pool = np.argsort(-source, kind="stable")[:50]
    ordered = pool[np.argsort(-scores[pool], kind="stable")]
    return ordered.tolist(), float(scores[ordered[0]])


def run(cases, variant, model, ids, threshold=None):
    results = []
    for case in cases:
        row = case["row"]
        pool, best = rank(case, variant, model)
        top = [] if threshold is not None and best < threshold else [ids[i] for i in pool[:10]]
        values = score_order(top, row["truth"])
        if row["truth"]:
            values["coverage50"] = len(set(case["truth"]).intersection(pool)) / len(row["truth"])
        results.append(dict(intent=row["intent"], form=case["form"], kind=row["kind"],
                            best=best, top=top, metrics=values))
    return results


def select_gate(validation, model, ids):
    # Reject the whole query or preserve its ranking. The threshold is fit only on validation.
    rows = run(validation, "LR", model, ids)
    thresholds = [0.0] + sorted({float(np.nextafter(r["best"], np.inf)) for r in rows})
    sweep = []
    for threshold in thresholds:
        stats = summarize(run(validation, "LR", model, ids, threshold))
        objective = (stats["ndcg10"] + 2 - stats["falseAnswer"] - stats["falseEmpty"]) / 3
        sweep.append(dict(threshold=threshold, objective=objective, metrics=stats))
    return max(sweep, key=lambda item: (item["objective"], -item["threshold"])), sweep


def paired(rows, baseline):
    diffs = defaultdict(list)
    for a, b in zip(rows, baseline, strict=True):
        assert (a["intent"], a["form"]) == (b["intent"], b["form"])
        if "ndcg10" in a["metrics"]:
            diffs[a["intent"]].append(a["metrics"]["ndcg10"] - b["metrics"]["ndcg10"])
    delta = [np.mean(v) for v in diffs.values()]
    sample = np.random.default_rng(20261215).choice(delta, (10000, len(delta))).mean(axis=1)
    return dict(n=len(delta), mean=float(np.mean(delta)), interval95=np.quantile(sample, [.025, .975]).tolist())


def clip():
    photos, labels = gallery()
    ids = list(photos)
    rows = query_set(labels)
    cases = prepare(rows, encode_clip(photos, rows), ids)
    parts = {s: [c for c in cases if c["row"]["split"] == s] for s in ("train", "validation", "test")}
    model = train([c for c in parts["train"] if c["form"] == "vi"])
    chosen, sweep = select_gate(parts["validation"], model, ids)
    variants = {}
    for row in rows:
        row["rewrites"] = {k: rewrite(row[k], False) for k in ("vi", "plain")}
        row["accentRewrites"] = {k: rewrite(row[k]) for k in ("vi", "plain")}
    for name in ("A", "B", "D2_vector", "AND", "LR", "LR_gate", "lookup", "accents"):
        threshold = chosen["threshold"] if name == "LR_gate" else None
        result = run(parts["test"], name.split("_gate")[0], model, ids, threshold)
        groups = {k: summarize([r for r in result if k in (r["kind"], r["form"])])
                  for k in ("single", "pair", "absent_single", "absent_pair", "vi", "plain")}
        variants[name] = dict(metrics=summarize(result), groups=groups, rows=result)
        print(name, variants[name]["metrics"])
    comparison = {k: paired(v["rows"], variants["B"]["rows"]) for k, v in variants.items() if k != "B"}
    write("clip", dict(sha256=SHA256, ids=ids, queries=rows, model=[a.tolist() for a in model],
                       gate=chosen, validationSweep=sweep, variants=variants, versusB=comparison))


def latency(samples):
    return dict(n=len(samples), p50=float(np.median(samples)), p95=float(np.percentile(samples, 95)))


def gemini():
    photos, labels = gallery()
    items = load(CACHE / "manifest.json")["items"]
    ids = [int(r["label"]) for r in items]
    assert ids == sorted(photos)[:20]
    truth = {i: labels[i] for i in ids}
    for item in items:
        assert item["sha256"] == hashlib.sha256(photos[int(item["label"])]).hexdigest()
    native = load(CACHE / "native-images-768.json")
    predictions = load(CACHE / "description-pilot-v1.json")
    translated = load(CACHE / "query-pilot-v1.json")
    original = load(CACHE / "original.json")
    gateway = load(CACHE / "gateway.json")
    vectors = np.array([native[item["sha256"]]["vector"] for item in items])
    assert vectors.shape == (20, 768)
    tags = {}
    for item in items:
        prediction = predictions[item["sha256"]]["description"]
        tags[int(item["label"])] = sorted(set(prediction["subjects"] + prediction["objects"]
                                              + prediction["categories"]))
    by_variant = defaultdict(list)
    details = []
    for query, classes in PILOT.items():
        relevant = relevance(truth, classes)
        scores = vectors @ translated[query]["translated"]["vector"]
        raw = vectors @ original[query]["vector"]
        trace = {}
        orders = {}
        for name, runs in gateway["variants"].items():
            matches = [r for r in runs if r["query"] == query]
            assert len(matches) == 4 and all(r["ranking"] == matches[0]["ranking"] for r in matches)
            trace[name] = {field: list(map(int, matches[0][field])) for field in ("metadata", "descriptions")}
            orders[name] = list(map(int, matches[0]["ranking"]))
        assert orders["B"] == [ids[i] for i in np.argsort(-scores, kind="stable")[:10]]
        orders["A"] = [ids[i] for i in np.argsort(-raw, kind="stable")[:10]]
        dual = np.maximum(1 / (60 + ranks(scores)), 1 / (60 + ranks(raw)))
        for rank, key in enumerate(trace["C"]["descriptions"], start=1):
            dual[ids.index(key)] += 1 / (60 + rank)
        orders["D2"] = [ids[i] for i in np.argsort(-dual, kind="stable")[:10]]
        # Query-only concept lookup, using model predictions rather than the COCO tags.
        required = set(concepts(query))
        confirmed = [key for key in orders["B"] if required and required.issubset(tags[key])]
        orders["promote"] = confirmed + [key for key in orders["B"] if key not in confirmed]
        orders["strict"] = confirmed
        details.append(dict(query=query, classes=classes, truth=relevant, concepts=sorted(required),
                            fallback=translated[query]["translated"]["fallback"], trace=trace,
                            cosine=[float(scores[ids.index(key)]) for key in orders["B"]]))
        for variant, order in orders.items():
            by_variant[variant].append(dict(intent=query, top=order, metrics=score_order(order, relevant)))
    results = {}
    for variant, rows in by_variant.items():
        counts = {}
        for k in (1, 2, 3, 5, 10):
            correct = sum(len(set(q["truth"]).intersection(r["top"][:k]))
                          for q, r in zip(details, rows, strict=True))
            counts[k] = dict(correct=correct, returned=sum(len(r["top"][:k]) for r in rows),
                             relevant=sum(len(q["truth"]) for q in details))
        results[variant] = dict(metrics=summarize(rows), counts=counts, rows=rows)
        print(variant, results[variant]["metrics"])
    timing = {key: latency([r["latencyMs"] for r in values.values()])
              for key, values in (("image", native), ("description", predictions),
                                  ("query", translated), ("original", original))}
    for name, runs in gateway["variants"].items():
        timing[name] = latency([r["latencyMs"] for r in runs if r["round"] > 0])
    write("gemini", dict(sha256=SHA256, ids=ids, predictions=tags, queries=details, variants=results,
                         latencyMs=timing, config=gateway["config"], gateway=gateway["variants"]))


if __name__ == "__main__":
    cli = argparse.ArgumentParser()
    cli.add_argument("--gemini", action="store_true")
    if cli.parse_args().gemini:
        gemini()
    else:
        clip()
