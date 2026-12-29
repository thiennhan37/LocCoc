"""Extract repeatable offline search signals. Inputs and model weights stay in logs/."""

import hashlib
import io
import json
import argparse
from pathlib import Path

import numpy as np
import onnxruntime as ort
import pyarrow.parquet as pq
from PIL import Image
from tokenizers import Tokenizer

from corpus import ABSENT, SUBJECTS, queries, stable_key

ROOT = Path(__file__).resolve().parents[2]
LOG = ROOT / "logs"
MODEL = LOG / "clip-eval"
DATA = LOG / "cifar100-test.parquet"
HASHES = {DATA: "98776c529bb146a9c791229df74a5cf076be9b43d82dbbd334b6a7788d73dc68",
          MODEL / "text_model_quantized.onnx": "73baab855d406190da9faa498cfedf65f15cf309f4cc7385b7b032e6d08e5c3a",
          MODEL / "vision_model_quantized.onnx": "583fd1110a514667812fee7d684952aaf82a99b959760c8d7dca7e0ab9839299"}


def normalized(v):
    return v / np.maximum(np.linalg.norm(v, axis=-1, keepdims=True), 1e-12)


def session(name):
    opts = ort.SessionOptions()
    opts.intra_op_num_threads = 4
    return ort.InferenceSession(str(MODEL / (name + "_model_quantized.onnx")), opts,
                                providers=["CPUExecutionProvider"])


def main():
    cli=argparse.ArgumentParser()
    cli.add_argument("--replicate",action="store_true",help="Encode a second, disjoint 240-photo gallery")
    replicate=cli.parse_args().replicate
    for path, expected in HASHES.items():
        if hashlib.sha256(path.read_bytes()).hexdigest() != expected:
            raise ValueError(f"Input checksum mismatch: {path.name}")
    table = pq.read_table(DATA)
    features = json.loads(table.schema.metadata[b"huggingface"])["info"]["features"]
    classes = features["fine_label"]["names"]
    fine = [classes[index] for index in table["fine_label"].to_pylist()]
    refs, gallery = {}, []
    for name in sorted(SUBJECTS):
        ids = sorted((i for i, label in enumerate(fine) if label == name), key=stable_key)
        refs[name] = ids[:12]
        if name not in ABSENT:
            gallery.extend(ids[22:32] if replicate else ids[12:22])
    gallery.sort()
    ref_ids = [i for values in refs.values() for i in values]
    ids = gallery + ref_ids
    assert len(gallery) == 240 and len(set(ids)) == len(ids)
    config = json.loads((MODEL / "preprocessor_config.json").read_text())
    mean, std = (np.array(config[key], dtype=np.float32) for key in ("image_mean", "image_std"))
    vision = session("vision")
    vectors = []
    for start in range(0, len(ids), 8):
        batch = []
        for i in ids[start:start+8]:
            with Image.open(io.BytesIO(table["img"][i].as_py()["bytes"])) as photo:
                pixels = np.asarray(photo.convert("RGB").resize((224,224), Image.Resampling.BICUBIC), np.float32)
                batch.append(((pixels / 255 - mean) / std).transpose(2,0,1))
        vectors.extend(vision.run(None, {"pixel_values": np.stack(batch)})[0])
    vectors = normalized(np.asarray(vectors))
    lookup = dict(zip(ids, vectors))
    prototypes = normalized(np.array([np.mean([lookup[i] for i in refs[key]], axis=0) for key in refs]))
    photos = vectors[:len(gallery)]
    probs = photos @ prototypes.T
    text = session("text")
    tokenizer = Tokenizer.from_file(str(MODEL / "tokenizer.json"))
    cases = queries()
    phrases = sorted({q[key] for q in cases for key in ("query","english","alias") if q[key]})
    scores = {}
    for phrase in phrases:
        tokens = np.array([tokenizer.encode(phrase).ids], dtype=np.int64)
        vec = normalized(text.run(None, {"input_ids": tokens})[0])
        scores[phrase] = (photos @ vec[0]).tolist()
    result = dict(ids=gallery, truth=[fine[i] for i in gallery], referenceIds=refs,
                  subjects=list(refs), subjectScores=probs.tolist(), textScores=scores, queries=cases)
    output="cifar-search-replication.json" if replicate else "cifar-search-signals.json"
    (LOG / output).write_text(json.dumps(result, ensure_ascii=False), "utf-8")
    print(f"{len(gallery)} images, {len(ref_ids)} references, {len(cases)} queries")


if __name__ == "__main__":
    main()
