import 'package:excel_community/excel_community.dart' as xls;
import 'package:flutter_test/flutter_test.dart';
import 'package:linkhub/models/saved_link.dart';
import 'package:linkhub/services/excel_import_service.dart';

List<int> _workbookBytes({
  required List<String> headers,
  required List<List<String>> rows,
  Map<String, String> hyperlinks = const {},
}) {
  final workbook = xls.Excel.createExcel();
  workbook.rename('Sheet1', 'Stocks LBank');
  final sheet = workbook['Stocks LBank'];
  sheet.appendRow(headers.map(xls.TextCellValue.new).toList());
  for (final values in rows) {
    sheet.appendRow(values.map(xls.TextCellValue.new).toList());
  }
  for (final entry in hyperlinks.entries) {
    sheet.setHyperlink(
      xls.CellIndex.indexByString(entry.key),
      xls.Hyperlink.url(entry.value),
      styled: false,
    );
  }
  return workbook.encode()!;
}

void main() {
  group('ExcelImportService', () {
    test('imports a four-column sheet and reads the real TradingView hyperlink', () {
      final bytes = _workbookBytes(
        headers: ['نام شرکت', 'نماد', 'لینک البانک', 'لینک تریدینگ ویو'],
        rows: [
          [
            'Apple Inc.',
            'AAPL',
            'https://www.lbank.com/futures/aaplusdt',
            'NASDAQ:AAPL',
          ],
        ],
        hyperlinks: {
          'C2': 'https://www.lbank.com/futures/aaplusdt',
          'D2': 'https://www.tradingview.com/chart/?symbol=NASDAQ:AAPL&utm_source=chatgpt.com',
        },
      );

      final result = ExcelImportService().importBytes(
        bytes,
        existingLinks: const [],
      );

      expect(result.addedCount, 1);
      expect(result.updatedCount, 0);
      expect(result.invalidRowCount, 0);
      expect(result.linksToUpsert, hasLength(1));
      expect(result.linksToUpsert.single.symbol, 'AAPL');
      expect(
        result.linksToUpsert.single.tradingView,
        'https://www.tradingview.com/chart/?symbol=NASDAQ:AAPL&utm_source=chatgpt.com',
      );
      expect(result.linksToUpsert.single.lbankUrl, 'https://www.lbank.com/futures/aaplusdt');
      expect(result.linksToUpsert.single.faraz, isEmpty);
    });

    test('maps input template ticker from نام لینک and company name from نماد', () {
      final bytes = _workbookBytes(
        headers: ['نام لینک', 'نماد', 'لینک البانک'],
        rows: [
          ['AAPL', 'Apple Inc.', 'https://www.lbank.com/futures/aaplusdt'],
        ],
      );

      final result = ExcelImportService().importBytes(
        bytes,
        existingLinks: const [],
      );

      expect(result.addedCount, 1);
      expect(result.invalidRowCount, 0);
      expect(result.linksToUpsert.single.symbol, 'AAPL');
      expect(result.linksToUpsert.single.name, 'Apple Inc.');
      expect(result.linksToUpsert.single.lbankUrl, 'https://www.lbank.com/futures/aaplusdt');
    });

    test('maps reordered headers and preserves existing values for blank cells', () {
      final existing = SavedLink(
        id: 'existing-aapl',
        name: 'Apple',
        symbol: 'AAPL',
        lbankUrl: 'https://www.lbank.com/old',
        faraz: 'https://faraz.io/old',
      );
      final bytes = _workbookBytes(
        headers: ['Symbol', 'TradingView URL', 'Company Name', 'LBank URL'],
        rows: [
          ['AAPL', 'NASDAQ:AAPL', 'Apple Inc.', ''],
        ],
        hyperlinks: {
          'B2': 'https://www.tradingview.com/chart/?symbol=NASDAQ%3AAAPL',
        },
      );

      final result = ExcelImportService().importBytes(
        bytes,
        existingLinks: [existing],
      );

      expect(result.addedCount, 0);
      expect(result.updatedCount, 1);
      expect(result.invalidRowCount, 0);
      final imported = result.linksToUpsert.single;
      expect(imported.id, 'existing-aapl');
      expect(imported.name, 'Apple Inc.');
      expect(imported.lbankUrl, 'https://www.lbank.com/old');
      expect(imported.faraz, 'https://faraz.io/old');
      expect(
        imported.tradingView,
        'https://www.tradingview.com/chart/?symbol=NASDAQ%3AAAPL',
      );
    });

    test('rejects a TradingView display symbol when no hyperlink URL exists', () {
      final bytes = _workbookBytes(
        headers: ['Company Name', 'Symbol', 'TradingView'],
        rows: [
          ['Apple Inc.', 'AAPL', 'NASDAQ:AAPL'],
        ],
      );

      final result = ExcelImportService().importBytes(
        bytes,
        existingLinks: const [],
      );

      expect(result.linksToUpsert, isEmpty);
      expect(result.invalidRowCount, 1);
    });

    test('merges repeated symbols in the same workbook without erasing links', () {
      final bytes = _workbookBytes(
        headers: ['Company Name', 'Symbol', 'LBank URL', 'Faraz URL'],
        rows: [
          ['Apple Inc.', 'AAPL', 'https://www.lbank.com/aapl', ''],
          ['Apple', 'AAPL', '', 'https://faraz.io/aapl'],
        ],
      );

      final result = ExcelImportService().importBytes(
        bytes,
        existingLinks: const [],
      );

      expect(result.addedCount, 1);
      expect(result.updatedCount, 1);
      expect(result.linksToUpsert, hasLength(1));
      expect(result.linksToUpsert.single.name, 'Apple');
      expect(result.linksToUpsert.single.lbankUrl, 'https://www.lbank.com/aapl');
      expect(result.linksToUpsert.single.faraz, 'https://faraz.io/aapl');
    });
  });
}
