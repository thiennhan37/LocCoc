"""Grade the 20-photo Gemini pilot; freeze its acceptance rule using five validation intents."""

import json
import math
from collections import defaultdict
from pathlib import Path

import numpy as np

ROOT=Path(__file__).resolve().parents[2]
LOG=ROOT/"logs/moment-dimensions"
REPORTS=ROOT/"docs/reports"
BASE_TRUTH={
    "người": {"person_man":2,"person_woman":2,"person_outdoors":2,"cycling":2,"cat_home":1},
    "xe":{"cycling":2,"bicycle_road":2,"bicycle_city":2,"car_dark":2,"car_sport":2},
    "xe đạp":{"cycling":2,"bicycle_road":2,"bicycle_city":2},
    "chó":{"dog_golden":2,"dog_small":2},"mèo":{"cat_home":2,"cat_portrait":2},
    "cà phê":{"coffee_beans":2,"coffee_cup":1},"hoa":{"flowers":2},
    "tàu vũ trụ":{},"máy bay":{},"đàn piano":{},
}
CHALLENGE={"ô tô":{"car_dark":2,"car_sport":2},"đồ ăn":{"food_salad":2,"food_table":2},
           "phong cảnh":{"landscape":2,"mountains":2,"bicycle_city":1},
           "chân dung":{"person_man":2,"person_woman":2,"person_outdoors":2},
           **{q:{} for q in ("tàu ngầm","bàn phím","con voi","đèn giao thông","trực thăng","đàn violin")}}
VALIDATION=["người","xe","chó","hoa","tàu vũ trụ"]


def load(path):
    return json.loads(path.read_text("utf-8"))


def grade(ranking, truth):
    if not truth:
        return dict(falseAnswer=int(bool(ranking)))
    def dcg(values):
        return sum((2**v-1)/math.log2(i+2) for i,v in enumerate(values[:10]))
    primary={s for s,v in truth.items() if v==2}
    return dict(p3=len(primary.intersection(ranking[:3]))/3, recall10=len(primary.intersection(ranking[:10]))/len(primary),
                ndcg10=dcg([truth.get(i,0) for i in ranking])/dcg(sorted(truth.values(),reverse=True)),
                falseEmpty=int(not ranking))


def summary(rows):
    data=defaultdict(list)
    for row in rows:
        for k,v in row["metrics"].items():
            data[k].append(v)
    return {k:float(np.mean(v)) for k,v in data.items()}


def main():
    gateway=load(REPORTS/"2026-12-14-image-gateway.json")
    images=load(LOG/"manifest.json")["items"]
    native=load(LOG/"native-images-768.json")
    pairs=load(LOG/"query-pilot-v1.json")
    desc=load(LOG/"description-pilot-v1.json")
    names=[i["label"] for i in images]
    vectors=np.array([native[i["sha256"]]["vector"] for i in images])
    ranks={}
    for q, pair in pairs.items():
        ranks[q]={}
        for k,row in pair.items():
            order=np.argsort(-(vectors@row["vector"]),kind="stable")
            ranks[q][k]=1+np.argsort(order)
    label_ranks={r["query"]:r["descriptions"] for r in gateway["C"] if r["round"]==0}
    def replay(query,variant,weight=1,threshold=0):
        vi,en=[1/(60+ranks[query][k]) for k in ("original","translated")]
        image=vi if variant=="A" else en
        if variant in ("D2","D","E"):
            image=np.maximum(image,vi)
            if query=="xe" and variant in ("D","E"):
                image=np.maximum(image,1/(60+ranks["phương tiện đường bộ"]["original"]))
        scores=dict(zip(names,image))
        if variant not in ("A","B"):
            for i,asset in enumerate(label_ranks[query]):
                scores[asset]+=weight/(61+i)
        ordered=sorted(names,key=lambda s:(-scores[s],names.index(s)))
        top=[s for s in ordered if scores[s]>=threshold][:10]
        return dict(query=query,top=top,best=float(scores[ordered[0]]),metrics=grade(top,BASE_TRUTH[query]))

    for variant in ("B","C","E0"):
        for row in gateway[variant]:
            assert row["ranking"]==replay(row["query"],variant,2 if variant=="E0" else 1)["top"],(variant,row["query"])
    best=None
    for weight in (1,2):
        absent=max(replay(q,"E0",weight)["best"] for q in VALIDATION if not BASE_TRUTH[q])
        for threshold in (0,float(np.nextafter(absent,np.inf))):
            val=summary([replay(q,"E0",weight,threshold) for q in VALIDATION])
            key=((val["ndcg10"]+1-val["falseAnswer"]+1-val["falseEmpty"])/3,val["ndcg10"])
            if best is None or key>best[0]:
                best=key,weight,threshold
    _,weight,threshold=best
    report=dict(config=dict(weight=weight,threshold=threshold),validation=VALIDATION,qrels=BASE_TRUTH,
                variants={},latencyMs={},classification={},subjectClassification={})
    for name in ("A","B","C","E0_rank","E0","D2","D","E"):
        variant=name.split("_")[0]
        results=[replay(q,variant,weight if variant in ("E0","E") else 1,threshold if name in ("E0","E") else 0)
                 for q in BASE_TRUTH]
        report["variants"][name]=dict(rows=results,test=summary([r for r in results if r["query"] not in VALIDATION]),
                                     validation=summary([r for r in results if r["query"] in VALIDATION]))
    for name, group in gateway.items():
        report["latencyMs"][name]={}
        for phase, subset in [("firstPass",[r for r in group if not r["round"]]),("repeat",[r for r in group if r["round"]])]:
            times=[r["latencyMs"] for r in subset]
            report["latencyMs"][name][phase]=dict(n=len(times),p50=float(np.median(times)),p95=float(np.percentile(times,95)))
    for mode, times in [("ingestDescription",[v["latencyMs"] for v in desc.values()]),
                        ("ingestNativeImage",[v["latencyMs"] for v in native.values()]),
                        ("nativeVI",[p["original"]["latencyMs"] for p in pairs.values()]),
                        ("translationAndEmbedding",[p["translated"]["latencyMs"] for p in pairs.values()])]:
        report["latencyMs"][mode]=dict(n=len(times),p50=float(np.median(times)),p95=float(np.percentile(times,95)))
    gold={"person":set(list(names[:3])+["cycling"]),"animal":set(names[8:12]),"vehicle":set(names[3:8]),
          "food":{"coffee_beans","food_salad","food_table"},"plant":{"plants","flowers"},"landscape":{"landscape","mountains"}}
    for concept,truth in gold.items():
        predicted={i["label"] for i in images if concept in desc[i["sha256"]]["description"]["categories"]}
        tp=len(predicted&truth)
        report["classification"][concept]=dict(tp=tp,fp=sorted(predicted-truth),fn=sorted(truth-predicted),
            precision=tp/len(predicted) if predicted else None,recall=tp/len(truth))
    subject_truth={"bicycle":{"cycling","bicycle_road","bicycle_city"},"car":{"car_dark","car_sport"},
                   "dog":{"dog_golden","dog_small"},"cat":{"cat_home","cat_portrait"},"flower":{"flowers"}}
    for label, truth in subject_truth.items():
        predicted={i["label"] for i in images if label in desc[i["sha256"]]["description"]["subjects"]}
        tp=len(predicted&truth)
        report["subjectClassification"][label]=dict(support=len(truth),predicted=len(predicted),
            precision=tp/len(predicted) if predicted else None,recall=tp/len(truth),
            fp=sorted(predicted-truth),fn=sorted(truth-predicted))
    path=REPORTS/"2026-12-14-image-challenge.json"
    if path.exists():
        challenge=load(path)
        assert challenge["config"]==report["config"]
        report["challenge"]={}
        challenge_queries=load(LOG/"query-challenge-v1.json")
        report["challengeFallbacks"]=[q for q,v in challenge_queries.items() if v["translated"]["fallback"]]
        for variant,rows in challenge["variants"].items():
            graded=[dict(query=r["query"],top=r["ranking"],metrics=grade(r["ranking"],CHALLENGE[r["query"]]))
                    for r in rows if r["round"]==0]
            assert {r["query"] for r in graded}==set(CHALLENGE)
            report["challenge"][variant]=dict(summary=summary(graded),rows=graded)
        report["challengeQrels"]=CHALLENGE
    (REPORTS/"2026-12-14-image-gemini.json").write_text(json.dumps(report,ensure_ascii=False,indent=2)+"\n","utf8")
    print(report["config"])


if __name__=="__main__":
    main()
