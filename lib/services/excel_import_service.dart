import 'package:excel_community/excel_community.dart' as xls;

import '../models/saved_link.dart';
import '../utils/url_tools.dart';

enum _CompanyColumn { name, symbol, lbank, tradingView, faraz }

class ExcelImportResult {
  const ExcelImportResult({
    required this.linksToUpsert,
    required this.addedCount,
    required this.updatedCount,
    required this.invalidRowCount,
  });

  final List<SavedLink> linksToUpsert;
  final int addedCount;
  final int updatedCount;
  final int invalidRowCount;
}

class ExcelImportService {
  ExcelImportResult importBytes(
    List<int> bytes, {
    required List<SavedLink> existingLinks,
  }) {
    if (bytes.isEmpty) {
      throw const FormatException('فایل اکسل خالی است.');
    }

    final workbook = xls.Excel.decodeBytes(bytes);
    final tables = workbook.tables;
    if (tables.isEmpty) {
      throw const FormatException('هیچ برگه‌ای در فایل اکسل پیدا نشد.');
    }

    final selected = _selectSheet(tables);
    final sheet = selected.sheet;
    final header = _findHeader(sheet);
    final columns = header?.columns ?? const {
      _CompanyColumn.name: 0,
      _CompanyColumn.symbol: 1,
      _CompanyColumn.lbank: 2,
      _CompanyColumn.tradingView: 3,
      _CompanyColumn.faraz: 4,
    };
    final firstDataRow = header == null ? 0 : header.rowIndex + 1;

    final existingBySymbol = <String, SavedLink>{
      for (final item in existingLinks)
        if (item.symbol.trim().isNotEmpty)
          item.symbol.trim().toUpperCase(): item,
    };
    final pendingBySymbol = <String, SavedLink>{};
    var addedCount = 0;
    var updatedCount = 0;
    var invalidRowCount = 0;

    for (var rowIndex = firstDataRow;
        rowIndex < sheet.rows.length;
        rowIndex++) {
      final row = sheet.rows[rowIndex];
      if (!_hasContent(row)) continue;

      final name = _readText(row, columns[_CompanyColumn.name]);
      final symbol = _readText(row, columns[_CompanyColumn.symbol])
          .toUpperCase();
      final rawLbank = _readUrl(row, columns[_CompanyColumn.lbank]);
      final rawTradingView =
          _readUrl(row, columns[_CompanyColumn.tradingView]);
      final rawFaraz = _readUrl(row, columns[_CompanyColumn.faraz]);

      final lbank = _optionalUrl(rawLbank);
      final tradingView = _optionalUrl(rawTradingView);
      final faraz = _optionalUrl(rawFaraz);

      if (name.isEmpty ||
          symbol.isEmpty ||
          (rawLbank.isNotEmpty && lbank == null) ||
          (rawTradingView.isNotEmpty && tradingView == null) ||
          (rawFaraz.isNotEmpty && faraz == null)) {
        invalidRowCount++;
        continue;
      }

      final current = pendingBySymbol[symbol] ?? existingBySymbol[symbol];
      if (current == null) {
        pendingBySymbol[symbol] = SavedLink(
          id: 'import_${DateTime.now().microsecondsSinceEpoch}_$rowIndex',
          name: name,
          symbol: symbol,
          lbankUrl: lbank ?? '',
          tradingView: tradingView ?? '',
          faraz: faraz ?? '',
        );
        addedCount++;
      } else {
        pendingBySymbol[symbol] = current.copyWith(
          name: name,
          lbankUrl: lbank ?? current.lbankUrl,
          tradingView: tradingView ?? current.tradingView,
          faraz: faraz ?? current.faraz,
        );
        updatedCount++;
      }
    }

    return ExcelImportResult(
      linksToUpsert: pendingBySymbol.values.toList(growable: false),
      addedCount: addedCount,
      updatedCount: updatedCount,
      invalidRowCount: invalidRowCount,
    );
  }

  ({xls.Sheet sheet, String name}) _selectSheet(
    Map<String, xls.Sheet> tables,
  ) {
    for (final entry in tables.entries) {
      if (_findHeader(entry.value) != null) {
        return (sheet: entry.value, name: entry.key);
      }
    }
    final first = tables.entries.first;
    return (sheet: first.value, name: first.key);
  }

  _HeaderMapping? _findHeader(xls.Sheet sheet) {
    final rows = sheet.rows;
    final limit = rows.length < 10 ? rows.length : 10;
    for (var rowIndex = 0; rowIndex < limit; rowIndex++) {
      final mapping = <_CompanyColumn, int>{};
      final row = rows[rowIndex];
      for (var columnIndex = 0; columnIndex < row.length; columnIndex++) {
        final header = _normalizeHeader(row[columnIndex]?.value?.toString() ?? '');
        final column = _columnForHeader(header);
        if (column != null) mapping[column] = columnIndex;
      }
      if (mapping.containsKey(_CompanyColumn.name) &&
          mapping.containsKey(_CompanyColumn.symbol)) {
        return _HeaderMapping(rowIndex, mapping);
      }
    }
    return null;
  }

  _CompanyColumn? _columnForHeader(String value) {
    if (const {
      'نامشرکت',
      'نام',
      'company',
      'companyname',
      'name',
    }.contains(value)) {
      return _CompanyColumn.name;
    }
    if (const {
      'نماد',
      'سمبل',
      'symbol',
      'ticker',
    }.contains(value)) {
      return _CompanyColumn.symbol;
    }
    if (const {
      'لینکالبانک',
      'لینکلبانک',
      'لینکبانک',
      'lbank',
      'lbankurl',
      'lbanklink',
      'linklbank',
    }.contains(value)) {
      return _CompanyColumn.lbank;
    }
    if (const {
      'لینکتریدینگویو',
      'tradingview',
      'tradingviewurl',
      'tradingviewlink',
      'linktradingview',
      'tv',
      'tvlink',
    }.contains(value)) {
      return _CompanyColumn.tradingView;
    }
    if (const {
      'لینکفراز',
      'faraz',
      'farazurl',
      'farazlink',
      'linkfaraz',
    }.contains(value)) {
      return _CompanyColumn.faraz;
    }
    return null;
  }

  String _normalizeHeader(String value) => value
      .trim()
      .toLowerCase()
      .replaceAll('ي', 'ی')
      .replaceAll('ك', 'ک')
      .replaceAll('\u200c', '')
      .replaceAll(RegExp(r'[^a-z0-9\u0600-\u06FF]'), '');

  bool _hasContent(List<xls.Data?> row) => row.any(
        (cell) => cell?.value != null || cell?.hyperlink != null,
      );

  String _readText(List<xls.Data?> row, int? columnIndex) {
    if (columnIndex == null ||
        columnIndex < 0 ||
        columnIndex >= row.length) {
      return '';
    }
    return row[columnIndex]?.value?.toString().trim() ?? '';
  }

  String _readUrl(List<xls.Data?> row, int? columnIndex) {
    if (columnIndex == null ||
        columnIndex < 0 ||
        columnIndex >= row.length) {
      return '';
    }
    final cell = row[columnIndex];
    final hyperlinkUrl = cell?.hyperlink?.url?.trim() ?? '';
    return hyperlinkUrl.isNotEmpty
        ? hyperlinkUrl
        : cell?.value?.toString().trim() ?? '';
  }

  String? _optionalUrl(String value) =>
      value.trim().isEmpty ? null : cleanUrl(value);
}

class _HeaderMapping {
  const _HeaderMapping(this.rowIndex, this.columns);

  final int rowIndex;
  final Map<_CompanyColumn, int> columns;
}
