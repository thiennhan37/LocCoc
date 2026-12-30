"""Pinned COCO128 detection annotations. Use only the JPEGs as model inputs."""

import hashlib
from pathlib import Path
from zipfile import ZipFile

ROOT = Path(__file__).resolve().parents[2]
ARCHIVE = ROOT / "logs/coco128-loccoc.zip"
CACHE = ROOT / "logs/coco-gemini"
SHA256 = "61e5e3028863d8ffc3b81d6a514603954889f0edd5e4b44c4ce60b2da99aeb8e"

# Frozen before collecting embeddings. Each tuple requires all listed classes.
PILOT = {
    "Tìm giúp mình mấy tấm có cún với": (16,),
    "Có tấm nào chụp hươu cao cổ không?": (23,),
    "tim lai hinh co xe may": (3,),
    "Cho mình xem ảnh có máy bay nhé": (4,),
    "Mình nhớ có tấm chụp một con voi": (20,),
    "Tìm ảnh có cả xe đạp lẫn chó": (1, 16),
    "Xe tải và ô tô con cùng xuất hiện trong hình nào?": (7, 2),
    "Có ảnh nào thấy mèo không nhỉ?": (15,),
    "tim hinh co xe buyt": (5,),
    "Tấm nào có cả người và máy bay vậy?": (0, 4),
}


def gallery():
    if hashlib.sha256(ARCHIVE.read_bytes()).hexdigest() != SHA256:
        raise ValueError("Unexpected COCO128 archive")
    photos, labels = {}, {}
    with ZipFile(ARCHIVE) as archive:
        for name in sorted(archive.namelist()):
            if not name.endswith(".jpg"):
                continue
            key = int(Path(name).stem)
            annotation = name.replace("/images/", "/labels/").replace(".jpg", ".txt")
            if key in {250, 508}:  # No annotation file in this archive
                continue
            photos[key] = archive.read(name)
            labels[key] = {int(line.split()[0]) for line in archive.read(annotation).splitlines()}
    assert len(photos) == 126
    return photos, labels
