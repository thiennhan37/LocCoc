"""Run intent-disjoint validation and held-out comparisons on frozen image/text signals."""

import json
import math
from collections import defaultdict
from pathlib import Path

import numpy as np

from corpus import GROUPS, PARENT, SUBJECTS, fold

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "docs/reports/2026-12-14-image-search.json"


def ranks(values):
    order = np.argsort(-values, kind="stable")
    return np.argsort(order) + 1


def metrics(order, relevant):
    relevant = set(relevant)
    if not relevant:
        return {"falseAnswer": int(len(order) > 0)}
    gain = sum(1 / math.log2(i+2) for i, item in enumerate(order[:10]) if item in relevant)
    ideal = sum(1 / math.log2(i+2) for i in range(min(len(relevant), 10)))
    return dict(p3=len(set(order[:3]) & relevant)/3, recall10=len(set(order[:10]) & relevant)/len(relevant),
                ndcg10=gain/ideal, falseEmpty=int(len(order) == 0))


def summarize(rows):
    by_intent = defaultdict(list)
    for row in rows:
        by_intent[row["intent"]].append(row["metrics"])
    values = defaultdict(list)
    for group in by_intent.values():
        for key in group[0]:
            values[key].append(np.mean([r[key] for r in group]))
    return {key: float(np.mean(v)) for key, v in values.items()}


def prepare(data):
    subjects = data["subjects"]
    predictions = [subjects[i] for i in np.argmax(data["subjectScores"], axis=1)]
    vocabulary = {fold(vi): key for key, vi in SUBJECTS.items()}
    vocabulary.update({fold(v[0]): key for key,v in GROUPS.items()})
    scores = {k: np.asarray(v) for k,v in data["textScores"].items()}
    rows = []
    for q in data["queries"]:
        concept = vocabulary.get(fold(q["query"]).removeprefix("anh co "))
        evidence = np.array([2 if p == concept or PARENT[p] == concept else
                             1 if concept in PARENT and PARENT[p] == PARENT[concept] else 0 for p in predictions])
        en = scores[q["english"]]
        original = scores[q["query"]]
        sources = [original, en]
        if q["alias"]:
            sources.append(scores[q["alias"]])
        # Strongest rank per image limits the vote from correlated vector variants.
        fused = np.max([1/(60+ranks(v)) for v in sources], axis=0)
        label = np.where(evidence > 0, 1/(60+ranks(evidence + en * 0.01)), 0)
        truth = [i for i, s in enumerate(data["truth"]) if q["intent"] in (s, PARENT[s])]
        dual=np.maximum(1/(60+ranks(en)),1/(60+ranks(original)))
        rows.append(dict(**q, truth=truth, en=en, vi=original, fused=fused, dual=dual, label=label,
                         evidence=evidence, features=np.column_stack([en, evidence == 2, evidence == 1])))
    return rows, predictions


def train(rows):
    x = np.vstack([r["features"] for r in rows])
    y = np.concatenate([np.isin(np.arange(len(r["en"])), r["truth"]) for r in rows])
    mean, sd = x.mean(axis=0), np.maximum(x.std(axis=0), 1e-6)
    x = np.column_stack([np.ones(len(x)), (x-mean)/sd])
    weights = np.zeros(x.shape[1])
    for _ in range(400):
        pred = 1/(1+np.exp(-x@weights))
        grad = x.T@(pred-y)/len(y)
        grad[1:] += 0.001*weights[1:]
        weights -= 0.3*grad
    return mean, sd, weights


def evaluate(rows, variant, weight=1, threshold=None, model=None):
    output = []
    for row in rows:
        visual = row["vi"] if variant == "A" else row["en"]
        image_rrf = row["fused"] if variant in ("D","E") else 1/(60+ranks(visual))
        if variant == "D2":
            image_rrf = row["dual"]
        labels = row["label"] if variant not in ("A","B") else np.zeros(len(visual))
        # Each source supplies at most 50. All methods keep at most 50 unique candidates.
        mask = image_rrf >= 1/110
        labels = np.where(labels >= 1/110, labels, 0)
        score = np.where(mask, image_rrf, 0) + weight*labels
        pool = np.argsort(-score, kind="stable")[:50]
        pool = pool[score[pool] > 0]
        if variant == "LR":
            mean, sd, w = model
            raw = w[0] + (row["features"]-mean)/sd @ w[1:]
            score = 1/(1+np.exp(-raw))
            pool = pool[np.argsort(-score[pool], kind="stable")]
        eligible = pool if threshold is None else pool[score[pool] >= threshold]
        order = eligible[:10].tolist()
        result = metrics(order, row["truth"])
        if row["truth"]:
            result["coverage50"] = len(set(row["truth"]) & set(pool))/len(row["truth"])
        output.append(dict(query=row["query"], intent=row["intent"], kind=row["kind"], metrics=result, bestScore=float(score[pool[0]]),
                           top=order, candidateCount=len(pool)))
    return output


def select(validation, variant, model):
    best = None
    for w in ([1] if variant == "LR" else [0.25,0.5,1,2]):
        thresholds = validation_thresholds(validation,variant,w,model)
        for cut in thresholds:
            m = summarize(evaluate(validation, variant, w, cut, model))
            objective = (m["ndcg10"] + 1-m["falseAnswer"] + 1-m["falseEmpty"])/3
            key = (objective, m["ndcg10"])
            if best is None or key > best[0]:
                best = key, dict(weight=w, threshold=cut)
    return best[1]


def validation_thresholds(validation,variant,weight,model):
    # Cutting more items can only decrease nDCG/coverage. A higher cutoff can improve
    # the objective only where it changes a no-answer query from nonempty to empty.
    rows=evaluate(validation,variant,weight,None,model)
    return [None]+sorted({float(np.nextafter(r["bestScore"],np.inf)) for r in rows if r["kind"]=="absent"})


def main():
    data = json.loads((ROOT/"logs/cifar-search-signals.json").read_text("utf-8"))
    rows, predictions = prepare(data)
    parts = {s: [r for r in rows if r["split"] == s] for s in ("train","validation","test")}
    model = train(parts["train"])
    configs = {v: select(parts["validation"], v, model) for v in ("E0","E","LR")}
    for v in ("A","B","C","D","D2"):
        configs[v] = dict(weight=1, threshold=None)
    configs["E0_rank"] = dict(configs["E0"], threshold=None)
    configs["E_rank"] = dict(configs["E"], threshold=None)
    report = dict(corpus="CIFAR-100 test", ids=data["ids"], truth=data["truth"], predictions=predictions,
                  referenceIds=data["referenceIds"], splits={s:[r["query"] for r in part] for s,part in parts.items()},
                  configs=configs, logistic=[a.tolist() for a in model], variants={})
    for name, config in configs.items():
        variant = name.split("_")[0]
        tested = evaluate(parts["test"], variant, **config, model=model)
        for row in tested:
            row["top"] = [data["ids"][i] for i in row["top"]]
        groups = {key: [r for r in tested if r["kind"] == key] for key in ("category", "subject", "absent")}
        groups["accented"] = [r for r in tested if r["query"] != fold(r["query"])]
        groups["unaccented"] = [r for r in tested if r["query"] == fold(r["query"])]
        groups["longForm"] = [r for r in tested if r["query"].startswith("ảnh có ")]
        report["variants"][name] = dict(
            validation=summarize(evaluate(parts["validation"], variant, **config, model=model)),
            test=summarize(tested),
            groups={key: dict(metrics=summarize(group), queries=len(group), intents=len({r["intent"] for r in group}))
                    for key, group in groups.items()},
            rows=tested,
        )
    report["classification"] = {}
    report["validationSweep"] = {}
    for name in ("E0","E","LR"):
        cuts = validation_thresholds(parts["validation"],name,configs[name]["weight"],model)
        report["validationSweep"][name]=[dict(threshold=cut,metrics=summarize(evaluate(parts["validation"],name,configs[name]["weight"],cut,model))) for cut in cuts]
    rng=np.random.default_rng(20261214)
    report["pairedNdcg10"]={}
    for newer, older in [("C","B"),("E0","C"),("D2","C"),("D","D2"),("E","E0"),("LR","E0")]:
        diffs=defaultdict(list)
        for a,b in zip(report["variants"][newer]["rows"],report["variants"][older]["rows"],strict=True):
            assert a["query"]==b["query"]
            if "ndcg10" in a["metrics"]:
                diffs[a["intent"]].append(a["metrics"]["ndcg10"]-b["metrics"]["ndcg10"])
        delta=[np.mean(v) for v in diffs.values()]
        boot=rng.choice(delta,size=(10000,len(delta)),replace=True).mean(axis=1)
        report["pairedNdcg10"][newer+"-"+older]=dict(mean=float(np.mean(delta)),intents=len(delta),
            interval95=np.quantile(boot,[0.025,0.975]).tolist())
    for field, actual, pred in [("subject",data["truth"],predictions),
                                ("category",[PARENT[s] for s in data["truth"]],[PARENT[s] for s in predictions])]:
        measures = {}
        for key in sorted(set(actual)|set(pred)):
            count, predicted = actual.count(key), pred.count(key)
            correct = sum(a == p == key for a,p in zip(actual,pred))
            measures[key] = dict(support=count, predicted=predicted, tp=correct,
                                 precision=correct/predicted if predicted else None, recall=correct/count if count else None)
        report["classification"][field] = dict(accuracy=sum(a==p for a,p in zip(actual,pred))/len(pred),labels=measures)
    replication=ROOT/"logs/cifar-search-replication.json"
    if replication.exists():
        extra=json.loads(replication.read_text("utf-8"))
        assert not set(extra["ids"]) & set(data["ids"])
        assert extra["referenceIds"]==data["referenceIds"]
        rep_rows,_=prepare(extra)
        test=[r for r in rep_rows if r["split"]=="test"]
        report["replication"]=dict(ids=extra["ids"],variants={})
        for name,config in configs.items():
            replay=evaluate(test,name.split("_")[0],**config,model=model)
            for r in replay:
                r["top"]=[extra["ids"][i] for i in r["top"]]
            report["replication"]["variants"][name]=dict(test=summarize(replay),rows=replay)
    OUT.write_text(json.dumps(report, ensure_ascii=False, indent=2, allow_nan=False)+"\n","utf-8")
    for name in sorted(configs):
        print(name, report["variants"][name]["test"])


if __name__ == "__main__":
    main()
