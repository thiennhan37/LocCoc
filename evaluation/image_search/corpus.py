"""Frozen pilot ontology. English keys are public class IDs, not runtime image labels."""

import hashlib
import unicodedata


# The last entries in ABSENT have reference pictures but no gallery pictures.
GROUPS = {
    "vehicle": ("xe", "road vehicle", "phương tiện đường bộ", {
        "bicycle": "xe đạp", "bus": "xe buýt", "motorcycle": "xe máy", "pickup_truck": "xe bán tải",
        "tractor": "máy kéo", "streetcar": "xe điện đường phố"}),
    "flower": ("hoa", "flower", "bông hoa", {
        "rose": "hoa hồng", "sunflower": "hoa hướng dương", "tulip": "hoa tulip", "orchid": "hoa lan"}),
    "fruit": ("trái cây", "fruit", "hoa quả", {
        "apple": "quả táo", "pear": "quả lê", "orange": "quả cam"}),
    "furniture": ("đồ nội thất", "furniture", "đồ đạc nội thất", {
        "bed": "giường", "chair": "ghế", "couch": "ghế sofa", "table": "bàn", "wardrobe": "tủ quần áo"}),
    "animal": ("động vật", "animal", "con vật", {
        "elephant": "con voi", "lion": "sư tử", "tiger": "con hổ", "rabbit": "con thỏ",
        "bear": "con gấu", "fox": "con cáo", "wolf": "chó sói", "camel": "lạc đà"}),
    "landscape": ("phong cảnh", "natural landscape", "cảnh thiên nhiên", {
        "forest": "rừng", "mountain": "núi", "sea": "biển", "cloud": "mây", "plain": "đồng bằng",
        "road": "con đường"}),
}
# Road is a separate subject and is intentionally excluded from landscape ground truth.
ABSENT = {"tractor", "streetcar", "orchid", "wardrobe", "fox", "wolf", "camel", "road"}
PARENT = {subject: group for group, (_, _, _, members) in GROUPS.items() for subject in members}
PARENT["road"] = "infrastructure"
SUBJECTS = {s: vi for _, _, _, members in GROUPS.values() for s, vi in members.items()}


def fold(text):
    return "".join(c for c in unicodedata.normalize("NFD", text.lower().replace("đ", "d"))
                   if not unicodedata.combining(c)).strip()


def stable_key(value):
    return hashlib.sha256(("loccoc-gallery-v1/" + str(value)).encode()).digest()


def queries():
    kinds = {"subject": sorted(SUBJECTS.keys() - ABSENT), "absent": sorted(ABSENT), "category": sorted(GROUPS)}
    rows = []
    for kind, intents in kinds.items():
        for i, key in enumerate(sorted(intents, key=stable_key)):
            split = ("test", "validation", "train", "train", "test", "validation", "train")[i % 7]
            if key in GROUPS:
                vi, en, alias, _ = GROUPS[key]
            else:
                vi, en, alias = SUBJECTS[key], key.replace("_", " "), None
            forms = [(vi, en, alias), (fold(vi), en, alias)]
            if i % 2 == 0:
                forms.append(("ảnh có " + vi, "a photo of " + en, None))
            for text, english, alt in dict.fromkeys(forms):
                rows.append(dict(query=text, english=english, alias=alt, intent=key, kind=kind, split=split))
    return rows
