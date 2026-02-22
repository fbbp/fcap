# Architecture Constraints

## Package 境界

- FastCapCore は純ドメイン層（キャプチャ・OCR・ディスカバリ）
- I/O・シリアライズを FastCapCore に追加しない — 出力形式は fcapLib (NDJSONWriter) の責務
