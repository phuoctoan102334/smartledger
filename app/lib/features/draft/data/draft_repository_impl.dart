import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:smartledger/core/attachments/attachment_cleaner.dart';
import 'package:smartledger/core/clock.dart';
import 'package:smartledger/core/database/app_database.dart';
import 'package:smartledger/core/database/app_database.dart' as sql;
import 'package:smartledger/core/result.dart';
import 'package:smartledger/features/draft/domain/draft.dart';
import 'package:smartledger/features/draft/domain/draft_repository.dart';
import 'package:uuid/uuid.dart';

class DraftRepositoryImpl implements DraftRepository {
  DraftRepositoryImpl(
    this._db, {
    Clock? clock,
    AttachmentCleaner? cleaner,
  }) : _clock = clock ?? const SystemClock(),
       _cleaner = cleaner;

  final AppDatabase _db;
  final Clock _clock;
  final AttachmentCleaner? _cleaner;

  /// FR-DRF-04: bản nháp sống 30 ngày kể từ lúc tạo.
  static const defaultExpiry = Duration(days: 30);

  int get _nowMs => _clock.now().toUtc().millisecondsSinceEpoch;

  @override
  Future<Result<DraftView>> createFromCapture(
    List<DraftItem> items,
    String rawText,
    String pipelineVersion, {
    String? errorCode,
    DraftInputType inputType = DraftInputType.text,
    String? attachmentId,
    DateTime? expiresAt,
  }) async {
    try {
      final id = const Uuid().v7();
      final nowUtc = _clock.now().toUtc();
      final now = nowUtc.millisecondsSinceEpoch;
      // BR-03: mốc thời gian lưu dạng mili giây UTC.
      final expiryMs =
          expiresAt?.toUtc().millisecondsSinceEpoch ??
          nowUtc.add(defaultExpiry).millisecondsSinceEpoch;
      final failed = items.isEmpty || errorCode != null;
      final flags = <String>{};
      for (final item in items) {
        flags.addAll(item.flags);
      }
      await _db
          .into(_db.transactionDrafts)
          .insert(
            sql.TransactionDraftsCompanion.insert(
              id: id,
              inputType: inputType.dbValue,
              rawText: rawText,
              attachmentId: Value(attachmentId),
              extractedJson: Value(DraftItem.encodeList(items)),
              fieldConfidenceJson: Value(
                jsonEncode({
                  for (final item in items)
                    'amount': item.confidence['amount'] ?? 0.0,
                }),
              ),
              flags: Value(jsonEncode(flags.toList()..sort())),
              status: Value(
                failed ? DraftStatus.failed.dbValue : DraftStatus.ready.dbValue,
              ),
              errorCode: Value(
                errorCode ?? (items.isEmpty ? 'no_items' : null),
              ),
              pipelineVersion: Value(pipelineVersion),
              expiresAt: Value(expiryMs),
              createdAt: now,
              updatedAt: now,
            ),
          );
      await _event(id, 'extracted');
      final row =
          await (_db.transactionDrafts.select()..where((t) => t.id.equals(id)))
              .getSingle();
      return Success(_map(row));
    } catch (e) {
      return Failure(FailureCode.db, 'Không lưu được bản nháp.', e);
    }
  }

  @override
  Future<Result<List<DraftView>>> list() async {
    try {
      final rows =
          await (_db.transactionDrafts.select()
                ..orderBy([(t) => OrderingTerm.desc(t.createdAt)]))
              .get();
      return Success(rows.map(_map).toList());
    } catch (e) {
      return Failure(FailureCode.db, 'Không đọc được danh sách bản nháp.', e);
    }
  }

  @override
  Future<Result<DraftView>> byId(String id) async {
    try {
      final row =
          await (_db.transactionDrafts.select()..where((t) => t.id.equals(id)))
              .getSingleOrNull();
      if (row == null) {
        return const Failure(FailureCode.notFound, 'Không tìm thấy bản nháp.');
      }
      return Success(_map(row));
    } catch (e) {
      return Failure(FailureCode.db, 'Không đọc được bản nháp.', e);
    }
  }

  @override
  Future<Result<int>> purgeExpired({Duration maxAge = defaultExpiry}) async {
    try {
      final nowUtc = _clock.now().toUtc();
      final now = nowUtc.millisecondsSinceEpoch;
      final cutoff = nowUtc.subtract(maxAge).millisecondsSinceEpoch;
      final candidates =
          await (_db.transactionDrafts.select()..where(
                (t) => t.status.isIn([
                  DraftStatus.created.dbValue,
                  DraftStatus.ready.dbValue,
                ]),
              ))
              .get();
      final expired = [
        for (final row in candidates)
          if (row.expiresAt != null
              ? row.expiresAt! < now
              : row.createdAt < cutoff)
            row,
      ];
      if (expired.isEmpty) return const Success<int>(0);
      await _db.transaction(() async {
        for (final row in expired) {
          await (_db.transactionDrafts.update()
                ..where((t) => t.id.equals(row.id)))
              .write(
                sql.TransactionDraftsCompanion(
                  status: Value(DraftStatus.discarded.dbValue),
                  updatedAt: Value(now),
                ),
              );
          await _event(row.id, 'discarded');
        }
      });
      return Success(expired.length);
    } catch (e) {
      return Failure(FailureCode.db, 'Không dọn được bản nháp hết hạn.', e);
    }
  }

  @override
  Future<Result<void>> discard(String id) async {
    return _setStatus(id, DraftStatus.discarded, event: 'discarded');
  }

  static const keepReceiptImageAfterConfirmKey = 'receipt.keep_after_confirm';

  Future<bool> _keepReceiptImageAfterConfirm() async {
    try {
      final row = await (_db.select(_db.appSettings)
            ..where((r) => r.key.equals(keepReceiptImageAfterConfirmKey)))
          .getSingleOrNull();
      return row?.value == '1';
    } catch (_) {
      return false; // BR-13: mặc định không giữ ảnh sau khi xác nhận.
    }
  }

  @override
  Future<Result<void>> markConfirmed(String id, String transactionId) async {
    final guard = await _guardMutable(id);
    if (guard != null) return guard;
    try {
      final now = _nowMs;
      final changed =
          await (_db.transactionDrafts.update()..where((t) => t.id.equals(id)))
              .write(
                sql.TransactionDraftsCompanion(
                  status: Value(DraftStatus.confirmed.dbValue),
                  resultingTransactionId: Value(transactionId),
                  updatedAt: Value(now),
                ),
              );
      if (changed == 0) {
        return const Failure(FailureCode.notFound, 'Không tìm thấy bản nháp.');
      }
      await _event(id, 'confirmed', after: transactionId);
      // BR-13: mặc định không giữ ảnh sau khi xác nhận; tuỳ chọn giữ.
      if (!await _keepReceiptImageAfterConfirm()) {
        await _cleanAttachment(id);
      }
      return const Success(null);
    } catch (e) {
      return Failure(FailureCode.db, 'Không cập nhật được bản nháp.', e);
    }
  }

  @override
  Future<Result<void>> recordEdit(
    String draftId,
    String field,
    String? before,
    String? after,
  ) async {
    try {
      await _event(
        draftId,
        'edited_field',
        field: field,
        before: before,
        after: after,
      );
      return const Success(null);
    } catch (e) {
      return Failure(FailureCode.db, 'Không ghi được sự kiện sửa bản nháp.', e);
    }
  }

  @override
  Future<Result<void>> clearAttachment(String id) async {
    try {
      await _cleanAttachment(id);
      return const Success(null);
    } catch (_) {
      // Dọn ảnh là best-effort: lỗi xoá file không làm fail bản nháp.
      return const Success(null);
    }
  }

  Future<void> _cleanAttachment(String id) async {
    final cleaner = _cleaner;
    if (cleaner == null) return;
    final current = await byId(id);
    final attachmentId = switch (current) {
      Success(:final value) => value.attachmentId,
      _ => null,
    };
    if (attachmentId == null || attachmentId.isEmpty) return;
    await cleaner.clean(attachmentId);
    await (_db.transactionDrafts.update()..where((t) => t.id.equals(id)))
        .write(
          sql.TransactionDraftsCompanion(
            attachmentId: const Value(null),
            updatedAt: Value(_nowMs),
          ),
        );
  }

  Future<Result<void>> _setStatus(
    String id,
    DraftStatus status, {
    required String event,
  }) async {
    final guard = await _guardNotTerminal(id);
    if (guard != null) return guard;
    try {
      final now = _nowMs;
      final changed =
          await (_db.transactionDrafts.update()..where((t) => t.id.equals(id)))
              .write(
                sql.TransactionDraftsCompanion(
                  status: Value(status.dbValue),
                  updatedAt: Value(now),
                ),
              );
      if (changed == 0) {
        return const Failure(FailureCode.notFound, 'Không tìm thấy bản nháp.');
      }
      await _event(id, event);
      await _cleanAttachment(id);
      return const Success(null);
    } catch (e) {
      return Failure(FailureCode.db, 'Không cập nhật được bản nháp.', e);
    }
  }

  Future<void> _event(
    String draftId,
    String eventType, {
    String? field,
    String? before,
    String? after,
  }) async {
    await _db
        .into(_db.aiEvents)
        .insert(
          sql.AiEventsCompanion.insert(
            id: const Uuid().v7(),
            draftId: draftId,
            eventType: eventType,
            at: _nowMs,
            field: Value(field),
            before: Value(before),
            after: Value(after),
          ),
        );
  }

  Future<Result<void>?> _guardMutable(String id) async {
    final current = await byId(id);
    if (current case Failure(:final code, :final message)) {
      return Failure<void>(code, message);
    }
    final draft = (current as Success<DraftView>).value;
    if (!draft.canConfirm) {
      return const Failure<void>(
        FailureCode.validation,
        'Bản nháp đã được xác nhận hoặc đã bỏ.',
      );
    }
    return null;
  }

  /// Chặn đổi trạng thái khi bản nháp đã ở trạng thái cuối. Lỏng hơn
  /// [_guardMutable] đúng một chỗ: draft `failed` vẫn bỏ được (người dùng phải
  /// dọn được bản nháp lỗi), chỉ `confirmed`/`discarded` là bất khả xâm phạm.
  Future<Result<void>?> _guardNotTerminal(String id) async {
    final current = await byId(id);
    if (current case Failure(:final code, :final message)) {
      return Failure<void>(code, message);
    }
    final draft = (current as Success<DraftView>).value;
    if (draft.status == DraftStatus.confirmed ||
        draft.status == DraftStatus.discarded) {
      return const Failure<void>(
        FailureCode.validation,
        'Bản nháp đã được xác nhận hoặc đã bỏ.',
      );
    }
    return null;
  }

  DraftView _map(sql.TransactionDraft row) {
    final flags = <String>{};
    try {
      final decoded = jsonDecode(row.flags);
      if (decoded is List) {
        for (final flag in decoded) {
          flags.add('$flag');
        }
      }
    } catch (_) {
      // flags hỏng chỉ làm mất cảnh báo, không được làm sập màn hình.
    }
    final expiresAt = row.expiresAt;
    return DraftView(
      id: row.id,
      rawText: row.rawText,
      status: draftStatusFromDb(row.status),
      items: DraftItem.decodeList(row.extractedJson),
      pipelineVersion: row.pipelineVersion,
      errorCode: row.errorCode,
      flags: flags,
      inputType: DraftInputType.fromDb(row.inputType),
      attachmentId: row.attachmentId,
      expiresAt: expiresAt == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(expiresAt, isUtc: true),
    );
  }
}
