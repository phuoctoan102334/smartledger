// Ảnh nguồn của bản nháp — bản ghi cục bộ, không đồng bộ (BR-13).
// `ocrText` chỉ là văn bản đã gửi cho dịch vụ AI; ảnh gốc không rời máy.

import 'package:smartledger/core/database/app_database.dart' as sql;

class Attachment {
  const Attachment({
    required this.id,
    required this.localPath,
    required this.mime,
    required this.size,
    required this.sha256,
    this.ocrText,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String localPath;
  final String mime;
  final int size;
  final String sha256;
  final String? ocrText;
  final DateTime createdAt;
  final DateTime updatedAt;

  factory Attachment.fromRow(sql.Attachment row) => Attachment(
    id: row.id,
    localPath: row.localPath,
    mime: row.mime,
    size: row.size,
    sha256: row.sha256,
    ocrText: row.ocrText,
    createdAt: DateTime.fromMillisecondsSinceEpoch(row.createdAt, isUtc: true),
    updatedAt: DateTime.fromMillisecondsSinceEpoch(row.updatedAt, isUtc: true),
  );
}
