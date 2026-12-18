"""Only image bytes go to the provider. COCO labels are for grading."""

import csv
import hashlib
from pathlib import Path
from zipfile import ZipFile

from coco_data import ROOT
from corpus import fold

DIRECTORY = ROOT / "logs/coco-val2017"
LABELS = ROOT / "logs/coco2017labels.zip"
SHA256 = "51a5175c894a7a1010f90eb4cba613473445f02633b684ed46c0292a997d0234"


def annotations():
    if hashlib.sha256(LABELS.read_bytes()).hexdigest() != SHA256:
        raise ValueError("COCO 2017 labels checksum mismatch")
    with ZipFile(LABELS) as archive:
        names = sorted(n for n in archive.namelist()
                       if n.startswith("coco/labels/val2017/") and n.endswith(".txt"))
        return {int(Path(n).stem): {int(line.split()[0]) for line in archive.read(n).splitlines()}
                for n in names[:160]}


def cases():
    with Path(__file__).with_name("coco_queries.tsv").open(encoding="utf-8") as source:
        for i, row in enumerate(csv.DictReader(source, delimiter="\t")):
            yield dict(query=fold(row["alternate"]) if i % 2 else row["vietnamese"],
                       form="plain" if i % 2 else "vi", intent=row["english"],
                       classes=list(map(int, row["classes"].split(","))))


if __name__ == "__main__":
    import time
    from concurrent.futures import ThreadPoolExecutor
    from urllib.request import urlopen
    from PIL import Image
    from io import BytesIO

    def download(key):
        path = DIRECTORY / f"{key:012}.jpg"
        if path.exists():
            with Image.open(path) as image:
                image.verify()
            return
        for attempt in range(4):
            try:
                with urlopen("https://s3.amazonaws.com/images.cocodataset.org/val2017/" + path.name,
                             timeout=25) as response:
                    data = response.read()
                with Image.open(BytesIO(data)) as image:
                    if image.format != "JPEG":
                        raise ValueError(path.name)
                    image.verify()
                temp = path.with_suffix(".tmp")
                temp.write_bytes(data)
                temp.replace(path)
                return
            except OSError:
                if attempt == 3:
                    raise
                time.sleep(2 ** attempt)

    DIRECTORY.mkdir(exist_ok=True)
    with ThreadPoolExecutor(max_workers=6) as pool:
        print("COCO val2017 photos", len(list(pool.map(download, annotations()))))
