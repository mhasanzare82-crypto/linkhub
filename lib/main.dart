import 'dart:convert';

import 'package:android_intent_plus/android_intent.dart';
import 'package:excel_community/excel_community.dart' as xls;
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';

import 'models/saved_link.dart';
import 'pages/browser_page.dart';
import 'services/excel_import_service.dart';
import 'services/secure_credential_store.dart';
import 'utils/url_tools.dart';

void main() => runApp(const LinkHubApp());

class LinkHubApp extends StatelessWidget {
  const LinkHubApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'LinkHub',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(
      useMaterial3: true,
      colorScheme: ColorScheme.fromSeed(
        seedColor: const Color(0xFF315B9A),
      ),
      scaffoldBackgroundColor: const Color(0xFFF7F8FA),
    ),
    builder: (context, child) => Directionality(
      textDirection: TextDirection.rtl,
      child: child ?? const SizedBox.shrink(),
    ),
    home: const HomePage(),
  );
}

class _LinkEditResult {
  const _LinkEditResult(this.link, this.credentials);
  final SavedLink link;
  final Map<String, SiteCredentials> credentials;
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  static const storageKey = 'linkhub_links_v1';
  static const maxPinnedLinks = 30;

  final List<SavedLink> links = [];
  final SecureCredentialStore credentialStore = SecureCredentialStore();
  bool loading = true;

  List<SavedLink> get orderedLinks {
    final result = links.asMap().entries.toList();
    result.sort((a, b) {
      if (a.value.isPinned != b.value.isPinned) {
        return a.value.isPinned ? -1 : 1;
      }
      return a.key.compareTo(b.key);
    });
    return result.map((entry) => entry.value).toList();
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    try {
      final raw = prefs.getString(storageKey);
      if (raw != null) {
        final decoded = jsonDecode(raw);
        if (decoded is List) {
          for (var i = 0; i < decoded.length; i++) {
            final value = decoded[i];
            if (value is Map) {
              links.add(SavedLink.fromJson(
                Map<String, dynamic>.from(value),
                fallbackId: 'legacy_${DateTime.now().microsecondsSinceEpoch}_$i',
              ));
            }
          }
        }
        // Persist generated IDs so existing saved links retain stable identity.
        await _save();
      }
    } catch (error) {
      debugPrint('LinkHub load error: $error');
    }
    if (mounted) setState(() => loading = false);
  }

  Future<void> _save() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      storageKey,
      jsonEncode(links.map((item) => item.toJson()).toList()),
    );
  }

  void _say(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  String? _optionalUrl(String value) =>
      value.trim().isEmpty ? null : cleanUrl(value);

  Future<void> _edit({SavedLink? old}) async {
    final id = old?.id ?? 'link_${DateTime.now().microsecondsSinceEpoch}';
    final storedCredentials = await credentialStore.read(id);
    if (!mounted) return;

    final name = TextEditingController(text: old?.name ?? '');
    final symbol = TextEditingController(text: old?.symbol ?? '');
    final tv = TextEditingController(text: old?.tradingView ?? '');
    final faraz = TextEditingController(text: old?.faraz ?? '');
    final lbank = TextEditingController(text: old?.lbankUrl ?? '');

    final lbankUser = TextEditingController(
      text: storedCredentials['lbank']?.username ?? '',
    );
    final lbankPass = TextEditingController(
      text: storedCredentials['lbank']?.password ?? '',
    );
    final tvUser = TextEditingController(
      text: storedCredentials['tradingView']?.username ?? '',
    );
    final tvPass = TextEditingController(
      text: storedCredentials['tradingView']?.password ?? '',
    );
    final farazUser = TextEditingController(
      text: storedCredentials['faraz']?.username ?? '',
    );
    final farazPass = TextEditingController(
      text: storedCredentials['faraz']?.password ?? '',
    );

    final result = await showDialog<_LinkEditResult>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(old == null ? 'ذخیره لینک' : 'ویرایش لینک'),
        content: SizedBox(
          width: 440,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: name,
                  autofocus: true,
                  decoration: const InputDecoration(labelText: 'نام لینک'),
                ),
                const SizedBox(height: 8),
                TextField(controller: symbol, textCapitalization: TextCapitalization.characters, decoration: const InputDecoration(labelText: 'نماد (Symbol)')),
                const SizedBox(height: 8),
                _urlField(lbank, 'لینک LBank'),
                const SizedBox(height: 8),
                _urlField(tv, 'لینک TradingView'),
                const SizedBox(height: 8),
                _urlField(faraz, 'لینک Faraz'),
                const SizedBox(height: 8),
                const Divider(height: 28),
                const Align(
                  alignment: Alignment.centerRight,
                  child: Text(
                    'اطلاعات ورود',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
                const SizedBox(height: 8),
                _credentialFields('LBank', lbankUser, lbankPass),
                _credentialFields('TradingView', tvUser, tvPass),
                _credentialFields('Faraz', farazUser, farazPass),
                const SizedBox(height: 4),
                const Text(
                  'نام کاربری و رمز عبور به‌صورت رمزگذاری‌شده روی دستگاه ذخیره می‌شوند.',
                  style: TextStyle(fontSize: 11, color: Colors.blueGrey),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('انصراف'),
          ),
          FilledButton(
            onPressed: () {
                      final b = _optionalUrl(tv.text);
              final c = _optionalUrl(faraz.text);
              final d = _optionalUrl(lbank.text);
              final bad = (tv.text.trim().isNotEmpty && b == null) ||
                  (faraz.text.trim().isNotEmpty && c == null) ||
                  (lbank.text.trim().isNotEmpty && d == null);
              if (name.text.trim().isEmpty ||
                  bad ||
                  (b == null && c == null && d == null)) {
                ScaffoldMessenger.of(dialogContext).showSnackBar(
                  const SnackBar(
                    content: Text(
                      'نام را وارد کن و حداقل یک آدرس معتبر بنویس.',
                    ),
                  ),
                );
                return;
              }

              final updated = SavedLink(
                id: id,
                name: name.text.trim(),
                symbol: symbol.text.trim().toUpperCase(),
                lbankUrl: d ?? '',
                tradingView: b ?? '',
                faraz: c ?? '',
                isPinned: old?.isPinned ?? false,
                accent: old?.accent ?? LinkAccent.green,
              );
              final credentials = <String, SiteCredentials>{
                'lbank': SiteCredentials(
                  username: lbankUser.text.trim(),
                  password: lbankPass.text,
                ),
                'tradingView': SiteCredentials(
                  username: tvUser.text.trim(),
                  password: tvPass.text,
                ),
                'faraz': SiteCredentials(
                  username: farazUser.text.trim(),
                  password: farazPass.text,
                ),
              };
              Navigator.pop(
                dialogContext,
                _LinkEditResult(updated, credentials),
              );
            },
            child: const Text('ذخیره'),
          ),
        ],
      ),
    );

    for (final controller in [
      name, symbol, tv, faraz, lbank,
      lbankUser, lbankPass, tvUser, tvPass, farazUser, farazPass,
    ]) {
      controller.dispose();
    }

    if (result == null || !mounted) return;

    final symbolValue = result.link.symbol.trim().toUpperCase();
    final duplicate = symbolValue.isNotEmpty && links.any((item) =>
        item.id != id && item.symbol.trim().toUpperCase() == symbolValue);
    if (duplicate) {
      _say('این مجموعه آدرس قبلاً ذخیره شده است.');
      return;
    }

    try {
      await credentialStore.write(id, result.credentials);
      setState(() {
        final index = links.indexWhere((item) => item.id == id);
        if (index == -1) {
          links.add(result.link);
        } else {
          links[index] = result.link;
        }
      });
      await _save();
      _say('اطلاعات لینک و اطلاعات ورود ذخیره شد.');
    } catch (error) {
      _say('ذخیره اطلاعات ورود ناموفق بود: $error');
    }
  }

  Widget _urlField(TextEditingController controller, String label) =>
      TextField(
        controller: controller,
        keyboardType: TextInputType.url,
        textDirection: TextDirection.ltr,
        decoration: InputDecoration(labelText: label),
      );

  Widget _credentialFields(
    String title,
    TextEditingController username,
    TextEditingController password,
  ) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Align(
          alignment: Alignment.centerRight,
          child: Text(
            title,
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
        ),
        const SizedBox(height: 4),
        TextField(
          controller: username,
          textDirection: TextDirection.ltr,
          decoration: const InputDecoration(
            labelText: 'نام کاربری',
            isDense: true,
          ),
        ),
        const SizedBox(height: 6),
        TextField(
          controller: password,
          obscureText: true,
          textDirection: TextDirection.ltr,
          decoration: const InputDecoration(
            labelText: 'رمز عبور',
            isDense: true,
          ),
        ),
      ],
    ),
  );

  Future<void> _delete(SavedLink item) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('حذف لینک'),
        content: Text('«${item.name}» حذف شود؟'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('انصراف'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('حذف'),
          ),
        ],
      ),
    );
    if (yes != true || !mounted) return;
    await credentialStore.delete(item.id);
    setState(() => links.removeWhere((value) => value.id == item.id));
    await _save();
  }

  Future<void> _togglePin(SavedLink item) async {
    if (!item.isPinned &&
        links.where((value) => value.isPinned).length >= maxPinnedLinks) {
      _say('حداکثر $maxPinnedLinks لینک را می‌توان پین کرد.');
      return;
    }
    setState(() {
      final index = links.indexWhere((value) => value.id == item.id);
      if (index != -1) {
        links[index] = item.copyWith(isPinned: !item.isPinned);
      }
    });
    await _save();
  }

  Future<void> _setAccent(SavedLink item, LinkAccent accent) async {
    setState(() {
      final index = links.indexWhere((value) => value.id == item.id);
      if (index != -1) links[index] = item.copyWith(accent: accent);
    });
    await _save();
  }

  Future<void> _chooseBrowser(String url, String site) async {
    if (url.isEmpty) {
      _say('برای $site هنوز لینکی ثبت نشده است.');
      return;
    }
    final choice = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('بازکردن $site'),
        content: SizedBox(
          width: 340,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.language),
                title: const Text('مرورگر داخلی برنامه'),
                onTap: () => Navigator.pop(dialogContext, 'internal'),
              ),
              ListTile(
                leading: const Icon(Icons.open_in_browser),
                title: const Text('مرورگر گوشی (Chrome)'),
                onTap: () => Navigator.pop(dialogContext, 'external'),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('انصراف'),
          ),
        ],
      ),
    );
    if (!mounted || choice == null) return;
    if (choice == 'internal') {
      Navigator.push(
        context,
        MaterialPageRoute<void>(
          builder: (_) => BrowserPage(url: url),
        ),
      );
    } else {
      await _openPhoneBrowser(url);
    }
  }

  Future<void> _openPhoneBrowser(String url) async {
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      try {
        await AndroidIntent(
          action: 'action_view',
          data: url,
          package: 'com.android.chrome',
        ).launch();
        return;
      } catch (_) {}
    }
    final opened = await launchUrl(
      Uri.parse(url),
      mode: LaunchMode.externalApplication,
    );
    if (!opened) _say('بازکردن لینک در مرورگر گوشی ممکن نشد.');
  }

  Future<void> _import() async {
    try {
      final picked = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['xlsx'],
        allowMultiple: false,
        withData: true,
      );
      if (picked == null) return;

      final bytes = picked.files.single.bytes;
      if (bytes == null || bytes.isEmpty) {
        _say('فایل قابل خواندن نیست یا خالی است.');
        return;
      }

      final result = ExcelImportService().importBytes(
        bytes,
        existingLinks: links,
      );

      if (result.linksToUpsert.isEmpty) {
        _say(
          'شرکت معتبری برای واردکردن پیدا نشد؛ '
          '${result.invalidRowCount} ردیف نامعتبر بود.',
        );
        return;
      }

      setState(() {
        for (final imported in result.linksToUpsert) {
          final index = links.indexWhere(
            (item) =>
                item.symbol.trim().toUpperCase() ==
                imported.symbol.trim().toUpperCase(),
          );
          if (index == -1) {
            links.add(imported);
          } else {
            links[index] = imported;
          }
        }
      });

      await _save();
      _say(
        '${result.addedCount} شرکت جدید اضافه شد؛ '
        '${result.updatedCount} شرکت به‌روزرسانی و '
        '${result.invalidRowCount} ردیف نامعتبر رد شد.',
      );
    } catch (error, stackTrace) {
      debugPrint('LinkHub Excel import failed: $error');
      debugPrintStack(stackTrace: stackTrace);
      _say('خطا در خواندن فایل اکسل: $error');
    }
  }

  Future<void> _export() async {
    if (links.isEmpty) {
      _say('هنوز لینکی برای خروجی وجود ندارد.');
      return;
    }
    try {
      final workbook = xls.Excel.createExcel();

      // Populate the workbook's original opening sheet instead of creating
      // a second sheet while leaving the default Sheet1 empty.
      workbook.rename('Sheet1', 'لینک‌ها');
      final sheet = workbook['لینک‌ها'];
      final defaultSheetSet = workbook.setDefaultSheet('لینک‌ها');
      if (!defaultSheetSet) {
        throw StateError('تنظیم برگه پیش‌فرض فایل اکسل ناموفق بود.');
      }

      // The first row defines the meaning and order of the exported columns.
      sheet.appendRow([
        xls.TextCellValue('نام شرکت'),
        xls.TextCellValue('نماد'),
        xls.TextCellValue('لینک LBank'),
        xls.TextCellValue('لینک TradingView'),
        xls.TextCellValue('لینک Faraz'),
      ]);

      var exportedRows = 0;
      for (final item in links) {
        final hasData = item.name.trim().isNotEmpty || item.symbol.trim().isNotEmpty || item.lbankUrl.trim().isNotEmpty || item.tradingView.trim().isNotEmpty || item.faraz.trim().isNotEmpty;
        if (!hasData) continue;

        // A null cell is intentionally left blank in the generated workbook.
        sheet.appendRow([
          item.name.trim().isEmpty ? null : xls.TextCellValue(item.name),
          item.symbol.trim().isEmpty ? null : xls.TextCellValue(item.symbol),
          item.lbankUrl.trim().isEmpty ? null : xls.TextCellValue(item.lbankUrl),
          item.tradingView.trim().isEmpty ? null : xls.TextCellValue(item.tradingView),
          item.faraz.trim().isEmpty ? null : xls.TextCellValue(item.faraz),
        ]);
        exportedRows++;
      }

      if (exportedRows == 0) {
        _say('اطلاعات معتبری برای خروجی گرفتن وجود ندارد.');
        return;
      }

      final bytes = workbook.save();
      if (bytes == null || bytes.isEmpty) {
        throw StateError('فایل اکسل بدون داده تولید شد.');
      }

      final path = await FilePicker.platform.saveFile(
        dialogTitle: 'ذخیره خروجی لینک‌ها',
        fileName: 'linkhub_links.xlsx',
        type: FileType.custom,
        allowedExtensions: ['xlsx'],
        bytes: Uint8List.fromList(bytes),
      );
      if (path != null) {
        _say('$exportedRows لینک با موفقیت در فایل اکسل ذخیره شد.');
      }
    } catch (error, stackTrace) {
      debugPrint('LinkHub Excel export failed: $error');
      debugPrintStack(stackTrace: stackTrace);
      _say('خطا در ساخت یا ذخیره فایل اکسل: $error');
    }
  }

  Future<void> _clearBrowserCache() async {
    try {
      await WebViewController().clearCache();
      await WebViewController().clearLocalStorage();
      _say('کش مرورگر داخلی پاک شد.');
    } catch (error) {
      _say('پاک‌کردن کش ناموفق بود: $error');
    }
  }

  void _openAdvancedSearch() {
    Navigator.push(context, MaterialPageRoute<void>(builder: (_) => AdvancedSearchPage(links: List.unmodifiable(links), onOpen: _chooseBrowser)));
  }

  void _settings() {
    Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => SettingsPage(
          count: links.length,
          onImport: _import,
          onExport: _export,
          onClearCache: _clearBrowserCache,
        ),
      ),
    );
  }

  Widget _brandButton({
    required String tooltip,
    required String label,
    required Color labelColor,
    required VoidCallback onPressed,
  }) => IconButton(
    tooltip: tooltip,
    visualDensity: VisualDensity.compact,
    onPressed: onPressed,
    icon: Container(
      width: 28,
      height: 28,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFFE5E9EF)),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: labelColor,
          fontWeight: FontWeight.w800,
          fontSize: 12,
        ),
      ),
    ),
  );

  Widget _linkCard(SavedLink item) => Container(
    padding: const EdgeInsetsDirectional.fromSTEB(8, 2, 8, 2),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: const Color(0xFFE5E9EF)),
    ),
    child: Row(
      children: [
        Container(
          width: 4,
          height: 32,
          decoration: BoxDecoration(
            color: item.accent.color,
            borderRadius: BorderRadius.circular(4),
          ),
        ),
        const SizedBox(width: 6),
        Expanded(
          child: Column(
            textDirection: TextDirection.ltr,
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (item.symbol.isNotEmpty)
                Text(
                  item.symbol,
                  textDirection: TextDirection.ltr,
                  textAlign: TextAlign.left,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              Text(
                item.name,
                textDirection: TextDirection.rtl,
                textAlign: TextAlign.left,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w500,
                  color: Colors.blueGrey,
                ),
              ),
            ],
          ),
        ),
        IconButton(
          tooltip: item.isPinned ? 'برداشتن پین' : 'پین کردن',
          visualDensity: VisualDensity.compact,
          onPressed: () => _togglePin(item),
          icon: Icon(
            item.isPinned ? Icons.push_pin : Icons.push_pin_outlined,
            color: item.isPinned ? const Color(0xFF315B9A) : Colors.blueGrey,
            size: 20,
          ),
        ),
        PopupMenuButton<LinkAccent>(
          tooltip: 'رنگ اختصاصی',
          padding: EdgeInsets.zero,
          icon: Container(
            width: 16,
            height: 16,
            decoration: BoxDecoration(
              color: item.accent.color,
              shape: BoxShape.circle,
            ),
          ),
          onSelected: (accent) => _setAccent(item, accent),
          itemBuilder: (_) => const [
            PopupMenuItem(
              value: LinkAccent.green,
              child: _ColorMenuItem(color: Color(0xFF219653), label: 'سبز'),
            ),
            PopupMenuItem(
              value: LinkAccent.red,
              child: _ColorMenuItem(color: Color(0xFFEB5757), label: 'قرمز'),
            ),
            PopupMenuItem(
              value: LinkAccent.purple,
              child: _ColorMenuItem(color: Color(0xFF8E44AD), label: 'بنفش'),
            ),
          ],
        ),
        _brandButton(
          tooltip: 'بازکردن TradingView',
          label: 'T',
          labelColor: const Color(0xFF2962FF),
          onPressed: () => _chooseBrowser(item.tradingView, 'TradingView'),
        ),
        _brandButton(
          tooltip: 'بازکردن Faraz',
          label: 'F',
          labelColor: const Color(0xFF16836D),
          onPressed: () => _chooseBrowser(item.faraz, 'Faraz'),
        ),
        _brandButton(
          tooltip: 'بازکردن LBank',
          label: 'L',
          labelColor: const Color(0xFF8E44AD),
          onPressed: () => _chooseBrowser(item.lbankUrl, 'LBank'),
        ),
        PopupMenuButton<String>(
          tooltip: 'گزینه‌ها',
          padding: EdgeInsets.zero,
          onSelected: (value) {
            if (value == 'edit') _edit(old: item);
            if (value == 'delete') _delete(item);
          },
          itemBuilder: (_) => const [
            PopupMenuItem(value: 'edit', child: Text('ویرایش لینک')),
            PopupMenuItem(value: 'delete', child: Text('حذف لینک')),
          ],
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('LinkHub', style: TextStyle(fontWeight: FontWeight.bold)),
      actions: [
        IconButton(tooltip: 'جستجوی پیشرفته', onPressed: _openAdvancedSearch, icon: const Icon(Icons.manage_search)),
        IconButton(
          tooltip: 'تنظیمات',
          onPressed: _settings,
          icon: const Icon(Icons.settings_outlined),
        ),
        const SizedBox(width: 8),
      ],
    ),
    floatingActionButton: FloatingActionButton.extended(
      onPressed: () => _edit(),
      icon: const Icon(Icons.add_link),
      label: const Text('ذخیره لینک'),
    ),
    body: loading
        ? const Center(child: CircularProgressIndicator())
        : links.isEmpty
            ? Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.link,
                      size: 52,
                      color: Colors.blueGrey,
                    ),
                    const SizedBox(height: 12),
                    const Text('هنوز لینکی ذخیره نکرده‌ای'),
                    const SizedBox(height: 12),
                    FilledButton(
                      onPressed: () => _edit(),
                      child: const Text('افزودن لینک'),
                    ),
                  ],
                ),
              )
            : Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Row(
                      children: [
                        const Text(
                          'لینک‌های ذخیره‌شده',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 16,
                          ),
                        ),
                        const Spacer(),
                        Text(
                          '${links.where((item) => item.isPinned).length}/$maxPinnedLinks پین',
                          style: const TextStyle(color: Colors.blueGrey),
                        ),
                        const SizedBox(width: 10),
                        Text('${links.length} لینک'),
                      ],
                    ),
                  ),
                  Expanded(
                    child: ListView.separated(
                      padding: const EdgeInsets.fromLTRB(12, 4, 12, 96),
                      itemCount: orderedLinks.length,
                      separatorBuilder: (_, _) =>
                          const SizedBox(height: 4),
                      itemBuilder: (_, index) =>
                          _linkCard(orderedLinks[index]),
                    ),
                  ),
                ],
              ),
  );
}

class AdvancedSearchPage extends StatefulWidget {
  const AdvancedSearchPage({super.key, required this.links, required this.onOpen});
  final List<SavedLink> links;
  final Future<void> Function(String url, String site) onOpen;

  @override
  State<AdvancedSearchPage> createState() => _AdvancedSearchPageState();
}

class _AdvancedSearchPageState extends State<AdvancedSearchPage> {
  final query = TextEditingController();

  String get _term => query.text.trim();

  List<SavedLink> get results {
    final term = _term.toLowerCase();
    if (term.isEmpty) return const [];
    return widget.links.where((item) {
      final values = [
        item.name,
        item.symbol,
        item.lbankUrl,
        item.tradingView,
        item.faraz,
      ];
      return values.any((value) => value.toLowerCase().contains(term));
    }).toList();
  }

  Widget _highlightedText(
    String value, {
    TextStyle? style,
    TextDirection? textDirection,
    int? maxLines,
  }) {
    final term = _term;
    if (term.isEmpty || value.isEmpty) {
      return Text(
        value,
        style: style,
        textDirection: textDirection,
        maxLines: maxLines,
        overflow: maxLines == null ? null : TextOverflow.ellipsis,
      );
    }

    final expression = RegExp(RegExp.escape(term), caseSensitive: false);
    final matches = expression.allMatches(value);
    if (matches.isEmpty) {
      return Text(
        value,
        style: style,
        textDirection: textDirection,
        maxLines: maxLines,
        overflow: maxLines == null ? null : TextOverflow.ellipsis,
      );
    }

    final spans = <TextSpan>[];
    var cursor = 0;
    for (final match in matches) {
      if (match.start > cursor) {
        spans.add(TextSpan(text: value.substring(cursor, match.start)));
      }
      spans.add(TextSpan(
        text: value.substring(match.start, match.end),
        style: const TextStyle(
          backgroundColor: Color(0xFFFFE08A),
          color: Color(0xFF5C4100),
          fontWeight: FontWeight.w800,
        ),
      ));
      cursor = match.end;
    }
    if (cursor < value.length) {
      spans.add(TextSpan(text: value.substring(cursor)));
    }

    return Text.rich(
      TextSpan(style: style, children: spans),
      textDirection: textDirection,
      maxLines: maxLines,
      overflow: maxLines == null ? TextOverflow.clip : TextOverflow.ellipsis,
    );
  }

  List<String> _matchedFields(SavedLink item) {
    final term = _term.toLowerCase();
    final fields = <String>[];
    if (item.name.toLowerCase().contains(term)) fields.add('نام شرکت');
    if (item.symbol.toLowerCase().contains(term)) fields.add('نماد');
    if (item.lbankUrl.toLowerCase().contains(term)) fields.add('LBank');
    if (item.tradingView.toLowerCase().contains(term)) fields.add('TradingView');
    if (item.faraz.toLowerCase().contains(term)) fields.add('Faraz');
    return fields;
  }

  @override
  void dispose() {
    query.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final term = _term;
    final matches = results;

    return Scaffold(
      appBar: AppBar(title: const Text('جستجوی پیشرفته')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: TextField(
              controller: query,
              onChanged: (_) => setState(() {}),
              onSubmitted: (_) => setState(() {}),
              decoration: InputDecoration(
                hintText: 'نام شرکت، نماد یا بخشی از لینک را جستجو کن',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: IconButton(
                  tooltip: 'پاک‌کردن جستجو',
                  onPressed: () {
                    query.clear();
                    setState(() {});
                  },
                  icon: const Icon(Icons.clear),
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ),
          if (term.isNotEmpty)
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(16, 0, 16, 10),
              child: Align(
                alignment: Alignment.centerRight,
                child: Text(
                  '${matches.length} نتیجه برای «$term»',
                  style: const TextStyle(
                    color: Color(0xFF315B9A),
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          Expanded(
            child: term.isEmpty
                ? const Center(
                    child: Text('عبارت موردنظر را وارد کن تا نتایج نمایش داده شوند.'),
                  )
                : matches.isEmpty
                    ? const Center(child: Text('نتیجه‌ای پیدا نشد.'))
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
                        itemCount: matches.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 8),
                        itemBuilder: (context, index) {
                          final item = matches[index];
                          final matchedFields = _matchedFields(item);
                          return Card(
                            color: const Color(0xFFEAF2FF),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                              side: const BorderSide(
                                color: Color(0xFF7AA7E8),
                                width: 1.2,
                              ),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.all(12),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  _highlightedText(
                                    item.name,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 15,
                                    ),
                                    maxLines: 2,
                                  ),
                                  if (item.symbol.isNotEmpty)
                                    Padding(
                                      padding: const EdgeInsets.only(top: 3),
                                      child: _highlightedText(
                                        item.symbol,
                                        textDirection: TextDirection.ltr,
                                        style: const TextStyle(
                                          color: Colors.blueGrey,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                  const SizedBox(height: 6),
                                  Text(
                                    'مطابقت در: ${matchedFields.join('، ')}',
                                    style: const TextStyle(
                                      fontSize: 11,
                                      color: Color(0xFF315B9A),
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  Wrap(
                                    spacing: 8,
                                    runSpacing: 4,
                                    children: [
                                      if (item.lbankUrl.isNotEmpty)
                                        TextButton.icon(
                                          onPressed: () => widget.onOpen(
                                            item.lbankUrl,
                                            'LBank',
                                          ),
                                          icon: const Text('L'),
                                          label: const Text('LBank'),
                                        ),
                                      if (item.tradingView.isNotEmpty)
                                        TextButton.icon(
                                          onPressed: () => widget.onOpen(
                                            item.tradingView,
                                            'TradingView',
                                          ),
                                          icon: const Text('T'),
                                          label: const Text('TradingView'),
                                        ),
                                      if (item.faraz.isNotEmpty)
                                        TextButton.icon(
                                          onPressed: () => widget.onOpen(
                                            item.faraz,
                                            'Faraz',
                                          ),
                                          icon: const Text('F'),
                                          label: const Text('Faraz'),
                                        ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
          ),
        ],
      ),
    );
  }
}

class _ColorMenuItem extends StatelessWidget {
  const _ColorMenuItem({required this.color, required this.label});
  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Container(
        width: 14,
        height: 14,
        decoration: BoxDecoration(
          color: color,
          shape: BoxShape.circle,
        ),
      ),
      const SizedBox(width: 10),
      Text(label),
    ],
  );
}

class SettingsPage extends StatelessWidget {
  const SettingsPage({
    super.key,
    required this.count,
    required this.onImport,
    required this.onExport,
    required this.onClearCache,
  });

  final int count;
  final Future<void> Function() onImport;
  final Future<void> Function() onExport;
  final Future<void> Function() onClearCache;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('تنظیمات')),
    body: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text(
          'مدیریت اطلاعات',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17),
        ),
        const SizedBox(height: 10),
        _SettingTile(
          icon: Icons.file_upload_outlined,
          title: 'واردکردن از فایل Excel',
          subtitle: 'نام شرکت | نماد | لینک LBank | لینک TradingView | لینک Faraz',
          onTap: onImport,
        ),
        const SizedBox(height: 8),
        _SettingTile(
          icon: Icons.file_download_outlined,
          title: 'خروجی گرفتن در فایل Excel',
          subtitle: 'نام شرکت | نماد | لینک LBank | لینک TradingView | لینک Faraz؛ اطلاعات ورود صادر نمی‌شود',
          onTap: onExport,
        ),
        const SizedBox(height: 24),
        const Text(
          'حافظه برنامه',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17),
        ),
        const SizedBox(height: 10),
        _SettingTile(
          icon: Icons.cleaning_services_outlined,
          title: 'حذف کش برنامه',
          subtitle: 'پاک‌کردن فایل‌های موقت و داده‌های ذخیره‌شده مرورگر داخلی',
          onTap: onClearCache,
        ),
        const SizedBox(height: 24),
        const Text(
          'درباره برنامه',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17),
        ),
        const SizedBox(height: 10),
        _SettingTile(
          icon: Icons.storage_outlined,
          title: 'ذخیره‌سازی محلی',
          subtitle: '$count لینک روی همین دستگاه ذخیره شده است.',
        ),
        const SizedBox(height: 8),
        const _SettingTile(
          icon: Icons.info_outline,
          title: 'LinkHub',
          subtitle: 'مدیریت لینک‌ها - نسخه 1.1.0',
        ),
      ],
    ),
  );
}

class _SettingTile extends StatelessWidget {
  const _SettingTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final Future<void> Function()? onTap;

  @override
  Widget build(BuildContext context) => Card(
    color: Colors.white,
    child: ListTile(
      leading: Icon(icon),
      title: Text(title),
      subtitle: Text(subtitle),
      trailing: onTap == null ? null : const Icon(Icons.chevron_left),
      onTap: onTap == null ? null : () => onTap!(),
    ),
  );
}
