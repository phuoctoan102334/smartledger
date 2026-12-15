import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:drift/drift.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:smartledger/core/attachments/attachment.dart';
import 'package:smartledger/core/attachments/attachment_repository.dart';
import 'package:smartledger/core/clock.dart';
import 'package:smartledger/core/database/app_database.dart' hide Attachment;
import 'package:smartledger/core/result.dart';
import 'package:uuid/uuid.dart';

/// Lưu ảnh nguồn trong documents/captures; DB chỉ giữ đường dẫn + hash.
/// Inject [documents] để test dùng thư mục tạm, không đụng máy thật.
class AttachmentRepositoryImpl implements AttachmentRepository {
  AttachmentRepositoryImpl(
    this._db,
    this._clock, {
    Future<Directory> Function()? documents,
  }) : _documents = documents ?? getApplicationDocumentsDirectory;

  final AppDatabase _db;
  final Clock _clock;
  final Future<Directory> Function() _documents;

  Future<Directory> _captureDir() async {
    final dir = await _documents();
    final captures = Directory(p.join(dir.path, 'captures'));
    await captures.create(recursive: true);
    return captures;
  }

  @override
  Future<Result<Attachment>> save({
    required List<int> bytes,
    required String mime,
    String? filename,
    String? ocrText,
  }) async {
    final id = const Uuid().v7();
    final now = _clock.now().toUtc().millisecondsSinceEpoch;
    File? file;
    try {
      final captures = await _captureDir();
      file = File(p.join(captures.path, '$id.jpg'));
      await file.writeAsBytes(bytes, flush: true);
      await _db
          .into(_db.attachments)
          .insert(
            AttachmentsCompanion.insert(
              id: id,
              localPath: file.path,
              mime: mime,
              size: bytes.length,
              sha256: sha256.convert(bytes).toString(),
              createdAt: now,
              updatedAt: now,
              ocrText: Value(ocrText),
            ),
          );
      return Success(
        Attachment(
          id: id,
          localPath: file.path,
          mime: mime,
          size: bytes.length,
          sha256: sha256.convert(bytes).toString(),
          ocrText: ocrText,
          createdAt: DateTime.fromMillisecondsSinceEpoch(now, isUtc: true),
          updatedAt: DateTime.fromMillisecondsSinceEpoch(now, isUtc: true),
        ),
      );
    } catch (e) {
      // File đã ghi mà insert hỏng → xoá best-effort, không để ảnh mồ côi.
      await _deleteFile(file);
      return Failure(
        FailureCode.db,
        'Không lưu được ảnh nguồn.',
        e,
      );
    }
  }

  @override
  Future<Result<Attachment?>> byId(String id) async {
    try {
      final row =
          await (_db.attachments.select()..where((t) => t.id.equals(id)))
              .getSingleOrNull();
      return Success(row == null ? null : Attachment.fromRow(row));
    } catch (e) {
      return Failure(FailureCode.db, 'Không đọc được ảnh nguồn.', e);
    }
  }

  @override
  Future<Result<void>> updateOcrText(String id, String text) async {
    try {
      await (_db.attachments.update()..where((t) => t.id.equals(id))).write(
        AttachmentsCompanion(
          ocrText: Value(text),
          updatedAt: Value(_clock.now().toUtc().millisecondsSinceEpoch),
        ),
      );
      return const Success(null);
    } catch (e) {
      return Failure(FailureCode.db, 'Không lưu được văn bản OCR.', e);
    }
  }

  @override
  Future<Result<void>> delete(String id) async {
    try {
      final found = await byId(id);
      if (found case Success(value: final attachment)) {
        if (attachment != null) await _deleteFile(File(attachment.localPath));
      }
      await (_db.attachments.delete()..where((t) => t.id.equals(id))).go();
      return const Success(null);
    } catch (e) {
      return Failure(FailureCode.db, 'Không xoá được ảnh nguồn.', e);
    }
  }

  @override
  Future<Result<int>> cleanupOrphans({
    Duration maxAge = const Duration(days: 30),
  }) async {
    try {
      final cutoff =
          _clock.now().toUtc().subtract(maxAge).millisecondsSinceEpoch;
      final old =
          await (_db.attachments.select()
                ..where((t) => t.createdAt.isSmallerThanValue(cutoff)))
              .get();
      var removed = 0;
      for (final row in old) {
        // I10: ảnh còn gắn ở BẢN NHÁP hoặc GIAO DỊCH đều không được xoá —
        // thiếu nhánh transactions sẽ xoá nhầm ảnh mà giao dịch còn tham chiếu.
        final referencedDraft =
            await (_db.transactionDrafts.select()
                  ..where((t) => t.attachmentId.equals(row.id))
                  ..limit(1))
                .get();
        final referencedTxn =
            await (_db.transactions.select()
                  ..where((t) => t.attachmentId.equals(row.id))
                  ..limit(1))
                .get();
        if (referencedDraft.isEmpty && referencedTxn.isEmpty) {
          final result = await delete(row.id);
          if (result is Success) removed++;
        }
      }
      return Success(removed);
    } catch (e) {
      return Failure(FailureCode.db, 'Không dọn được ảnh mồ côi.', e);
    }
  }

  Future<void> _deleteFile(File? file) async {
    if (file == null) return;
    try {
      if (await file.exists()) await file.delete();
    } catch (_) {
      // Best-effort — BR-13: lỗi xoá file không làm fail giao dịch đã xác nhận.
    }
  }
}
