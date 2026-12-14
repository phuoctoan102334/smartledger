import 'transaction.dart';

/// FR-TXN-08: định dạng CSV trao đổi giao dịch — Dart thuần, không Flutter,
/// không Drift (§6.4 luật 1). Tiền luôn là chuỗi số nguyên đồng (BR-02).
const String transactionCsvHeader =
    'id,occurredAt,type,amount,walletId,categoryId,transferWalletId,merchant,note';

class CsvTransactionRow {
  const CsvTransactionRow({
    required this.walletId,
    required this.type,
    required this.amount,
    required this.occurredAt,
    this.categoryId,
    this.transferWalletId,
    this.merchant,
    this.note,
  });

  final String walletId;
  final TxnType type;
  final int amount;
  final DateTime occurredAt;
  final String? categoryId;
  final String? transferWalletId;
  final String? merchant;
  final String? note;
}

/// Kết quả nhập CSV — số dòng thực sự ghi và các dòng bị bỏ qua kèm lý do.
class CsvImportReport {
  const CsvImportReport(this.imported, this.errors);

  final int imported;
  final List<String> errors;
}

class CsvParseResult {
  const CsvParseResult(this.rows, this.errors);

  final List<CsvTransactionRow> rows;
  final List<String> errors;
}

String _escape(String value) =>
    value.contains(RegExp(r'[,"\n\r]'))
        ? '"${value.replaceAll('"', '""')}"'
        : value;

/// Xuất danh sách giao dịch thành CSV. Cột `id` chỉ để đối chiếu; khi nhập
/// lại app sinh UUID mới (tránh trùng với dữ liệu đang có).
String exportTransactionsCsv(List<Transaction> transactions) {
  final buffer = StringBuffer(transactionCsvHeader);
  for (final tx in transactions) {
    buffer
      ..write('\n')
      ..write(_escape(tx.id))
      ..write(',')
      ..write(_escape(tx.occurredAt.toUtc().toIso8601String()))
      ..write(',')
      ..write(tx.type.dbValue)
      ..write(',')
      ..write(tx.amount.toString())
      ..write(',')
      ..write(_escape(tx.walletId))
      ..write(',')
      ..write(_escape(tx.categoryId ?? ''))
      ..write(',')
      ..write(_escape(tx.transferWalletId ?? ''))
      ..write(',')
      ..write(_escape(tx.merchant ?? ''))
      ..write(',')
      ..write(_escape(tx.note ?? ''));
  }
  return buffer.toString();
}

/// Bộ tách CSV nhỏ: hỗ trợ nháy kép, dấu phẩy/xuống dòng trong ngoặc kép,
/// CRLF. Không thêm dependency (anti-pattern mới cho việc đơn giản).
List<List<String>> _splitCsv(String text) {
  final rows = <List<String>>[];
  var row = <String>[];
  final field = StringBuffer();
  var inQuotes = false;

  void endRow() {
    row.add(field.toString());
    if (row.any((cell) => cell.isNotEmpty)) rows.add(row);
    row = <String>[];
    field.clear();
  }

  for (var i = 0; i < text.length; i++) {
    final char = text[i];
    if (inQuotes) {
      if (char == '"') {
        if (i + 1 < text.length && text[i + 1] == '"') {
          field.write('"');
          i++;
        } else {
          inQuotes = false;
        }
      } else {
        field.write(char);
      }
      continue;
    }
    if (char == '"' && field.isEmpty) {
      inQuotes = true;
    } else if (char == ',') {
      row.add(field.toString());
      field.clear();
    } else if (char == '\r' || char == '\n') {
      if (char == '\r' && i + 1 < text.length && text[i + 1] == '\n') i++;
      endRow();
    } else {
      field.write(char);
    }
  }
  if (row.isNotEmpty || field.isNotEmpty) endRow();
  return rows;
}

/// Đọc CSV. Mỗi dòng lỗi được trả kèm số dòng để UI hiển thị; một dòng hỏng
/// không làm hỏng các dòng khác. Không ghi vào CSDL — repository quyết định.
CsvParseResult parseTransactionsCsv(String text) {
  final rows = _splitCsv(text.replaceFirst('\uFEFF', '').trimLeft());
  if (rows.isEmpty) {
    return const CsvParseResult(<CsvTransactionRow>[], <String>[
      'CSV thiếu dòng tiêu đề.',
    ]);
  }
  final header = rows.first;
  final expected = transactionCsvHeader.split(',');
  if (header.length != expected.length) {
    return CsvParseResult(
      const <CsvTransactionRow>[],
      <String>['Tiêu đề CSV không đúng: cần $transactionCsvHeader.'],
    );
  }
  for (var i = 0; i < expected.length; i++) {
    if (header[i].trim() != expected[i]) {
      return CsvParseResult(
        const <CsvTransactionRow>[],
        <String>['Tiêu đề CSV không đúng: cần $transactionCsvHeader.'],
      );
    }
  }

  final parsed = <CsvTransactionRow>[];
  final errors = <String>[];
  for (var index = 1; index < rows.length; index++) {
    final cells = rows[index];
    final line = index + 1;
    if (cells.length != expected.length) {
      errors.add('Dòng $line: thiếu hoặc thừa cột.');
      continue;
    }
    final amountRaw = cells[3].trim();
    if (amountRaw.contains(RegExp(r'[.,]')) ||
        int.tryParse(amountRaw) == null ||
        int.parse(amountRaw) <= 0) {
      errors.add(
        'Dòng $line: số tiền "$amountRaw" không phải số nguyên đồng (BR-02).',
      );
      continue;
    }
    final occurredAt = DateTime.tryParse(cells[1].trim());
    if (occurredAt == null) {
      errors.add('Dòng $line: ngày "${cells[1]}" không hợp lệ.');
      continue;
    }
    TxnType? type;
    for (final candidate in TxnType.values) {
      if (candidate.dbValue == cells[2].trim()) type = candidate;
    }
    if (type == null) {
      errors.add('Dòng $line: loại giao dịch "${cells[2]}" không hợp lệ.');
      continue;
    }
    final walletId = cells[4].trim();
    if (walletId.isEmpty) {
      errors.add('Dòng $line: thiếu ví.');
      continue;
    }
    String? optional(String value) => value.trim().isEmpty ? null : value.trim();
    parsed.add(
      CsvTransactionRow(
        walletId: walletId,
        type: type,
        amount: int.parse(amountRaw),
        occurredAt: occurredAt.toUtc(),
        categoryId: optional(cells[5]),
        transferWalletId: optional(cells[6]),
        merchant: optional(cells[7]),
        note: optional(cells[8]),
      ),
    );
  }
  return CsvParseResult(parsed, errors);
}
