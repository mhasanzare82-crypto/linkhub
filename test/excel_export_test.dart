import 'package:excel/excel.dart' as xls;
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('exported links are stored on the default opening sheet', () {
    final workbook = xls.Excel.createExcel();
    workbook.rename('Sheet1', 'لینک‌ها');
    final sheet = workbook['لینک‌ها'];
    expect(workbook.setDefaultSheet('لینک‌ها'), isTrue);

    // Header row is intentionally omitted; data begins in row one.
    sheet.appendRow([
      xls.TextCellValue('https://example.com'),
      xls.TextCellValue('Example'),
      xls.TextCellValue('https://tradingview.com'),
      xls.TextCellValue('https://faraz.io'),
    ]);

    final bytes = workbook.save();
    expect(bytes, isNotNull);
    expect(bytes, isNotEmpty);

    final decoded = xls.Excel.decodeBytes(bytes!);
    expect(decoded.getDefaultSheet(), 'لینک‌ها');
    expect(decoded.tables.keys, contains('لینک‌ها'));

    final rows = decoded.tables['لینک‌ها']!.rows;
    expect(rows, hasLength(1));
    expect(rows.first.map((cell) => cell?.value?.toString()).toList(), [
      'https://example.com',
      'Example',
      'https://tradingview.com',
      'https://faraz.io',
    ]);
  });
}
