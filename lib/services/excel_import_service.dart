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

    final sheet = _selectSheet(tables);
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

  xls.Sheet _selectSheet(Map<String, xls.Sheet> tables) {
    for (final entry in tables.entries) {
      if (_findHeader(entry.value) != null) {
        return entry.value;
      }
    }
    final first = tables.entries.first;
    return first.value;
  }

  _HeaderMapping? _findHeader(xls.Sheet sheet) {
    final rows = sheet.rows;
    final limit = rows.length < 10 ? rows.length : 10;
    for (var rowIndex = 0; rowIndex < limit; rowIndex++) {
      final mapping = <_CompanyColumn, int>{};
      final row = rows[rowIndex];
      int? linkNameColumn;
      int? symbolColumn;
      for (var columnIndex = 0; columnIndex < row.length; columnIndex++) {
        final header = _normalizeHeader(_cellValueText(row[columnIndex]?.value));
        if (header == 'ناملینک') linkNameColumn = columnIndex;
        if (header == 'نماد') symbolColumn = columnIndex;
        final column = _columnForHeader(header);
        if (column != null) mapping[column] = columnIndex;
      }
      // This input template stores the ticker under 'نام لینک' and the company name under 'نماد'.
      // The legacy 'نام شرکت | نماد' template remains supported when 'نام لینک' is absent.
      if (linkNameColumn != null && symbolColumn != null) {
        mapping[_CompanyColumn.symbol] = linkNameColumn;
        mapping[_CompanyColumn.name] = symbolColumn;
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
      'لینکلbank',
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
      'لینکtradingview',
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
      'لینکfaraz',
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

  String _cellValueText(xls.CellValue? value) {
    if (value is xls.TextCellValue) {
      return value.value.toString();
    }
    if (value is xls.FormulaCellValue) {
      return _cellValueText(value.cachedValue);
    }
    return value?.toString() ?? '';
  }

  bool _hasContent(List<xls.Data?> row) => row.any(
        (cell) => cell?.value != null || cell?.hyperlink != null,
      );

  String _readText(List<xls.Data?> row, int? columnIndex) {
    if (columnIndex == null ||
        columnIndex < 0 ||
        columnIndex >= row.length) {
      return '';
    }
    return _cellValueText(row[columnIndex]?.value).trim();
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
        : _cellValueText(cell?.value).trim();
  }

  String? _optionalUrl(String value) =>
      value.trim().isEmpty ? null : cleanUrl(value);
}

class _HeaderMapping {
  const _HeaderMapping(this.rowIndex, this.columns);

  final int rowIndex;
  final Map<_CompanyColumn, int> columns;
}
