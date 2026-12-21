// Tests for the receipt reader (lib/util/receipt_parser.dart), using text
// shaped like real Spanish receipts as OCR returns it.

import 'package:budget_app/util/receipt_parser.dart';
import 'package:flutter_test/flutter_test.dart';

final today = DateTime(2026, 12, 16);

List<String> rows(String text) =>
    text.trim().split('\n').map((l) => l.trim()).toList();

void main() {
  test('typical supermarket receipt', () {
    final g = parseReceipt(
      rows('''
        SUPERMERCADO SOL S.A.
        C/ Mayor 12, 08001 Barcelona
        NIF A12345678  Tel. 931234567
        FACTURA SIMPLIFICADA 2026-123-456789
        15/12/2026 18:42  CAJA 3
        2 LECHE ENTERA      1,98
        1 PAN BARRA         0,85
        1 ACEITE OLIVA 1L   8,95
        TOTAL (€)          11,78
        TARJETA BANCARIA   11,78
        IVA 10%  BASE 10,71  CUOTA 1,07
        GRACIAS POR SU VISITA
      '''),
      today: today,
    );
    expect(g.totalCents, 1178);
    expect(g.date, DateTime(2026, 12, 15));
    expect(g.merchant, 'Supermercado Sol S.A.');
  });

  test('restaurant: subtotal, VAT and change are not the total', () {
    final g = parseReceipt(
      rows('''
        BAR LA PLAZA
        Fecha: 14-12-26 Hora: 14:05
        MENU DIA x2        27,00
        CAFE x2             3,00
        SUBTOTAL           30,00
        IVA 10%             2,73
        TOTAL A PAGAR      30,00
        ENTREGADO          50,00
        CAMBIO             20,00
      '''),
      today: today,
    );
    expect(g.totalCents, 3000);
    expect(g.date, DateTime(2026, 12, 14));
    expect(g.merchant, 'Bar La Plaza');
  });

  test('amount on the line after the keyword', () {
    expect(findTotal(rows('IMPORTE TOTAL\n1.234,56 €')), 123456);
  });

  test('no keyword: the largest amount is the total', () {
    expect(findTotal(rows('Coffee 2,50\nCake 3,20\n5,70')), 570);
  });

  test('ignores percentages, quantities and amounts without decimals', () {
    expect(amountsIn('IVA 21% 3 uds 12345 4,20'), [420]);
    expect(amountsIn('1.234,56 and 12.50'), [123456, 1250]);
    // "1 125,00" is quantity 1 and price 125,00, not 1.125,00.
    expect(amountsIn('1 125,00'), [12500]);
  });

  test('"TOTAL 3 ARTICULOS" is not the amount paid', () {
    expect(findTotal(rows('TOTAL 3 ARTICULOS\nTOTAL 7,45')), 745);
  });

  group('findDate', () {
    test('formats', () {
      expect(findDate(['16.12.2026'], today), DateTime(2026, 12, 16));
      expect(findDate(['1/2/26'], today), DateTime(2026, 2, 1));
      expect(findDate(['2026-11-30'], today), DateTime(2026, 11, 30));
    });

    test('rejects impossible, future and very old dates', () {
      expect(findDate(['31/02/2026'], today), isNull);
      expect(findDate(['20/12/2026'], today), isNull); // future
      expect(findDate(['01/01/2015'], today), isNull); // > 5 years old
      expect(findDate(['TEL 93/123/4567'], today), isNull);
    });

    test('skips a bad candidate and takes the next good one', () {
      expect(
        findDate(['Ref 99/99/99', 'Fecha 10/12/2026'], today),
        DateTime(2026, 12, 10),
      );
    });
  });

  test('merchant skips tax ids, addresses and numbers', () {
    expect(
      findMerchant(rows('12345678\nCIF B12345678\nFarmacia Centro\nC/ Sol 1')),
      'Farmacia Centro',
    );
    expect(findMerchant(rows('0001 2345\n15/12/2026')), isNull);
  });

  test('nothing readable gives an empty guess', () {
    final g = parseReceipt(['###', '...'], today: today);
    expect(g.isEmpty, isTrue);
  });

  group('groupIntoRows', () {
    test('joins columns on the same row, left to right', () {
      final r = groupIntoRows(const [
        OcrLine('11,78', top: 100, bottom: 120, left: 300),
        OcrLine('TOTAL', top: 102, bottom: 122, left: 10),
        OcrLine('SHOP', top: 10, bottom: 30, left: 10),
        OcrLine('TARJETA', top: 130, bottom: 150, left: 10),
        OcrLine('11,78', top: 131, bottom: 151, left: 300),
      ]);
      expect(r, ['SHOP', 'TOTAL 11,78', 'TARJETA 11,78']);
    });

    test('keeps separate rows apart', () {
      final r = groupIntoRows(const [
        OcrLine('A', top: 0, bottom: 20, left: 0),
        OcrLine('B', top: 25, bottom: 45, left: 0),
      ]);
      expect(r, ['A', 'B']);
    });
  });

  // Rows as OCR reads two real receipts from December 2026.
  test('Lidl: the discount line is not the total', () {
    final rows = [
      'LIDL',
      'LIDL SUPERMERCADOS S.A.U.',
      'Crta. Sta Creu de Calafell, 111',
      'NATXOS 0,85 B',
      'ESTRELLA DAMM 10,32 C',
      'Desc. -2,04',
      'Total 17,92',
      'ENTREGA 17,92',
      'VENTA MasterCard',
      '19/12/2026 17:12:15',
      'IMP.: 17,92 EUR',
      'Suma 2,32 15,60 17,92',
      'Desc. total en compra',
      '2,04EUR',
    ];
    final g = parseReceipt(rows, today: DateTime(2026, 12, 21));
    expect(g.totalCents, 1792);
    expect(g.date, DateTime(2026, 12, 19));
  });

  test('Espucarn: total with a dot and a euro sign', () {
    final rows = [
      'espucarn',
      'DATOS FISCALES CENTRO DE VENTA',
      'FECHA: 19/12/26 Hora: 17:20',
      'NACHOS ZANUY C/SAL 200G 1 1.60 1.60',
      'SUBTOTAL: 1.60',
      'TOTAL A PAGAR: ( 1) 1.60€',
      'TARJETA: 1.60',
      'BASE IMP. % IVA % REC IMP.IVA IMP.REC TOTAL',
      '1.45 10% 0% 0.15 0.00 1.60',
      'OFERTAS DEL 23/11/26 AL 03/01/27',
    ];
    final g = parseReceipt(rows, today: DateTime(2026, 12, 21));
    expect(g.totalCents, 160);
    expect(g.date, DateTime(2026, 12, 19));
  });

  test('a misread logo gives way to the company line (F17)', () {
    expect(
      findMerchant([
        'Lgdl',
        'LIDL SUPERMERCADOS S.A.U.',
        'Crta. Sta Creu de Calafell, 111',
      ]),
      'Lidl',
    );
    // A long first row is a real name, even with a company line below.
    expect(
      findMerchant(['Bar La Plaza', 'RESTAURACIO PLAZA S.L.']),
      'Bar La Plaza',
    );
    // A short first row without any company line is kept.
    expect(findMerchant(['DIA', 'C/ Mayor 12']), 'Dia');
  });
}
