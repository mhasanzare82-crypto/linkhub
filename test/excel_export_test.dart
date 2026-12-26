import 'package:excel/excel.dart' as xls;
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Excel export has no main URL column', () {
    final workbook = xls.Excel.createExcel();
    workbook.rename('Sheet1', 'لینک‌ها');
    final sheet = workbook['لینک‌ها'];
    expect(workbook.setDefaultSheet('لینک‌ها'), isTrue);

    sheet.appendRow([
      xls.TextCellValue('نام'),
      xls.TextCellValue('لینک TradingView'),
      xls.TextCellValue('لینک Faraz'),
      xls.TextCellValue('لینک Information'),
    ]);
    sheet.appendRow([
      xls.TextCellValue('Example'),
      null,
      xls.TextCellValue('https://faraz.io'),
      xls.TextCellValue('https://example.com/info'),
    ]);

    final bytes = workbook.save();
    expect(bytes, isNotNull);
    expect(bytes, isNotEmpty);

    final decoded = xls.Excel.decodeBytes(bytes!);
    expect(decoded.getDefaultSheet(), 'لینک‌ها');
    final rows = decoded.tables['لینک‌ها']!.rows;
    expect(rows, hasLength(2));
    expect(rows[0].map((cell) => cell?.value?.toString()).toList(), [
      'نام',
      'لینک TradingView',
      'لینک Faraz',
      'لینک Information',
    ]);
    expect(rows[1].map((cell) => cell?.value?.toString()).toList(), [
      'Example',
      null,
      'https://faraz.io',
      'https://example.com/info',
    ]);
  });
}
