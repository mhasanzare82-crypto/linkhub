import 'dart:typed_data';
import 'dart:convert';
import 'package:android_intent_plus/android_intent.dart';
import 'package:excel/excel.dart' as xls;
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';

void main() => runApp(const LinkHubApp());

class SavedLink {
  const SavedLink({required this.name, this.link = '', this.tradingView = '', this.faraz = ''});
  final String name, link, tradingView, faraz;
  Map<String, String> toJson() => {
    'name': name, 'link': link, 'tradingView': tradingView, 'faraz': faraz,
  };
  factory SavedLink.fromJson(Map<String, dynamic> map) => SavedLink(
    name: (map['name'] ?? '').toString(),
    link: (map['link'] ?? map['url'] ?? '').toString(),
    tradingView: (map['tradingView'] ?? map['trading_view'] ?? '').toString(),
    faraz: (map['faraz'] ?? '').toString(),
  );
}

String? cleanUrl(String input) {
  final value = input.trim();

  if (value.isEmpty || value.contains(RegExp(r'\s'))) {
    return null;
  }

  final hasExplicitScheme = RegExp(r'^[a-zA-Z][a-zA-Z0-9+.-]*:')
      .hasMatch(value);
  final candidate = hasExplicitScheme
      ? value
      : 'https://$value';

  final uri = Uri.tryParse(candidate);
  if (uri == null ||
      !uri.hasAuthority ||
      !['http', 'https'].contains(uri.scheme.toLowerCase())) {
    return null;
  }

  final host = uri.host;
  final validHost = RegExp(
    r'^[a-zA-Z0-9](?:[a-zA-Z0-9.-]*[a-zA-Z0-9])?$',
  ).hasMatch(host);

  if (!validHost ||
      host.split('.').any((label) =>
          label.isEmpty || label.startsWith('-') || label.endsWith('-'))) {
    return null;
  }

  try {
    if (uri.hasPort && (uri.port < 1 || uri.port > 65535)) {
      return null;
    }
  } on FormatException {
    return null;
  }

  return uri.replace(
    scheme: uri.scheme.toLowerCase(),
    host: host.toLowerCase(),
  ).toString();
}

String keyOf(String url) => Uri.parse(url).replace(fragment: '').toString();
String linkIdentity(SavedLink item) => [item.link, item.tradingView, item.faraz]
    .where((v) => v.isNotEmpty).map(keyOf).toSet().toList().join('|');

class LinkHubApp extends StatelessWidget {
  const LinkHubApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'LinkHub', debugShowCheckedModeBanner: false,
    theme: ThemeData(useMaterial3: true,
      colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF315B9A)),
      scaffoldBackgroundColor: const Color(0xFFF7F8FA)),
    builder: (context, child) => Directionality(
      textDirection: TextDirection.rtl, child: child ?? const SizedBox.shrink()),
    home: const HomePage(),
  );
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});
  @override
  State<HomePage> createState() => _HomePageState();
}
class _HomePageState extends State<HomePage> {
  static const storageKey = 'linkhub_links_v1';
  final links = <SavedLink>[];
  bool loading = true;

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    try {
      final raw = prefs.getString(storageKey);
      if (raw != null) {
        links.addAll((jsonDecode(raw) as List).map((e) =>
          SavedLink.fromJson(Map<String, dynamic>.from(e as Map))));
      }
    } catch (_) {}
    if (mounted) setState(() => loading = false);
  }
  Future<void> _save() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(storageKey, jsonEncode(links.map((e) => e.toJson()).toList()));
  }
  void _say(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }
  String? _optionalUrl(String value) => value.trim().isEmpty ? null : cleanUrl(value);

  Future<void> _edit({int? index}) async {
    final old = index == null ? null : links[index];
    final name = TextEditingController(text: old?.name ?? '');
    final link = TextEditingController(text: old?.link ?? '');
    final tv = TextEditingController(text: old?.tradingView ?? '');
    final faraz = TextEditingController(text: old?.faraz ?? '');
    final result = await showDialog<SavedLink>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(index == null ? 'ذخیره لینک' : 'ویرایش لینک'),
        content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: name, autofocus: true,
            decoration: const InputDecoration(labelText: 'نام لینک')),
          const SizedBox(height: 8),
          _urlField(link, 'لینک اصلی'),
          const SizedBox(height: 8),
          _urlField(tv, 'لینک TradingView'),
          const SizedBox(height: 8),
          _urlField(faraz, 'لینک Faraz.io'),
        ])),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('انصراف')),
          FilledButton(onPressed: () {
            final a = _optionalUrl(link.text);
            final b = _optionalUrl(tv.text);
            final c = _optionalUrl(faraz.text);
            final bad = (link.text.trim().isNotEmpty && a == null) ||
              (tv.text.trim().isNotEmpty && b == null) ||
              (faraz.text.trim().isNotEmpty && c == null);
            if (name.text.trim().isEmpty || bad || (a == null && b == null && c == null)) {
              ScaffoldMessenger.of(ctx).showSnackBar(const SnackBar(
                content: Text('نام را وارد کن و حداقل یک آدرس معتبر بنویس.')));
              return;
            }
            Navigator.pop(ctx, SavedLink(name: name.text.trim(),
              link: a ?? '', tradingView: b ?? '', faraz: c ?? ''));
          }, child: const Text('ذخیره')),
        ],
      ),
    );
    name.dispose(); link.dispose(); tv.dispose(); faraz.dispose();
    if (result == null || !mounted) return;
    final identity = linkIdentity(result);
    final duplicate = links.asMap().entries.any((e) =>
      e.key != index && linkIdentity(e.value) == identity);
    if (duplicate) { _say('این مجموعه آدرس قبلاً ذخیره شده است.'); return; }
    setState(() {
      if (index == null) { links.add(result); } else { links[index] = result; }
    });
    await _save();
    _say('اطلاعات لینک ذخیره شد.');
  }

  Widget _urlField(TextEditingController c, String label) => TextField(
    controller: c, keyboardType: TextInputType.url, textDirection: TextDirection.ltr,
    decoration: InputDecoration(labelText: label));

  Future<void> _delete(int index) async {
    final yes = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('حذف لینک'),
      content: Text('«${links[index].name}» حذف شود؟'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('انصراف')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('حذف')),
      ],
    ));
    if (yes != true || !mounted) return;
    setState(() => links.removeAt(index));
    await _save();
  }

  Future<void> _chooseBrowser(String url, String site) async {
    if (url.isEmpty) {
      _say('برای $site هنوز لینکی ثبت نشده است.');
      return;
    }
    final choice = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('لینک $site کجا باز شود؟',
              style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 10),
            ListTile(leading: const Icon(Icons.language),
              title: const Text('مرورگر داخلی برنامه'),
              onTap: () => Navigator.pop(ctx, 'internal')),
            ListTile(leading: const Icon(Icons.open_in_browser),
              title: const Text('مرورگر گوشی (Chrome)'),
              onTap: () => Navigator.pop(ctx, 'external')),
          ],
        ),
      )),
    );
    if (!mounted || choice == null) return;
    if (choice == 'internal') {
      Navigator.push(context, MaterialPageRoute<void>(builder: (_) => BrowserPage(url: url)));
    } else {
      await _openPhoneBrowser(url);
    }
  }

  Future<void> _openPhoneBrowser(String url) async {
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      try {
        await AndroidIntent(action: 'action_view', data: url,
          package: 'com.android.chrome').launch();
        return;
      } catch (_) {}
    }
    final opened = await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    if (!opened) _say('بازکردن لینک در مرورگر گوشی ممکن نشد.');
  }

  Future<void> _import() async {
    try {
      final picked = await FilePicker.platform.pickFiles(
        type: FileType.custom, allowedExtensions: ['xlsx'], withData: true);
      if (picked == null) return;
      final bytes = picked.files.single.bytes;
      if (bytes == null) { _say('فایل قابل خواندن نیست.'); return; }
      final workbook = xls.Excel.decodeBytes(bytes);
      if (workbook.tables.isEmpty) { _say('فایل اکسل خالی است.'); return; }
      final sheet = workbook.tables.values.first;
      final known = links.map(linkIdentity).toSet();
      final added = <SavedLink>[];
      var invalid = 0, duplicates = 0;
      for (var i = 0; i < sheet.rows.length; i++) {
        final row = sheet.rows[i];
        String cell(int col) => row.length <= col ? '' : (row[col]?.value?.toString().trim() ?? '');
        final rawLink = cell(0), rawName = cell(1), rawTv = cell(2), rawFaraz = cell(3);
        if (i == 0 && (rawLink.toLowerCase().contains('link') ||
            rawLink.contains('لینک') || rawName.contains('نام'))) {
          continue;
        }
        final a = _optionalUrl(rawLink), b = _optionalUrl(rawTv), c = _optionalUrl(rawFaraz);
        final bad = (rawLink.isNotEmpty && a == null) ||
          (rawTv.isNotEmpty && b == null) || (rawFaraz.isNotEmpty && c == null);
        if (rawName.isEmpty || bad || (a == null && b == null && c == null)) {
          invalid++; continue;
        }
        final item = SavedLink(name: rawName, link: a ?? '',
          tradingView: b ?? '', faraz: c ?? '');
        if (known.add(linkIdentity(item))) { added.add(item); } else { duplicates++; }
      }
      if (added.isNotEmpty) { setState(() => links.addAll(added)); await _save(); }
      _say('${added.length} لینک اضافه شد؛ '
        '$duplicates تکراری و $invalid ردیف نامعتبر نادیده گرفته شد.');
    } catch (e) { _say('خطا در خواندن فایل اکسل: $e'); }
  }

  Future<void> _export() async {
    if (links.isEmpty) {
      _say('هنوز لینکی برای خروجی وجود ندارد.');
      return;
    }
    try {
      final workbook = xls.Excel.createExcel();
      final sheet = workbook['لینک‌ها'];
      sheet.appendRow([
        xls.TextCellValue('لینک'), xls.TextCellValue('نام لینک'),
        xls.TextCellValue('trading view'), xls.TextCellValue('Faraz'),
      ]);
      for (final item in links) {
        sheet.appendRow([
          xls.TextCellValue(item.link), xls.TextCellValue(item.name),
          xls.TextCellValue(item.tradingView), xls.TextCellValue(item.faraz),
        ]);
      }
      final bytes = workbook.save();
      if (bytes == null) { _say('ساخت فایل اکسل ناموفق بود.'); return; }
      final path = await FilePicker.platform.saveFile(
        dialogTitle: 'ذخیره خروجی لینک‌ها', fileName: 'linkhub_links.xlsx',
        type: FileType.custom, allowedExtensions: ['xlsx'],
        bytes: Uint8List.fromList(bytes));
      if (path != null) _say('فایل خروجی ذخیره شد.');
    } catch (e) { _say('خطا در ساخت فایل اکسل: $e'); }
  }

  void _settings() => Navigator.push(context, MaterialPageRoute<void>(
    builder: (_) => SettingsPage(count: links.length, onImport: _import, onExport: _export)));

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('LinkHub',
      style: TextStyle(fontWeight: FontWeight.bold)),
      actions: [IconButton(tooltip: 'تنظیمات', onPressed: _settings,
        icon: const Icon(Icons.settings_outlined)), const SizedBox(width: 8)]),
    floatingActionButton: FloatingActionButton.extended(
      onPressed: () => _edit(), icon: const Icon(Icons.add_link),
      label: const Text('ذخیره لینک')),
    body: loading ? const Center(child: CircularProgressIndicator()) :
      links.isEmpty ? Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
        const Icon(Icons.link, size: 52, color: Colors.blueGrey),
        const SizedBox(height: 12), const Text('هنوز لینکی ذخیره نکرده‌ای'),
        const SizedBox(height: 12),
        FilledButton(onPressed: () => _edit(), child: const Text('افزودن لینک')),
      ])) : Column(children: [
        Padding(padding: const EdgeInsets.all(16), child: Row(children: [
          const Text('لینک‌های ذخیره‌شده',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
          const Spacer(), Text('${links.length} لینک'),
        ])),
        Container(margin: const EdgeInsets.symmetric(horizontal: 12),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 11),
          decoration: BoxDecoration(color: const Color(0xFFECEFF4),
            borderRadius: BorderRadius.circular(10)),
          child: const Row(children: [
            Expanded(child: Text('نام لینک')),
            SizedBox(width: 58, child: Center(child: Text('TradingView'))),
            SizedBox(width: 58, child: Center(child: Text('Faraz'))),
            SizedBox(width: 38, child: Center(child: Text('بیشتر'))),
          ])),
        Expanded(child: ListView.separated(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 96),
          itemCount: links.length,
          separatorBuilder: (context, index) => const SizedBox(height: 8),
          itemBuilder: (ctx, i) {
            final item = links[i];
            return Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFE5E9EF))),
              child: Row(children: [
                Expanded(child: Text(item.name, maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w600))),
                IconButton(tooltip: 'بازکردن TradingView',
                  onPressed: () => _chooseBrowser(item.tradingView, 'TradingView'),
                  icon: const Icon(Icons.show_chart, color: Color(0xFF2962FF))),
                IconButton(tooltip: 'بازکردن Faraz.io',
                  onPressed: () => _chooseBrowser(item.faraz, 'Faraz.io'),
                  icon: const Icon(Icons.insights_outlined, color: Color(0xFF16836D))),
                PopupMenuButton<String>(tooltip: 'گزینه‌ها',
                  onSelected: (v) {
                    if (v == 'edit') _edit(index: i);
                    if (v == 'delete') _delete(i);
                  },
                  itemBuilder: (_) => const [
                    PopupMenuItem(value: 'edit', child: Text('ویرایش لینک')),
                    PopupMenuItem(value: 'delete', child: Text('حذف لینک')),
                  ]),
              ]),
            );
          },
        )),
      ]),
  );
}

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key, required this.count, required this.onImport, required this.onExport});
  final int count;
  final Future<void> Function() onImport, onExport;
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('تنظیمات')),
    body: ListView(padding: const EdgeInsets.all(16), children: [
      const Text('مدیریت اطلاعات',
        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17)),
      const SizedBox(height: 10),
      _SettingTile(icon: Icons.file_upload_outlined,
        title: 'واردکردن از فایل Excel',
        subtitle: 'لینک | نام لینک | trading view | Faraz', onTap: onImport),
      const SizedBox(height: 8),
      _SettingTile(icon: Icons.file_download_outlined,
        title: 'خروجی گرفتن در فایل Excel',
        subtitle: 'خروجی XLSX با چهار ستون مشخص‌شده', onTap: onExport),
      const SizedBox(height: 24),
      const Text('درباره برنامه',
        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17)),
      const SizedBox(height: 10),
      _SettingTile(icon: Icons.storage_outlined, title: 'ذخیره‌سازی محلی',
        subtitle: '$count لینک روی همین دستگاه ذخیره شده است.'),
      const SizedBox(height: 8),
      const _SettingTile(icon: Icons.info_outline, title: 'LinkHub',
        subtitle: 'مدیریت سبک لینک‌ها - نسخه 1.1.0'),
    ]),
  );
}

class _SettingTile extends StatelessWidget {
  const _SettingTile({required this.icon, required this.title, required this.subtitle, this.onTap});
  final IconData icon;
  final String title, subtitle;
  final Future<void> Function()? onTap;
  @override
  Widget build(BuildContext context) => Card(
    color: Colors.white,
    child: ListTile(leading: Icon(icon), title: Text(title), subtitle: Text(subtitle),
      trailing: onTap == null ? null : const Icon(Icons.chevron_left),
      onTap: onTap == null ? null : () => onTap!()),
  );
}

class BrowserPage extends StatefulWidget {
  const BrowserPage({super.key, required this.url});
  final String url;
  @override
  State<BrowserPage> createState() => _BrowserPageState();
}
class _BrowserPageState extends State<BrowserPage> {
  late final WebViewController web;
  late final TextEditingController address;
  bool loading = true, canBack = false;
  int progress = 0;

  @override
  void initState() {
    super.initState();
    address = TextEditingController(text: widget.url);
    web = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(NavigationDelegate(
        onPageStarted: (value) {
          if (!mounted) return;
          setState(() { loading = true; address.text = value; });
          _backState();
        },
        onProgress: (value) { if (mounted) setState(() => progress = value); },
        onPageFinished: (value) {
          if (!mounted) return;
          setState(() { loading = false; progress = 100; address.text = value; });
          _backState();
        },
        onWebResourceError: (_) { if (mounted) setState(() => loading = false); },
      ))
      ..loadRequest(Uri.parse(widget.url));
  }
  Future<void> _backState() async {
    final value = await web.canGoBack();
    if (mounted) setState(() => canBack = value);
  }
  Future<void> _go() async {
    final value = cleanUrl(address.text);
    if (value == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('آدرس واردشده معتبر نیست.')));
      return;
    }
    FocusScope.of(context).unfocus();
    await web.loadRequest(Uri.parse(value));
  }
  @override
  void dispose() { address.dispose(); super.dispose(); }
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('مرورگر داخلی'), actions: [
      IconButton(tooltip: 'بازگشت', onPressed: canBack ? () async {
        await web.goBack(); _backState();
      } : null, icon: const Icon(Icons.arrow_back)),
      IconButton(tooltip: 'بارگذاری مجدد', onPressed: () => web.reload(),
        icon: const Icon(Icons.refresh)),
      IconButton(tooltip: 'توقف بارگذاری',
        onPressed: loading ? () => web.runJavaScript('window.stop();') : null,
        icon: const Icon(Icons.close)),
    ]),
    body: Column(children: [
      Padding(padding: const EdgeInsets.fromLTRB(12, 0, 12, 8), child: Row(children: [
        Expanded(child: TextField(controller: address, textDirection: TextDirection.ltr,
          keyboardType: TextInputType.url, textInputAction: TextInputAction.go,
          onSubmitted: (_) => _go(),
          decoration: const InputDecoration(hintText: 'آدرس وب‌سایت',
            prefixIcon: Icon(Icons.lock_outline)))),
        const SizedBox(width: 8),
        IconButton.filled(onPressed: _go, icon: const Icon(Icons.arrow_forward)),
      ])),
      if (loading) LinearProgressIndicator(value: progress == 0 ? null : progress / 100),
      Expanded(child: WebViewWidget(controller: web)),
    ]),
  );
}
,
  ).hasMatch(host);

  if (host.isEmpty || !validHost || uri.port > 65535) {
    return null;
  }

  final labels = host.split('.');
  if (labels.any((label) =>
      label.isEmpty ||
      label.startsWith('-') ||
      label.endsWith('-'))) {
    return null;
  }

  return uri
      .replace(
        scheme: uri.scheme.toLowerCase(),
        host: host.toLowerCase(),
      )
      .toString();
}
String keyOf(String url) => Uri.parse(url).replace(fragment: '').toString();
String linkIdentity(SavedLink item) => [item.link, item.tradingView, item.faraz]
    .where((v) => v.isNotEmpty).map(keyOf).toSet().toList().join('|');

class LinkHubApp extends StatelessWidget {
  const LinkHubApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'LinkHub', debugShowCheckedModeBanner: false,
    theme: ThemeData(useMaterial3: true,
      colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF315B9A)),
      scaffoldBackgroundColor: const Color(0xFFF7F8FA)),
    builder: (context, child) => Directionality(
      textDirection: TextDirection.rtl, child: child ?? const SizedBox.shrink()),
    home: const HomePage(),
  );
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});
  @override
  State<HomePage> createState() => _HomePageState();
}
class _HomePageState extends State<HomePage> {
  static const storageKey = 'linkhub_links_v1';
  final links = <SavedLink>[];
  bool loading = true;

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    try {
      final raw = prefs.getString(storageKey);
      if (raw != null) {
        links.addAll((jsonDecode(raw) as List).map((e) =>
          SavedLink.fromJson(Map<String, dynamic>.from(e as Map))));
      }
    } catch (_) {}
    if (mounted) setState(() => loading = false);
  }
  Future<void> _save() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(storageKey, jsonEncode(links.map((e) => e.toJson()).toList()));
  }
  void _say(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }
  String? _optionalUrl(String value) => value.trim().isEmpty ? null : cleanUrl(value);

  Future<void> _edit({int? index}) async {
    final old = index == null ? null : links[index];
    final name = TextEditingController(text: old?.name ?? '');
    final link = TextEditingController(text: old?.link ?? '');
    final tv = TextEditingController(text: old?.tradingView ?? '');
    final faraz = TextEditingController(text: old?.faraz ?? '');
    final result = await showDialog<SavedLink>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(index == null ? 'ذخیره لینک' : 'ویرایش لینک'),
        content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: name, autofocus: true,
            decoration: const InputDecoration(labelText: 'نام لینک')),
          const SizedBox(height: 8),
          _urlField(link, 'لینک اصلی'),
          const SizedBox(height: 8),
          _urlField(tv, 'لینک TradingView'),
          const SizedBox(height: 8),
          _urlField(faraz, 'لینک Faraz.io'),
        ])),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('انصراف')),
          FilledButton(onPressed: () {
            final a = _optionalUrl(link.text);
            final b = _optionalUrl(tv.text);
            final c = _optionalUrl(faraz.text);
            final bad = (link.text.trim().isNotEmpty && a == null) ||
              (tv.text.trim().isNotEmpty && b == null) ||
              (faraz.text.trim().isNotEmpty && c == null);
            if (name.text.trim().isEmpty || bad || (a == null && b == null && c == null)) {
              ScaffoldMessenger.of(ctx).showSnackBar(const SnackBar(
                content: Text('نام را وارد کن و حداقل یک آدرس معتبر بنویس.')));
              return;
            }
            Navigator.pop(ctx, SavedLink(name: name.text.trim(),
              link: a ?? '', tradingView: b ?? '', faraz: c ?? ''));
          }, child: const Text('ذخیره')),
        ],
      ),
    );
    name.dispose(); link.dispose(); tv.dispose(); faraz.dispose();
    if (result == null || !mounted) return;
    final identity = linkIdentity(result);
    final duplicate = links.asMap().entries.any((e) =>
      e.key != index && linkIdentity(e.value) == identity);
    if (duplicate) { _say('این مجموعه آدرس قبلاً ذخیره شده است.'); return; }
    setState(() {
      if (index == null) { links.add(result); } else { links[index] = result; }
    });
    await _save();
    _say('اطلاعات لینک ذخیره شد.');
  }

  Widget _urlField(TextEditingController c, String label) => TextField(
    controller: c, keyboardType: TextInputType.url, textDirection: TextDirection.ltr,
    decoration: InputDecoration(labelText: label));

  Future<void> _delete(int index) async {
    final yes = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('حذف لینک'),
      content: Text('«${links[index].name}» حذف شود؟'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('انصراف')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('حذف')),
      ],
    ));
    if (yes != true || !mounted) return;
    setState(() => links.removeAt(index));
    await _save();
  }

  Future<void> _chooseBrowser(String url, String site) async {
    if (url.isEmpty) {
      _say('برای $site هنوز لینکی ثبت نشده است.');
      return;
    }
    final choice = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('لینک $site کجا باز شود؟',
              style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 10),
            ListTile(leading: const Icon(Icons.language),
              title: const Text('مرورگر داخلی برنامه'),
              onTap: () => Navigator.pop(ctx, 'internal')),
            ListTile(leading: const Icon(Icons.open_in_browser),
              title: const Text('مرورگر گوشی (Chrome)'),
              onTap: () => Navigator.pop(ctx, 'external')),
          ],
        ),
      )),
    );
    if (!mounted || choice == null) return;
    if (choice == 'internal') {
      Navigator.push(context, MaterialPageRoute<void>(builder: (_) => BrowserPage(url: url)));
    } else {
      await _openPhoneBrowser(url);
    }
  }

  Future<void> _openPhoneBrowser(String url) async {
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      try {
        await AndroidIntent(action: 'action_view', data: url,
          package: 'com.android.chrome').launch();
        return;
      } catch (_) {}
    }
    final opened = await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    if (!opened) _say('بازکردن لینک در مرورگر گوشی ممکن نشد.');
  }

  Future<void> _import() async {
    try {
      final picked = await FilePicker.platform.pickFiles(
        type: FileType.custom, allowedExtensions: ['xlsx'], withData: true);
      if (picked == null) return;
      final bytes = picked.files.single.bytes;
      if (bytes == null) { _say('فایل قابل خواندن نیست.'); return; }
      final workbook = xls.Excel.decodeBytes(bytes);
      if (workbook.tables.isEmpty) { _say('فایل اکسل خالی است.'); return; }
      final sheet = workbook.tables.values.first;
      final known = links.map(linkIdentity).toSet();
      final added = <SavedLink>[];
      var invalid = 0, duplicates = 0;
      for (var i = 0; i < sheet.rows.length; i++) {
        final row = sheet.rows[i];
        String cell(int col) => row.length <= col ? '' : (row[col]?.value?.toString().trim() ?? '');
        final rawLink = cell(0), rawName = cell(1), rawTv = cell(2), rawFaraz = cell(3);
        if (i == 0 && (rawLink.toLowerCase().contains('link') ||
            rawLink.contains('لینک') || rawName.contains('نام'))) {
          continue;
        }
        final a = _optionalUrl(rawLink), b = _optionalUrl(rawTv), c = _optionalUrl(rawFaraz);
        final bad = (rawLink.isNotEmpty && a == null) ||
          (rawTv.isNotEmpty && b == null) || (rawFaraz.isNotEmpty && c == null);
        if (rawName.isEmpty || bad || (a == null && b == null && c == null)) {
          invalid++; continue;
        }
        final item = SavedLink(name: rawName, link: a ?? '',
          tradingView: b ?? '', faraz: c ?? '');
        if (known.add(linkIdentity(item))) { added.add(item); } else { duplicates++; }
      }
      if (added.isNotEmpty) { setState(() => links.addAll(added)); await _save(); }
      _say('${added.length} لینک اضافه شد؛ '
        '$duplicates تکراری و $invalid ردیف نامعتبر نادیده گرفته شد.');
    } catch (e) { _say('خطا در خواندن فایل اکسل: $e'); }
  }

  Future<void> _export() async {
    if (links.isEmpty) {
      _say('هنوز لینکی برای خروجی وجود ندارد.');
      return;
    }
    try {
      final workbook = xls.Excel.createExcel();
      final sheet = workbook['لینک‌ها'];
      sheet.appendRow([
        xls.TextCellValue('لینک'), xls.TextCellValue('نام لینک'),
        xls.TextCellValue('trading view'), xls.TextCellValue('Faraz'),
      ]);
      for (final item in links) {
        sheet.appendRow([
          xls.TextCellValue(item.link), xls.TextCellValue(item.name),
          xls.TextCellValue(item.tradingView), xls.TextCellValue(item.faraz),
        ]);
      }
      final bytes = workbook.save();
      if (bytes == null) { _say('ساخت فایل اکسل ناموفق بود.'); return; }
      final path = await FilePicker.platform.saveFile(
        dialogTitle: 'ذخیره خروجی لینک‌ها', fileName: 'linkhub_links.xlsx',
        type: FileType.custom, allowedExtensions: ['xlsx'],
        bytes: Uint8List.fromList(bytes));
      if (path != null) _say('فایل خروجی ذخیره شد.');
    } catch (e) { _say('خطا در ساخت فایل اکسل: $e'); }
  }

  void _settings() => Navigator.push(context, MaterialPageRoute<void>(
    builder: (_) => SettingsPage(count: links.length, onImport: _import, onExport: _export)));

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('LinkHub',
      style: TextStyle(fontWeight: FontWeight.bold)),
      actions: [IconButton(tooltip: 'تنظیمات', onPressed: _settings,
        icon: const Icon(Icons.settings_outlined)), const SizedBox(width: 8)]),
    floatingActionButton: FloatingActionButton.extended(
      onPressed: () => _edit(), icon: const Icon(Icons.add_link),
      label: const Text('ذخیره لینک')),
    body: loading ? const Center(child: CircularProgressIndicator()) :
      links.isEmpty ? Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
        const Icon(Icons.link, size: 52, color: Colors.blueGrey),
        const SizedBox(height: 12), const Text('هنوز لینکی ذخیره نکرده‌ای'),
        const SizedBox(height: 12),
        FilledButton(onPressed: () => _edit(), child: const Text('افزودن لینک')),
      ])) : Column(children: [
        Padding(padding: const EdgeInsets.all(16), child: Row(children: [
          const Text('لینک‌های ذخیره‌شده',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
          const Spacer(), Text('${links.length} لینک'),
        ])),
        Container(margin: const EdgeInsets.symmetric(horizontal: 12),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 11),
          decoration: BoxDecoration(color: const Color(0xFFECEFF4),
            borderRadius: BorderRadius.circular(10)),
          child: const Row(children: [
            Expanded(child: Text('نام لینک')),
            SizedBox(width: 58, child: Center(child: Text('TradingView'))),
            SizedBox(width: 58, child: Center(child: Text('Faraz'))),
            SizedBox(width: 38, child: Center(child: Text('بیشتر'))),
          ])),
        Expanded(child: ListView.separated(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 96),
          itemCount: links.length,
          separatorBuilder: (context, index) => const SizedBox(height: 8),
          itemBuilder: (ctx, i) {
            final item = links[i];
            return Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFE5E9EF))),
              child: Row(children: [
                Expanded(child: Text(item.name, maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w600))),
                IconButton(tooltip: 'بازکردن TradingView',
                  onPressed: () => _chooseBrowser(item.tradingView, 'TradingView'),
                  icon: const Icon(Icons.show_chart, color: Color(0xFF2962FF))),
                IconButton(tooltip: 'بازکردن Faraz.io',
                  onPressed: () => _chooseBrowser(item.faraz, 'Faraz.io'),
                  icon: const Icon(Icons.insights_outlined, color: Color(0xFF16836D))),
                PopupMenuButton<String>(tooltip: 'گزینه‌ها',
                  onSelected: (v) {
                    if (v == 'edit') _edit(index: i);
                    if (v == 'delete') _delete(i);
                  },
                  itemBuilder: (_) => const [
                    PopupMenuItem(value: 'edit', child: Text('ویرایش لینک')),
                    PopupMenuItem(value: 'delete', child: Text('حذف لینک')),
                  ]),
              ]),
            );
          },
        )),
      ]),
  );
}

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key, required this.count, required this.onImport, required this.onExport});
  final int count;
  final Future<void> Function() onImport, onExport;
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('تنظیمات')),
    body: ListView(padding: const EdgeInsets.all(16), children: [
      const Text('مدیریت اطلاعات',
        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17)),
      const SizedBox(height: 10),
      _SettingTile(icon: Icons.file_upload_outlined,
        title: 'واردکردن از فایل Excel',
        subtitle: 'لینک | نام لینک | trading view | Faraz', onTap: onImport),
      const SizedBox(height: 8),
      _SettingTile(icon: Icons.file_download_outlined,
        title: 'خروجی گرفتن در فایل Excel',
        subtitle: 'خروجی XLSX با چهار ستون مشخص‌شده', onTap: onExport),
      const SizedBox(height: 24),
      const Text('درباره برنامه',
        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17)),
      const SizedBox(height: 10),
      _SettingTile(icon: Icons.storage_outlined, title: 'ذخیره‌سازی محلی',
        subtitle: '$count لینک روی همین دستگاه ذخیره شده است.'),
      const SizedBox(height: 8),
      const _SettingTile(icon: Icons.info_outline, title: 'LinkHub',
        subtitle: 'مدیریت سبک لینک‌ها - نسخه 1.1.0'),
    ]),
  );
}

class _SettingTile extends StatelessWidget {
  const _SettingTile({required this.icon, required this.title, required this.subtitle, this.onTap});
  final IconData icon;
  final String title, subtitle;
  final Future<void> Function()? onTap;
  @override
  Widget build(BuildContext context) => Card(
    color: Colors.white,
    child: ListTile(leading: Icon(icon), title: Text(title), subtitle: Text(subtitle),
      trailing: onTap == null ? null : const Icon(Icons.chevron_left),
      onTap: onTap == null ? null : () => onTap!()),
  );
}

class BrowserPage extends StatefulWidget {
  const BrowserPage({super.key, required this.url});
  final String url;
  @override
  State<BrowserPage> createState() => _BrowserPageState();
}
class _BrowserPageState extends State<BrowserPage> {
  late final WebViewController web;
  late final TextEditingController address;
  bool loading = true, canBack = false;
  int progress = 0;

  @override
  void initState() {
    super.initState();
    address = TextEditingController(text: widget.url);
    web = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(NavigationDelegate(
        onPageStarted: (value) {
          if (!mounted) return;
          setState(() { loading = true; address.text = value; });
          _backState();
        },
        onProgress: (value) { if (mounted) setState(() => progress = value); },
        onPageFinished: (value) {
          if (!mounted) return;
          setState(() { loading = false; progress = 100; address.text = value; });
          _backState();
        },
        onWebResourceError: (_) { if (mounted) setState(() => loading = false); },
      ))
      ..loadRequest(Uri.parse(widget.url));
  }
  Future<void> _backState() async {
    final value = await web.canGoBack();
    if (mounted) setState(() => canBack = value);
  }
  Future<void> _go() async {
    final value = cleanUrl(address.text);
    if (value == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('آدرس واردشده معتبر نیست.')));
      return;
    }
    FocusScope.of(context).unfocus();
    await web.loadRequest(Uri.parse(value));
  }
  @override
  void dispose() { address.dispose(); super.dispose(); }
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('مرورگر داخلی'), actions: [
      IconButton(tooltip: 'بازگشت', onPressed: canBack ? () async {
        await web.goBack(); _backState();
      } : null, icon: const Icon(Icons.arrow_back)),
      IconButton(tooltip: 'بارگذاری مجدد', onPressed: () => web.reload(),
        icon: const Icon(Icons.refresh)),
      IconButton(tooltip: 'توقف بارگذاری',
        onPressed: loading ? () => web.runJavaScript('window.stop();') : null,
        icon: const Icon(Icons.close)),
    ]),
    body: Column(children: [
      Padding(padding: const EdgeInsets.fromLTRB(12, 0, 12, 8), child: Row(children: [
        Expanded(child: TextField(controller: address, textDirection: TextDirection.ltr,
          keyboardType: TextInputType.url, textInputAction: TextInputAction.go,
          onSubmitted: (_) => _go(),
          decoration: const InputDecoration(hintText: 'آدرس وب‌سایت',
            prefixIcon: Icon(Icons.lock_outline)))),
        const SizedBox(width: 8),
        IconButton.filled(onPressed: _go, icon: const Icon(Icons.arrow_forward)),
      ])),
      if (loading) LinearProgressIndicator(value: progress == 0 ? null : progress / 100),
      Expanded(child: WebViewWidget(controller: web)),
    ]),
  );
}
