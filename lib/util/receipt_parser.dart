// Turns the text that OCR found on a receipt into suggested values:
// total amount, date and shop name.
//
// This file is pure Dart (no Flutter, no ML Kit) so it can be tested with
// plain strings. The user always checks the result before saving: OCR makes
// mistakes, and receipts are all different, so these are suggestions only.
import 'money.dart';

/// One line of text found by OCR, with its position on the photo.
class OcrLine {
  const OcrLine(this.text, {this.top = 0, this.bottom = 0, this.left = 0});
  final String text;
  final double top;
  final double bottom;
  final double left;

  double get centerY => (top + bottom) / 2;
  double get height => bottom - top;
}

/// What we could read from the receipt. Any field may be missing.
class ReceiptGuess {
  const ReceiptGuess({this.totalCents, this.date, this.merchant});
  final int? totalCents;
  final DateTime? date;
  final String? merchant;

  bool get isEmpty => totalCents == null && date == null && merchant == null;
}

// GOAL: rebuild the rows of the receipt.
// HOW:  OCR often returns "TOTAL" and "12,50" as separate lines because they
//       sit in different columns. Lines whose vertical centres are closer
//       than half a line height are on the same row; we join them left to
//       right.
// RESULT: rows like "TOTAL 12,50" that the patterns below can match.
List<String> groupIntoRows(List<OcrLine> lines) {
  final sorted = [...lines]..sort((a, b) => a.centerY.compareTo(b.centerY));
  final rows = <List<OcrLine>>[];
  for (final line in sorted) {
    final row = rows.isEmpty ? null : rows.last;
    final tolerance = line.height <= 0 ? 0.0 : line.height / 2;
    if (row != null && (line.centerY - row.first.centerY).abs() <= tolerance) {
      row.add(line);
    } else {
      rows.add([line]);
    }
  }
  return [
    for (final row in rows)
      (row..sort((a, b) => a.left.compareTo(b.left)))
          .map((l) => l.text.trim())
          .where((t) => t.isNotEmpty)
          .join(' '),
  ].where((r) => r.isNotEmpty).toList();
}

/// Reads total, date and shop name from receipt rows (top to bottom).
ReceiptGuess parseReceipt(List<String> rows, {DateTime? today}) {
  final now = today ?? DateTime.now();
  return ReceiptGuess(
    totalCents: findTotal(rows),
    date: findDate(rows, now),
    merchant: findMerchant(rows),
  );
}

// -------------------------------------------------------------------------
// Total
// -------------------------------------------------------------------------

/// An amount with exactly two decimals: "12,50", "1.234,56", "12.50",
/// optionally with € before or after. Requiring two decimals avoids picking
/// up quantities, phone numbers or VAT percentages ("21%"). A space is not
/// accepted as a thousands separator, because "1 125,00" on a receipt is
/// usually "quantity 1, price 125,00".
final _amountRe = RegExp(
  r'(?<![\d.,])(\d{1,3}(?:\.\d{3})+|\d+)[.,](\d{2})(?![\d%])',
);

/// Words that mark the amount to pay, in Spanish, Catalan and English.
/// Order matters: the first group is the most reliable.
final _totalKeywords = [
  RegExp(
    r'\b(total\s*(a\s*pagar|eur|€|compra|venta|factura)?|importe\s*total|'
    r'a\s*pagar|total\s*a\s*pagar|import\s*total|amount\s*due|grand\s*total)\b',
    caseSensitive: false,
  ),
  RegExp(r'\b(importe|import|total|tarjeta|card)\b', caseSensitive: false),
];

/// Rows that contain "total" but are not the amount paid.
final _notTheTotal = RegExp(
  r'subtotal|sub-total|base\s*imp|iva|i\.v\.a|tax|cuota|descuento|ahorro|'
  r'cambio|entregado|efectivo\s*entregado|total\s*art|art[ií]culos|unidades|'
  // "Desc. total en compra 2,04" (Lidl): the discount, not the total.
  r'\bdesc\b|\bdto\b|descompte|estalvi',
  caseSensitive: false,
);

/// All amounts in a row, in cents, up to [maxAmountCents].
///
/// Found by fuzzing (T3): a long run of digits ("99999999999999999999,00",
/// a card or reference number) made int.parse throw and the scan fail, and
/// shorter ones gave totals the entry form refuses anyway. Both are now
/// skipped, as if they were not amounts.
List<int> amountsIn(String row) => [
  for (final m in _amountRe.allMatches(row))
    if (int.tryParse(m.group(1)!.replaceAll('.', '')) case final euros?
        when euros <= maxAmountCents ~/ 100)
      if (euros * 100 + int.parse(m.group(2)!) case final cents
          when cents <= maxAmountCents)
        cents,
];

// GOAL: find the amount actually paid.
// HOW:  1. rows with a strong keyword ("TOTAL", "IMPORTE TOTAL",
//          "A PAGAR"), skipping subtotal/VAT/change rows; if the amount is
//          on the next row (common layout), look there;
//       2. then weaker keywords ("IMPORTE", "TARJETA");
//       3. otherwise the largest amount on the receipt, which is usually the
//          total (the total is never smaller than any single line).
//       When several rows match, take the last one: totals come after items.
// RESULT: cents, or null if the receipt has no amount at all.
int? findTotal(List<String> rows) {
  for (final keyword in _totalKeywords) {
    int? found;
    for (var i = 0; i < rows.length; i++) {
      final row = rows[i];
      if (!keyword.hasMatch(row) || _notTheTotal.hasMatch(row)) continue;
      var amounts = amountsIn(row);
      if (amounts.isEmpty && i + 1 < rows.length) {
        amounts = amountsIn(rows[i + 1]);
      }
      if (amounts.isNotEmpty) found = amounts.last;
    }
    if (found != null && found > 0) return found;
  }
  final all = rows.expand(amountsIn).where((c) => c > 0);
  return all.isEmpty ? null : all.reduce((a, b) => a > b ? a : b);
}

// -------------------------------------------------------------------------
// Date
// -------------------------------------------------------------------------

/// Day-first dates as printed in Spain: 16/12/2026, 16-12-26, 16.12.2026.
final _dmyRe = RegExp(
  r'(?<!\d)(\d{1,2})[/.\-](\d{1,2})[/.\-](\d{4}|\d{2})(?!\d)',
);

/// ISO dates: 2026-12-16.
final _isoRe = RegExp(r'(?<!\d)(\d{4})-(\d{2})-(\d{2})(?!\d)');

/// The first plausible date on the receipt: a real calendar date, not in the
/// future (one day of slack for time zones) and not older than 5 years.
DateTime? findDate(List<String> rows, DateTime today) {
  final latest = DateTime(today.year, today.month, today.day + 1);
  final earliest = DateTime(today.year - 5, today.month, today.day);
  for (final row in rows) {
    final candidates = <(int, int, int)>[
      for (final m in _isoRe.allMatches(row))
        (
          int.parse(m.group(1)!),
          int.parse(m.group(2)!),
          int.parse(m.group(3)!),
        ),
      for (final m in _dmyRe.allMatches(row))
        (
          _fullYear(m.group(3)!),
          int.parse(m.group(2)!),
          int.parse(m.group(1)!),
        ),
    ];
    for (final (y, mo, d) in candidates) {
      if (mo < 1 || mo > 12 || d < 1 || d > 31) continue;
      final date = DateTime(y, mo, d);
      // DateTime(2026, 2, 31) silently becomes 3 March: reject that.
      if (date.month != mo || date.day != d) continue;
      if (date.isAfter(latest) || date.isBefore(earliest)) continue;
      return date;
    }
  }
  return null;
}

int _fullYear(String y) => y.length == 4 ? int.parse(y) : 2000 + int.parse(y);

// -------------------------------------------------------------------------
// Shop name
// -------------------------------------------------------------------------

final _notAName = RegExp(
  r'factura|ticket|tique|simplificada|c\.?i\.?f|n\.?i\.?f|nif|cif|tel[eé]?f?|'
  r'www\.|http|@|bienvenid|welcome|gracias|'
  r'fecha|hora|caja|cajero|atendido',
  caseSensitive: false,
);

/// Street words. They only mean "address" when the line also has a number
/// ("C/ Mayor 12"), so a shop called "Bar La Plaza" is still accepted.
final _addressWord = RegExp(
  r'(^|\s)(c/|calle|avda\.?|avenida|plaza|pza\.?|paseo|carrer)(\s|$)',
  caseSensitive: false,
);

/// A company's legal form at the end of its name: S.A., S.L., S.A.U....
final _legalForm = RegExp(
  r'\s+(s\.?\s?a\.?\s?u\.?|s\.?\s?l\.?\s?u\.?|s\.?\s?a\.?|s\.?\s?l\.?)\s*$',
  caseSensitive: false,
);

/// Words that describe the business, not its name ("LIDL SUPERMERCADOS").
final _businessWords = RegExp(
  r'\b(supermercados?|supermercats?|hipermercados?|distribuci[oó]n|'
  r'alimentaci[oó]n?|grupo|espa[nñ]a)\b',
  caseSensitive: false,
);

/// True for a row that can be a shop name: mostly letters, not an
/// address, tax id or greeting.
bool _looksLikeName(String text) {
  final letters = RegExp(r'[A-Za-zÀ-ÿ]').allMatches(text).length;
  if (letters < 3 || letters < text.length / 2) return false;
  if (_notAName.hasMatch(text)) return false;
  if (_addressWord.hasMatch(text) && RegExp(r'\d').hasMatch(text)) {
    return false;
  }
  return true;
}

// GOAL: the shop's name, from the top of the receipt.
// HOW:  the first row that looks like a name, within the first 5 rows.
//       Exception (feedback F17): a printed logo often comes first and OCR
//       reads it badly ("Lgdl" for the Lidl logo). When that first row is
//       one short word and a company line with a legal form follows
//       ("LIDL SUPERMERCADOS S.A.U."), the company line is more reliable:
//       we take it without the legal form and without words like
//       "supermercados", giving "Lidl".
// RESULT: a short, title-cased name, or null.
String? findMerchant(List<String> rows) {
  final top = [
    for (final r in rows.take(5))
      if (_looksLikeName(r.trim())) r.trim().replaceAll(RegExp(r'\s+'), ' '),
  ];
  if (top.isEmpty) return null;
  var name = top.first;
  final logoLike = !name.contains(' ') && name.length <= 5;
  if (logoLike) {
    for (final row in top.skip(1)) {
      if (!_legalForm.hasMatch(row)) continue;
      final core = row
          .replaceAll(_legalForm, '')
          .replaceAll(_businessWords, '')
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim();
      name = core.length >= 2 ? core : row;
      break;
    }
  }
  if (name.length > 40) name = name.substring(0, 40);
  return _titleCase(name);
}

/// "MERCADONA S.A." -> "Mercadona S.A." (receipts shout in capitals).
String _titleCase(String s) {
  if (s != s.toUpperCase()) return s;
  return s
      .split(' ')
      .map(
        (w) => w.length <= 1 || w.contains('.')
            ? w
            : w[0] + w.substring(1).toLowerCase(),
      )
      .join(' ');
}
