"""Exploratory Vietnamese noun lookup. No access to per-image or per-query answers."""

import re
import unicodedata

from corpus import fold


ALIASES = {
    "person": "người",
    "dog": "chó|cún",
    "cat": "mèo",
    "giraffe": "hươu cao cổ",
    "elephant": "voi",
    "cow": "bò",
    "sheep": "cừu",
    "truck": "xe tải",
    "car": "ô tô|xe hơi",
    "bus": "xe buýt|xe bus",
    "airplane": "máy bay",
    "train": "tàu hỏa|xe lửa",
    "motorcycle": "xe máy|mô tô",
    "bicycle": "xe đạp",
    "boat": "thuyền",
    "traffic light": "đèn giao thông",
    "fire hydrant": "trụ cứu hỏa",
    "parking meter": "máy tính tiền đỗ xe",
    "surfboard": "ván lướt sóng",
    "frisbee": "đĩa ném",
    "umbrella": "ô che mưa|cây dù",
    "backpack": "ba lô|balo",
    "handbag": "túi xách",
    "clock": "đồng hồ",
    "vase": "lọ hoa|bình hoa",
    "potted plant": "chậu cây",
    "teddy bear": "gấu bông",
    "chair": "ghế đơn|ghế ngồi",
    "couch": "ghế sofa|ghế dài",
    "dining table": "bàn ăn",
    "remote control": "điều khiển|remote",
    "cell phone": "điện thoại|smartphone",
    "keyboard": "bàn phím",
    "oven": "lò nướng",
    "toaster": "máy nướng bánh mì",
    "refrigerator": "tủ lạnh",
    "cup": "cốc|ly",
    "knife": "dao",
    "fork": "nĩa",
    "bottle": "chai",
    "bowl": "bát|tô",
    "apple": "táo",
    "cake": "bánh kem|bánh ngọt",
    "broccoli": "bông cải xanh|súp lơ xanh",
}
EXACT = {word: name for name, words in ALIASES.items() for word in words.split("|")}
FOLDED = {fold(word): name for word, name in EXACT.items()}
PLAIN = {word: name for word, name in FOLDED.items() if word not in {"cho", "voi", "to"}}
PLAIN.update({"con cho": "dog", "con voi": "elephant", "cai to": "bowl"})


def extract(text, vocabulary):
    words = sorted(vocabulary, key=len, reverse=True)
    pattern = r"\b(?:" + "|".join(map(re.escape, words)) + r")\b"
    return list(dict.fromkeys(vocabulary[m.group()] for m in re.finditer(pattern, text)))


def concepts(query, preserve_accents=True):
    text = unicodedata.normalize("NFC", query).lower()
    if not preserve_accents:
        return extract(fold(text), FOLDED)
    return extract(text, EXACT if fold(text) != text else PLAIN)
