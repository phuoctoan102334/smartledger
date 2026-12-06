import 'dart:convert';
import 'dart:io';

import 'package:smartledger/core/clock.dart';
import 'package:smartledger/features/capture/domain/text_parser.dart';
import 'package:smartledger/features/transaction/domain/transaction.dart';

final DateTime _referenceDate = DateTime(2026, 12, 4, 9, 30);

class ScoreSample {
  const ScoreSample({
    required this.id,
    required this.input,
    required this.type,
    required this.amount,
    required this.date,
    required this.items,
    required this.flags,
  });

  final String id;
  final String input;
  final String? type;
  final int? amount;
  final String? date;
  final List<int>? items;
  final List<String> flags;
}

List<ScoreSample> _loadSamples(String path) {
  final file = File(path);
  final lines = file.readAsLinesSync();
  return [
    for (final line in lines)
      if (line.trim().isNotEmpty)
        ScoreSample(
          id: jsonDecode(line)['id'] as String,
          input: jsonDecode(line)['input'] as String,
          type: jsonDecode(line)['type'] as String?,
          amount: jsonDecode(line)['amount'] as int?,
          date: jsonDecode(line)['date'] as String?,
          items: (jsonDecode(line)['items'] as List?)
              ?.map((e) => (e as num).toInt())
              .toList(),
          flags: [
            for (final f
                in (jsonDecode(line)['flags'] as List? ?? const <dynamic>[]))
              if (f is String) f,
          ],
        ),
  ];
}

bool _dateEquals(DateTime a, String? iso) {
  if (iso == null) return true;
  final expected = DateTime(
    int.parse(iso.substring(0, 4)),
    int.parse(iso.substring(5, 7)),
    int.parse(iso.substring(8, 10)),
  );
  return a.year == expected.year &&
      a.month == expected.month &&
      a.day == expected.day;
}

String _typeName(TxnType type) => switch (type) {
  TxnType.expense => 'chi',
  TxnType.income => 'thu',
  TxnType.transfer => 'transfer',
};

String _flagName(CaptureFlag flag) =>
    flag.name.substring(0, 1).toLowerCase() + flag.name.substring(1);

bool amountOkFor(ScoreSample s, List<int> got) {
  final expected = s.items ?? (s.amount == null ? <int>[] : [s.amount!]);
  return got.length == expected.length &&
      got.every((v) => expected.contains(v));
}

bool dateOkFor(ScoreSample s, List<ParsedItem> items) =>
    items.every((i) => _dateEquals(i.date, s.date));

Future<void> main(List<String> args) async {
  final devPath = args.isNotEmpty ? args[0] : '../eval/text/dev.jsonl';
  final testPath = args.length > 1 ? args[1] : '../eval/text/test.jsonl';

  final dev = _loadSamples(devPath);
  final test = _loadSamples(testPath);

  var amountHits = 0;
  var amountTotal = 0;
  var dateHits = 0;
  var dateTotal = 0;
  var typeHits = 0;
  var typeTotal = 0;
  var flagsHits = 0;
  var flagsTotal = 0;
  var amountMissId = '';

  for (final s in dev) {
    final parsed = TextParser(
      clock: _FixedClock(_referenceDate),
    ).parse(s.input);
    final expected = s.items ?? (s.amount == null ? <int>[] : [s.amount!]);
    final got = [
      for (final i in parsed.items)
        if (i.amount != null) i.amount!,
    ];
    final amountOk = amountOkFor(s, got);
    if (expected.isNotEmpty) {
      amountHits += amountOk ? 1 : 0;
      amountTotal += 1;
    }
    if (expected.isNotEmpty && !amountOk) amountMissId = s.id;

    final dateOk = dateOkFor(s, parsed.items);
    if (s.date != null) {
      dateHits += dateOk ? 1 : 0;
      dateTotal += 1;
    }

    if (s.type != null) {
      final parsedType = parsed.items.isEmpty
          ? TxnType.expense
          : parsed.items.first.type;
      final typeOk = _typeName(parsedType) == (s.type == 'thu' ? 'thu' : 'chi');
      typeHits += typeOk ? 1 : 0;
      typeTotal += 1;
    }

    final parsedFlags = parsed.items.isEmpty
        ? <CaptureFlag>{}
        : parsed.items.first.flags;
    final flagsOk = s.flags.every(
      (f) => parsedFlags.any((p) => _flagName(p) == f),
    );
    flagsHits += flagsOk ? 1 : 0;
    flagsTotal += 1;
  }

  final amountExact = amountTotal == 0 ? 1.0 : amountHits / amountTotal;
  final dateExact = dateTotal == 0 ? 1.0 : dateHits / dateTotal;
  final typeAcc = typeTotal == 0 ? 1.0 : typeHits / typeTotal;
  final flagsMatch = flagsTotal == 0 ? 1.0 : flagsHits / flagsTotal;

  var testAmountHits = 0;
  var testAmountTotal = 0;
  for (final s in test) {
    final parsed = TextParser(
      clock: _FixedClock(_referenceDate),
    ).parse(s.input);
    final expected = s.items ?? (s.amount == null ? <int>[] : [s.amount!]);
    final got = [
      for (final i in parsed.items)
        if (i.amount != null) i.amount!,
    ];
    final amountOk =
        got.length == expected.length && got.every((v) => expected.contains(v));
    if (expected.isNotEmpty) {
      testAmountHits += amountOk ? 1 : 0;
      testAmountTotal += 1;
    }
  }
  final testAmountExact = testAmountTotal == 0
      ? 1.0
      : testAmountHits / testAmountTotal;

  // ignore: avoid_print
  print(
    'amount_exact dev: ${(amountExact * 100).toStringAsFixed(2)}% ($amountHits/$amountTotal) miss=$amountMissId',
  );
  // ignore: avoid_print
  print(
    'date_exact dev: ${(dateExact * 100).toStringAsFixed(2)}% ($dateHits/$dateTotal)',
  );
  // ignore: avoid_print
  print(
    'type_acc dev: ${(typeAcc * 100).toStringAsFixed(2)}% ($typeHits/$typeTotal)',
  );
  // ignore: avoid_print
  print(
    'flags_match dev: ${(flagsMatch * 100).toStringAsFixed(2)}% ($flagsHits/$flagsTotal)',
  );
  // ignore: avoid_print
  print(
    'amount_exact test: ${(testAmountExact * 100).toStringAsFixed(2)}% ($testAmountHits/$testAmountTotal)',
  );

  if (amountExact < 0.95 || dateExact < 0.95) {
    // ignore: avoid_print
    print('DEV GATE FAILED');
    exitCode = 2;
  }
}

class _FixedClock implements Clock {
  _FixedClock(this._fixed);
  final DateTime _fixed;
  @override
  DateTime now() => _fixed;
}
