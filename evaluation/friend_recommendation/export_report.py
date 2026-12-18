"""Export a local benchmark report into aggregate-only, shareable documents."""

import argparse
import html
import json
import shutil
import statistics
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
PREFIX = "2026-12-13-friend-recommendation-snap"
LABELS = {
    "loccoc_current": "LocCoc hiện tại",
    "random_global": "Ngẫu nhiên toàn bộ",
    "random_candidates": "Ngẫu nhiên trong tập ứng viên",
    "common_neighbors": "Common Neighbors",
    "jaccard": "Jaccard",
    "adamic_adar": "Adamic–Adar",
}


def chart(report):
    svg = [
        '<svg xmlns="http://www.w3.org/2000/svg" width="1180" height="470" viewBox="0 0 1180 470" role="img" aria-labelledby="title description">',
        '<title id="title">SNAP friend recommendation benchmark at K=10</title>',
        '<desc id="description">Mean across three static 80/20 edge splits. Whiskers show minimum and maximum across splits, not confidence intervals.</desc>',
        '<rect width="1180" height="470" fill="#f8fafc"/>',
        '<g font-family="Arial, sans-serif" fill="#0f172a">',
        '<text x="28" y="33" font-size="22" font-weight="bold">SNAP Facebook · Top 10 recommendation quality</text>',
        '<text x="28" y="57" font-size="13">4,039 nodes · 88,234 edges · 3 seeds · 20% held-out edges per split</text>',
    ]
    methods = list(LABELS)
    english = [
        "LocCoc current",
        "Global random",
        "Candidate random",
        "Common Neighbors",
        "Jaccard",
        "Adamic-Adar",
    ]
    for column, (metric, label) in enumerate(
        (("precision", "Precision@10"), ("recall", "Recall@10"), ("ndcg", "nDCG@10"))
    ):
        origin = 28 + column * 390
        svg.append(
            f'<text x="{origin}" y="96" font-size="17" font-weight="bold">{label}</text>'
        )
        for tick in (0, 0.25, 0.5, 0.75, 1):
            x = origin + 140 + 185 * tick
            svg.append(f'<line x1="{x}" y1="115" x2="{x}" y2="385" stroke="#e2e8f0"/>')
            svg.append(
                f'<text x="{x}" y="405" text-anchor="middle" font-size="11">{tick:g}</text>'
            )
        for row, method in enumerate(methods):
            value = report["aggregate"][method]["10"][metric]
            y = 128 + row * 44
            color = (
                "#2563eb"
                if method == "loccoc_current"
                else "#059669"
                if method == "adamic_adar"
                else "#94a3b8"
            )
            x = origin + 140
            svg.append(
                f'<text x="{origin}" y="{y + 15}" font-size="12">{html.escape(english[row])}</text>'
            )
            svg.append(
                f'<rect x="{x}" y="{y}" width="{max(0.6, 185 * value["mean"]):.3f}" height="23" rx="3" fill="{color}"/>'
            )
            low, high = x + 185 * value["min"], x + 185 * value["max"]
            svg.append(
                f'<path d="M {low:.3f} {y + 11.5} H {high:.3f} M {low:.3f} {y + 7} V {y + 16} M {high:.3f} {y + 7} V {y + 16}" stroke="#0f172a"/>'
            )
            svg.append(
                f'<text x="{origin + 338}" y="{y + 16}" font-size="12">{value["mean"]:.4f}</text>'
            )
    svg.extend(
        [
            '<text x="28" y="440" font-size="12">Bars = macro mean across seeds; whiskers = split min/max. Static link reconstruction, not acceptance probability.</text>',
            "</g></svg>",
        ]
    )
    return "\n".join(svg)


def markdown(report):
    aggregate, runs = report["aggregate"], report["runs"]
    lines = [
        "# Đánh giá đề xuất bạn bè bằng SNAP ego-Facebook",
        "",
        "Ngày thực hiện: 13/12/2026. Phạm vi: đánh giá thuật toán ngoại tuyến trên dữ liệu quan hệ thực đã ẩn danh.",
        "",
        "## Kết quả chính",
        "",
        (
            "Thuật toán LocCoc hiện tại có khả năng khôi phục quan hệ bị ẩn tốt hơn hai đối chứng ngẫu nhiên. "
            "Adamic–Adar cải thiện thứ hạng trên cùng tập ứng viên trong cả ba lần chia. "
            "Đây là bằng chứng để thử nghiệm tiếp; thuật toán phục vụ người dùng chưa được thay đổi."
        ),
        "",
        f"![So sánh ba chỉ số tại K=10]({PREFIX}.svg)",
        "",
        "| Phương pháp | Precision@10 | Recall@10 | nDCG@10 |",
        "| --- | ---: | ---: | ---: |",
    ]
    for method, label in LABELS.items():
        values = aggregate[method]["10"]
        lines.append(
            f"| {label} | {values['precision']['mean']:.2%} | {values['recall']['mean']:.2%} | {values['ndcg']['mean']:.4f} |"
        )
    current, aa = aggregate["loccoc_current"]["10"], aggregate["adamic_adar"]["10"]
    candidate_recall = statistics.fmean(run["candidate_recall_macro"] for run in runs)
    lines += [
        "",
        f"- LocCoc hiện tại tìm lại trung bình khoảng {10 * current['precision']['mean']:.2f} quan hệ bị ẩn trong 10 đề xuất.",
        f"- Recall@10 = {current['recall']['mean']:.2%}: trung bình theo người dùng, top 10 chứa tỷ lệ này trong toàn bộ bạn bè bị ẩn của họ.",
        f"- HitRate@10 = {current['hit_rate']['mean']:.2%}: tỷ lệ người dùng có ít nhất một quan hệ bị ẩn xuất hiện trong top 10.",
        f"- Recall của tập tối đa 500 ứng viên = {candidate_recall:.2%}. Vì phần lớn đáp án đã vào tập ứng viên, có cơ sở ưu tiên cải thiện xếp hạng.",
        (
            f"- Adamic–Adar tăng Precision@10 thêm {(aa['precision']['mean'] - current['precision']['mean']) * 100:.2f} điểm phần trăm; "
            f"Recall@10 thêm {(aa['recall']['mean'] - current['recall']['mean']) * 100:.2f} điểm phần trăm. Không diễn giải thành tăng tỷ lệ chấp nhận lời mời."
        ),
        "- Common Neighbors gần bằng thuật toán hiện tại vì thứ tự hai bước cùng dùng số bạn chung; khác biệt nhỏ đến từ thứ tự ứng viên chỉ có đường ba bước.",
        "",
        "## Dữ liệu và phương pháp",
        "",
        "- Nguồn: [Stanford SNAP ego-Facebook](https://snap.stanford.edu/data/egonets-Facebook.html). Dùng danh sách cạnh kết hợp, không dùng thông tin hồ sơ.",
        f"- Đã kiểm tra đúng {report['dataset']['nodes']:,} nút và {report['dataset']['edges']:,} cạnh vô hướng duy nhất; không có self-loop.",
        "- Mỗi lần chia: 70.588 cạnh đầu vào và 17.646 cạnh giữ lại làm đáp án. Seeds cố định trước khi đo: 42, 2026, 2027.",
        "- Mỗi cạnh đáp án bị loại ở cả hai chiều trước khi tạo ứng viên và tính điểm; không lấy mẫu âm để làm tăng điểm.",
        "- Đánh giá toàn bộ người dùng có bạn bị ẩn, bao gồm người dùng có bậc đầu vào bằng 0. Những người không có đáp án giữ lại được đếm riêng, không đưa vào trung bình Recall.",
        "- Mô phỏng quy tắc production: ưu tiên hai bước theo số bạn chung, chỉ bổ sung ba bước khi chưa đủ 500; xếp ba bước theo số đường đi. Tie-break bằng UUIDv5 cố định.",
        "- Common Neighbors/Jaccard/Adamic–Adar xếp lại cùng tập tối đa 500 ứng viên. Ngẫu nhiên toàn bộ lấy từ mọi nút chưa kết bạn trong đồ thị đầu vào.",
        "- Không tối ưu trọng số/ngưỡng trên tập đáp án. Trung bình trong mỗi seed là macro theo người dùng; kết quả cuối là trung bình đều của ba seed.",
        "- Precision@K chia cho K, kể cả khi thiếu đề xuất. Recall@K chia cho toàn bộ bạn bị ẩn; nDCG@K dùng nhãn nhị phân và thứ hạng lý tưởng của toàn bộ đáp án.",
        "",
        "## Độ ổn định giữa các lần chia",
        "",
        "| Seed | Người được đánh giá | Bậc đầu vào = 0 | Precision@10 hiện tại | Recall@10 hiện tại | Recall@10 Adamic–Adar |",
        "| --- | ---: | ---: | ---: | ---: | ---: |",
    ]
    for run in runs:
        values = run["metrics"]["loccoc_current"]["10"]
        lines.append(
            f"| {run['seed']} | {run['evaluated_users']} | {run['evaluated_users_with_zero_train_degree']} | "
            f"{values['precision']:.2%} | {values['recall']:.2%} | {run['metrics']['adamic_adar']['10']['recall']:.2%} |"
        )
    lines += [
        "",
        (
            f"Độ lệch chuẩn mẫu giữa ba seed của Recall@10 hiện tại: {current['recall']['stddev']:.4f}. "
            "Đây là biến thiên giữa các lần chia cùng đồ thị, không phải khoảng tin cậy hay bằng chứng ý nghĩa thống kê."
        ),
        "",
        "## Ảnh hưởng của số bạn đã biết",
        "",
        "| Bậc trong đồ thị đầu vào | Số người trung bình/seed | Recall@10 hiện tại | nDCG@10 hiện tại |",
        "| --- | ---: | ---: | ---: |",
    ]
    for bucket in ("0", "1-5", "6-20", "21-100", "101+"):
        groups = [
            run["degree_strata"][bucket]
            for run in runs
            if bucket in run["degree_strata"]
        ]
        values = [group["metrics"]["loccoc_current"]["10"] for group in groups]
        lines.append(
            f"| {bucket} | {statistics.fmean(group['users'] for group in groups):.1f} | "
            f"{statistics.fmean(value['recall'] for value in values):.2%} | "
            f"{statistics.fmean(value['ndcg'] for value in values):.4f} |"
        )
    lines += [
        "",
        (
            "Người không còn bạn trong đồ thị đầu vào không nhận được đề xuất dựa trên đường kết nối. "
            "Ở người nhiều bạn, Recall@10 chịu giới hạn vì danh sách chỉ có 10 vị trí trong khi số đáp án có thể lớn; "
            "không dùng riêng Recall để kết luận chất lượng thứ hạng thấp."
        ),
        "",
        "## Giới hạn và điều kiện sử dụng",
        "",
        "- Đây là khôi phục quan hệ trên ảnh chụp đồ thị, không phải dự đoán quan hệ tương lai hay mức độ hài lòng trên LocCoc.",
        "- Quan hệ không được ghi nhận là chưa quan sát; chưa thể kết luận hai người không muốn kết bạn. Precision ở đây chỉ đếm cạnh giữ lại đã biết.",
        "- SNAP được lấy mẫu theo ego-network, không đại diện ngẫu nhiên cho mạng người dùng Việt Nam hoặc LocCoc.",
        "- Giả định tất cả nút đều active, có tên, cho phép được đề xuất; chưa đo block, privacy, pending request hay cooldown.",
        "- Docker daemon không hoạt động trong lần thực hiện này. Chưa đối chiếu trực tiếp kết quả với Cypher trên Neo4j hoặc API Gateway. Bộ đo tái hiện thuật toán bằng NumPy, được kiểm tra với bộ đếm đường đi độc lập trên đồ thị nhỏ.",
        "- Thời gian trong JSON là thời gian tính toàn bộ ranker bằng NumPy cục bộ; không phải độ trễ API/Neo4j.",
        (
            "- Trang SNAP cung cấp tải xuống và hướng dẫn trích dẫn nhưng không ghi giấy phép tái sử dụng rõ ràng. "
            "[Bản lưu Zenodo](https://zenodo.org/records/58186) ghi CC0 cho archive của bản lưu đó. "
            "Không suy rộng giấy phép này cho mọi tệp SNAP; chỉ giữ dữ liệu thô cục bộ cho benchmark, không đóng gói vào repository hoặc tạo tài khoản sản phẩm."
        ),
        "",
        (
            "Trích dẫn: J. McAuley and J. Leskovec, *Learning to Discover Social Circles in Ego Networks*, NIPS 2012; "
            "J. Leskovec and A. Krevl, *SNAP Datasets: Stanford Large Network Dataset Collection*, 2014."
        ),
        "",
        "## Tái hiện và kiểm tra",
        "",
        (
            "Xác minh trong lần thực hiện 13/12/2026: 8 kiểm tra bộ đánh giá và 29 test discovery đều đạt; "
            "Ruff và kiểm tra diff sạch. Hai lần chạy đầy đủ ba seed cho cùng phân hoạch, chỉ số và kết quả theo nhóm bậc. "
            "Đã kiểm tra SHA-256 source, số dòng CSV, tổng số người theo nhóm và cấu trúc XML của biểu đồ."
        ),
        "",
        "```powershell",
        "npm run test:evaluation:friends",
        "npm run evaluate:friends -- --download",
        "npm --prefix user-service test -- src/discovery",
        "& ai-service/.venv/Scripts/python.exe evaluation/friend_recommendation/export_report.py",
        "```",
        "",
        (
            "Lần chạy đầu tải archive; các lần sau bỏ `--download` để chạy hoàn toàn ngoại tuyến. "
            "Xem [hướng dẫn](../../evaluation/friend_recommendation/README.md) và "
            "[đặc tả](../specs/user/friend-recommendation-evaluation.md)."
        ),
        "",
        f"- [JSON kết quả tổng hợp]({PREFIX}.json): đủ ba seed, K=5/10/20, nhóm bậc, SHA-256 của dataset và source.",
        f"- [CSV kết quả tổng hợp]({PREFIX}.csv): trung bình, độ lệch chuẩn và min/max.",
        "- CSV từng người, phân hoạch cạnh và ví dụ ẩn danh nằm trong `evaluation/results/snap-facebook/` (Git ignored).",
        f"- SHA-256 archive: `{report['dataset']['file_sha256']}`; giá trị được ghi nhận từ tải HTTPS chính thức và pin trong CLI, không phải checksum có chữ ký của nhà phát hành.",
        "",
        (
            "Đề xuất tiếp theo: kiểm tra tương đương bằng Neo4j cô lập, xác minh Adamic–Adar trên một bộ dữ liệu độc lập, "
            "rồi mới cân nhắc thay thuật toán production. Chưa có bằng chứng cần tăng độ sâu đồ thị hoặc gọi Gemini cho đề xuất bạn bè."
        ),
    ]
    return "\n".join(lines) + "\n"


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--input",
        type=Path,
        default=ROOT / "evaluation/results/snap-facebook/report.json",
    )
    parser.add_argument("--output", type=Path, default=ROOT / "docs/reports")
    args = parser.parse_args()
    report = json.loads(args.input.read_text(encoding="utf-8"))
    if report["protocol"]["seeds"] != [42, 2026, 2027] or report["protocol"]["ks"] != [
        5,
        10,
        20,
    ]:
        parser.error(
            "This report template requires the documented three-seed / K=5,10,20 protocol"
        )
    args.output.mkdir(parents=True, exist_ok=True)
    (args.output / f"{PREFIX}.json").write_text(
        json.dumps(report, indent=2) + "\n", encoding="utf-8"
    )
    (args.output / f"{PREFIX}.md").write_text(markdown(report), encoding="utf-8")
    (args.output / f"{PREFIX}.svg").write_text(chart(report), encoding="utf-8")
    shutil.copyfile(args.input.parent / "summary.csv", args.output / f"{PREFIX}.csv")
    print(f"Exported aggregate-only report: {args.output / f'{PREFIX}.md'}")


if __name__ == "__main__":
    main()
