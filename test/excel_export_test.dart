import 'package:excel_community/excel_community.dart' as xls;
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('company Excel uses the five required columns and preserves blanks', () {
    final workbook = xls.Excel.createExcel();
    workbook.rename('Sheet1', 'شرکت‌ها');
    final sheet = workbook['شرکت‌ها'];
    expect(workbook.setDefaultSheet('شرکت‌ها'), isTrue);
    sheet.appendRow([
      xls.TextCellValue('نام شرکت'),
      xls.TextCellValue('نماد'),
      xls.TextCellValue('لینک LBank'),
      xls.TextCellValue('لینک TradingView'),
      xls.TextCellValue('لینک Faraz'),
    ]);
    sheet.appendRow([
      xls.TextCellValue('Bitcoin'),
      xls.TextCellValue('BTC'),
      xls.TextCellValue('https://www.lbank.com'),
      null,
      xls.TextCellValue('https://faraz.io'),
    ]);
    final bytes = workbook.save();
    expect(bytes, isNotNull);
    final decoded = xls.Excel.decodeBytes(bytes!);
    final rows = decoded.tables['شرکت‌ها']!.rows;
    String? cellText(xls.Data? cell) {
      final value = cell?.value;
      if (value is xls.TextCellValue) return value.value.toPlainText();
      return value?.toString();
    }
    expect(rows, hasLength(2));
    expect(rows[0].map((cell) => cellText(cell)).toList(), [
      'نام شرکت', 'نماد', 'لینک LBank', 'لینک TradingView', 'لینک Faraz',
    ]);
    expect(rows[1].map((cell) => cell?.value?.toString()).toList(), [
      'Bitcoin', 'BTC', 'https://www.lbank.com', null, 'https://faraz.io',
    ]);
  });
}
