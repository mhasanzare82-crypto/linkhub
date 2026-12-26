import 'package:excel/excel.dart' as xls;
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('exported links include named columns on the default opening sheet', () {
    final workbook = xls.Excel.createExcel();
    workbook.rename('Sheet1', 'لینک‌ها');
    final sheet = workbook['لینک‌ها'];
    expect(workbook.setDefaultSheet('لینک‌ها'), isTrue);

    sheet.appendRow([
      xls.TextCellValue('لینک اصلی'),
      xls.TextCellValue('نام لینک'),
      xls.TextCellValue('لینک TradingView'),
      xls.TextCellValue('لینک Faraz'),
    ]);
    sheet.appendRow([
      xls.TextCellValue('https://example.com'),
      xls.TextCellValue('Example'),
      null,
      xls.TextCellValue('https://faraz.io'),
    ]);

    final bytes = workbook.save();
    expect(bytes, isNotNull);
    expect(bytes, isNotEmpty);

    final decoded = xls.Excel.decodeBytes(bytes!);
    expect(decoded.getDefaultSheet(), 'لینک‌ها');
    expect(decoded.tables.keys, contains('لینک‌ها'));

    final rows = decoded.tables['لینک‌ها']!.rows;
    expect(rows, hasLength(2));
    expect(rows[0].map((cell) => cell?.value?.toString()).toList(), [
      'لینک اصلی',
      'نام لینک',
      'لینک TradingView',
      'لینک Faraz',
    ]);
    expect(rows[1].map((cell) => cell?.value?.toString()).toList(), [
      'https://example.com',
      'Example',
      null,
      'https://faraz.io',
    ]);
  });
}
