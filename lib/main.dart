import 'dart:convert';

import 'package:android_intent_plus/android_intent.dart';
import 'package:excel/excel.dart' as xls;
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';

import 'models/saved_link.dart';
import 'pages/browser_page.dart';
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
    final tv = TextEditingController(text: old?.tradingView ?? '');
    final faraz = TextEditingController(text: old?.faraz ?? '');
    final information = TextEditingController(text: old?.information ?? '');

    final mainUser = TextEditingController(
      text: storedCredentials['main']?.username ?? '',
    );
    final mainPass = TextEditingController(
      text: storedCredentials['main']?.password ?? '',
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
                _urlField(tv, 'لینک TradingView'),
                const SizedBox(height: 8),
                _urlField(faraz, 'لینک Faraz'),
                const SizedBox(height: 8),
                _urlField(information, 'لینک Information'),
                const Divider(height: 28),
                const Align(
                  alignment: Alignment.centerRight,
                  child: Text(
                    'اطلاعات ورود',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
                const SizedBox(height: 8),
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
              final d = _optionalUrl(information.text);
              final bad = (tv.text.trim().isNotEmpty && b == null) ||
                  (faraz.text.trim().isNotEmpty && c == null) ||
                  (information.text.trim().isNotEmpty && d == null);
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
                tradingView: b ?? '',
                faraz: c ?? '',
                information: d ?? '',
                isPinned: old?.isPinned ?? false,
                accent: old?.accent ?? LinkAccent.green,
              );
              final credentials = <String, SiteCredentials>{
                'main': SiteCredentials(
                  username: mainUser.text.trim(),
                  password: mainPass.text,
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
      name, tv, faraz, information,
      mainUser, mainPass, tvUser, tvPass, farazUser, farazPass,
    ]) {
      controller.dispose();
    }

    if (result == null || !mounted) return;

    final identity = linkIdentity(
      tradingView: result.link.tradingView,
      faraz: result.link.faraz,
      information: result.link.information,
    );
    final duplicate = links.any((item) =>
        item.id != id &&
        linkIdentity(
          tradingView: item.tradingView,
          faraz: item.faraz,
          information: item.information,
        ) == identity);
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
        withData: true,
      );
      if (picked == null) return;
      final bytes = picked.files.single.bytes;
      if (bytes == null) {
        _say('فایل قابل خواندن نیست.');
        return;
      }
      final workbook = xls.Excel.decodeBytes(bytes);
      if (workbook.tables.isEmpty) {
        _say('فایل اکسل خالی است.');
        return;
      }
      final sheet = workbook.tables.values.first;
      final known = links.map((item) => linkIdentity(
        tradingView: item.tradingView,
        faraz: item.faraz,
        information: item.information,
      )).toSet();
      final added = <SavedLink>[];
      var invalid = 0;
      var duplicates = 0;

      for (var i = 0; i < sheet.rows.length; i++) {
        final row = sheet.rows[i];
        String cell(int col) => row.length <= col
            ? ''
            : (row[col]?.value?.toString().trim() ?? '');
        final first = cell(0);
        final second = cell(1);
        final third = cell(2);
        final fourth = cell(3);
        final fifth = cell(4);
        final hasHeader = i == 0 &&
            (first.contains('نام') ||
                first.toLowerCase().contains('name') ||
                second.contains('لینک') ||
                second.toLowerCase().contains('link'));
        if (hasHeader) continue;

        // Current format: name, TradingView, Faraz, Information.
        // Legacy exports with a main URL are accepted, but that column is ignored.
        final headerText = sheet.rows.isNotEmpty
            ? sheet.rows.first.map((cell) => cell?.value?.toString() ?? '').join('|')
            : '';
        final hasMainLinkColumn = headerText.contains('لینک اصلی');
        final hasNameFirst = first.contains('نام') ||
            first.toLowerCase().contains('name');
        final rawName = hasNameFirst ? first : (hasMainLinkColumn ? second : first);
        final rawTv = hasMainLinkColumn ? third : second;
        final rawFaraz = hasMainLinkColumn ? fourth : third;
        final rawInformation = hasMainLinkColumn ? fifth : fourth;
        final b = _optionalUrl(rawTv);
        final c = _optionalUrl(rawFaraz);
        final d = _optionalUrl(rawInformation);
        final bad = (rawTv.isNotEmpty && b == null) ||
            (rawFaraz.isNotEmpty && c == null) ||
            (rawInformation.isNotEmpty && d == null);
        if (rawName.isEmpty ||
            bad ||
            (b == null && c == null && d == null)) {
          invalid++;
          continue;
        }
        final item = SavedLink(
          id: 'import_${DateTime.now().microsecondsSinceEpoch}_$i',
          name: rawName,
          tradingView: b ?? '',
          faraz: c ?? '',
          information: d ?? '',
        );
        final identity = linkIdentity(
          tradingView: item.tradingView,
          faraz: item.faraz,
          information: item.information,
        );
        if (known.add(identity)) {
          added.add(item);
        } else {
          duplicates++;
        }
      }
      if (added.isNotEmpty) {
        setState(() => links.addAll(added));
        await _save();
      }
      _say(
        '${added.length} لینک اضافه شد؛ '
        '$duplicates تکراری و $invalid ردیف نامعتبر نادیده گرفته شد.',
      );
    } catch (error) {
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
        xls.TextCellValue('نام'),
        xls.TextCellValue('لینک TradingView'),
        xls.TextCellValue('لینک Faraz'),
        xls.TextCellValue('لینک Information'),
      ]);

      var exportedRows = 0;
      for (final item in links) {
        final hasData = item.name.trim().isNotEmpty ||
            item.tradingView.trim().isNotEmpty ||
            item.faraz.trim().isNotEmpty ||
            item.information.trim().isNotEmpty;
        if (!hasData) continue;

        // A null cell is intentionally left blank in the generated workbook.
        sheet.appendRow([
          item.name.trim().isEmpty ? null : xls.TextCellValue(item.name),
          item.tradingView.trim().isEmpty
              ? null
              : xls.TextCellValue(item.tradingView),
          item.faraz.trim().isEmpty ? null : xls.TextCellValue(item.faraz),
          item.information.trim().isEmpty
              ? null
              : xls.TextCellValue(item.information),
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

  String _domainInitial(String rawUrl) {
    final normalized = rawUrl.trim().contains('://')
        ? rawUrl.trim()
        : 'https://${rawUrl.trim()}';
    final host = Uri.tryParse(normalized)?.host.toLowerCase() ?? '';
    final domain = host.startsWith('www.') ? host.substring(4) : host;
    if (domain.isEmpty) return '?';
    return domain[0].toUpperCase();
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
    padding: const EdgeInsetsDirectional.fromSTEB(8, 4, 8, 4),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: const Color(0xFFE5E9EF)),
    ),
    child: Row(
      children: [
        Container(
          width: 4,
          height: 34,
          decoration: BoxDecoration(
            color: item.accent.color,
            borderRadius: BorderRadius.circular(4),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            item.name,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontWeight: FontWeight.w600),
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
          tooltip: 'بازکردن Information',
          label: 'I',
          labelColor: const Color(0xFF8E44AD),
          onPressed: () => _chooseBrowser(item.information, 'Information'),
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
      title: const Text(
        'LinkHub',
        style: TextStyle(fontWeight: FontWeight.bold),
      ),
      actions: [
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
                          const SizedBox(height: 8),
                      itemBuilder: (_, index) =>
                          _linkCard(orderedLinks[index]),
                    ),
                  ),
                ],
              ),
  );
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
          subtitle: 'نام | TradingView | Faraz | Information',
          onTap: onImport,
        ),
        const SizedBox(height: 8),
        _SettingTile(
          icon: Icons.file_download_outlined,
          title: 'خروجی گرفتن در فایل Excel',
          subtitle: 'نام | TradingView | Faraz | Information؛ اطلاعات ورود صادر نمی‌شود',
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
