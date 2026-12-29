# Đánh giá tìm kiếm ảnh

Báo cáo và kết quả benchmark được lưu trong [thư mục kết quả cục bộ](../../docs/reports/README.md).

## Đối chứng xếp hạng theo vật thể trên COCO val2017

Dùng Python của AI service, Java 21+, Maven, Docker, Redis và bản build Nest Gateway. [Ảnh và chú thích COCO](https://docs.ultralytics.com/datasets/detect/coco/) được đọc từ các nguồn công khai có trong script. Tải dữ liệu và thu tín hiệu một lần. Lệnh thu cần cấu hình Gemini, dùng hạn mức LocCoc riêng cho tiến trình, ghi nhận trên bộ đếm chung Redis. Mức ngày là 610, gồm tối đa 210 lượt mô tả. Dự kiến 464 lượt cho 160 ảnh và 72 câu khi không có lỗi hoặc cache hit. Có thể chạy tiếp từ kết quả đã lưu sau khi bị ngắt.

```powershell
curl.exe -fL https://github.com/ultralytics/assets/releases/download/v0.0.0/coco2017labels.zip -o logs/coco2017labels.zip
ai-service/.venv/Scripts/python.exe evaluation/image_search/val2017.py
ai-service/.venv/Scripts/python.exe evaluation/image_search/collect_val2017.py
```

Phát lại trong môi trường Docker tạm. Khi có JAR gốc trước nâng cấp, đặt `MOMENT_BASELINE_JAR` thành đường dẫn tuyệt đối tới JAR đó. Nếu bỏ trống, bản đối chứng chạy JAR mới với `SEARCH_OBJECT_RERANK_ENABLED=false`. Có thể truyền `MOMENT_PILOT_JAR` và `MOMENT_POST_CLASSES` khi Maven đóng gói tại thư mục khác. Lượt cuối mô phỏng 50% độ phủ mô tả bằng cách chỉ giữ các ảnh ở chỉ số chẵn tính từ 0 trong bảng mô tả tạm.

```powershell
mvn -B -f post-service/pom.xml package
node scripts/verify-moments.mjs --val2017
ai-service/.venv/Scripts/python.exe evaluation/image_search/grade_val2017.py
```

Kết quả từng câu và khoảng tin cậy nằm trong `docs/reports/2026-12-15-coco-val2017.json`. Ảnh, vector và dữ liệu Gateway phát lại nằm trong `logs/coco-val2017`. Mỗi cấu hình chạy bốn lượt, chấm chất lượng một lần. Kiểm tra toàn bộ top 50 gốc với cosine, thứ tự lặp và tập ID trước/sau.

## COCO128 và truy vấn tự nhiên ngày 15/12/2026

`docs/reports/2026-12-15-coco-search.md` · [Câu hỏi và các lớp cần khớp](coco_queries.tsv). Chạy từ thư mục gốc với các phụ thuộc CLIP bên dưới. Cần hai mô hình ONNX, tokenizer và cấu hình ảnh. Dùng bản COCO128 đã kiểm SHA-256 trong `coco_data.py`. Mã đọc trực tiếp tệp zip.

```powershell
curl.exe -fL https://github.com/ultralytics/assets/releases/download/v0.0.0/coco128.zip -o logs/coco128-loccoc.zip
$env:PYTHONPATH = 'logs\moment-eval-deps'
python -m unittest discover -s evaluation/image_search -p 'test_*.py'
python evaluation/image_search/coco_eval.py
```

Để chạy bài thử Gemini, dùng Python của AI service với Redis và cấu hình dự án. Lần đầu thu đủ dữ liệu dùng tối đa 70 lượt Gemini khi mọi yêu cầu hoàn thành ngay. Script ghi theo từng lượt thành công ở `logs/coco-gemini` và dùng lại các mục đã lưu khi chạy tiếp. Nếu thay mô hình hay bộ câu hỏi, lưu riêng thư mục này trước khi thu bộ mới. Phần phát lại dùng Docker, JAR Spring Boot của Post và bản build Nest Gateway. Có thể đặt `MOMENT_PILOT_JAR` thành đường dẫn tuyệt đối tới JAR khác. Lệnh cuối cần NumPy.

```powershell
Remove-Item Env:PYTHONPATH -ErrorAction SilentlyContinue
ai-service/.venv/Scripts/python.exe evaluation/image_search/collect_coco.py
mvn -B -f post-service/pom.xml -DskipTests package
node scripts/verify-moments.mjs --coco
ai-service/.venv/Scripts/python.exe evaluation/image_search/coco_eval.py --gemini
```

Khi đã có đủ tín hiệu và `gateway.json`, chỉ cần chạy lệnh chấm điểm cuối. Kết quả ghi vào `docs/reports/2026-12-15-coco-*.json`. Bảng câu hỏi ghi sẵn ý định tiếng Anh cho đối chứng. Các nhánh `lookup`, `accents` và hai thử nghiệm dùng nhãn dự đoán đọc câu tiếng Việt qua `coco_concepts.py`.

## Các phép đo ngày 14/12/2026

Đọc `docs/reports/2026-12-14-smart-image-search.md` để xem kết quả, cấu hình và giới hạn suy rộng. Các tệp JSON cùng báo cáo chứa câu truy vấn, đáp án, chỉ số từng câu và số đo Gateway. Ảnh và vector đầu vào nằm trong `logs/`.

## Chạy bộ đánh giá cục bộ

Dùng Python có `numpy`, `Pillow`, `onnxruntime`, `pyarrow` và `tokenizers`. Máy thử dùng ONNX Runtime 1.32.0, PyArrow 26.0.1, NumPy 2.5.5 và tokenizers 0.23.3. Tải parquet test vào `logs/cifar100-test.parquet`. Tải `tokenizer.json`, `preprocessor_config.json`, `onnx/text_model_quantized.onnx` và `onnx/vision_model_quantized.onnx` vào `logs/clip-eval/` theo tên tệp cuối. Script kiểm SHA-256 của parquet và hai mô hình ONNX trước khi chạy. [Parquet CIFAR-100](https://huggingface.co/datasets/uoft-cs/cifar100/blob/main/cifar100/test-00000-of-00001.parquet) · [CLIP revision 6b7c523](https://huggingface.co/Xenova/clip-vit-base-patch32/tree/6b7c523703ae26e39be4b03774966f8571c7f523)

```powershell
python -m unittest discover -s evaluation/image_search -p 'test_metrics.py'
python evaluation/image_search/encode.py
python evaluation/image_search/encode.py --replicate
python evaluation/image_search/evaluate.py
```

## Chạy phép thử Gemini qua Gateway

Script của dự án chuẩn bị 20 ảnh Unsplash và manifest có checksum. Lần thu tín hiệu Gemini dùng cấu hình AI cục bộ và ngân sách Redis đã thiết lập. Nếu đã có đủ tệp JSON của lần thu, các collector tái dùng kết quả. Dùng JAR Post service và bản build Nest Gateway từ cùng phiên bản mã. Có thể truyền đường dẫn JAR qua `MOMENT_PILOT_JAR`.

```powershell
node scripts/prepare-moment-evaluation.mjs
ai-service/.venv/Scripts/python.exe ai-service/scripts/collect_search_pilot.py
ai-service/.venv/Scripts/python.exe ai-service/scripts/collect_search_pilot.py --embeddings
ai-service/.venv/Scripts/python.exe ai-service/scripts/collect_search_queries.py
node scripts/verify-moments.mjs --pilot
ai-service/.venv/Scripts/python.exe evaluation/image_search/pilot.py
ai-service/.venv/Scripts/python.exe ai-service/scripts/collect_search_queries.py --challenge
node scripts/verify-moments.mjs --challenge
ai-service/.venv/Scripts/python.exe evaluation/image_search/pilot.py
```

Mỗi lần chạy Gateway dựng các dịch vụ phụ trợ thử nghiệm. Cấu hình kiểm định lấy trọng số và ngưỡng đã chốt trong JSON của pilot. Khi chạy lại toàn bộ với cấu hình mới, chuyển các JSON báo cáo cũ sang thư mục lưu trữ để pilot không đọc nhầm kết quả kiểm định trước.
