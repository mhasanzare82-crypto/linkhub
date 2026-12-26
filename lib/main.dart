import 'dart:convert';
import 'dart:typed_data';
import 'package:android_intent_plus/android_intent.dart';
import 'package:excel/excel.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';

void main() => runApp(const LinkHubApp());

class SavedLink {
  const SavedLink(this.name, this.url);
  final String name;
  final String url;
  Map<String, String> toJson() => {'name': name, 'url': url};
  factory SavedLink.fromJson(Map<String, dynamic> map) =>
      SavedLink(map['name'].toString(), map['url'].toString());
}

String? cleanUrl(String input) {
  var value = input.trim();
  if (value.isEmpty) return null;
  if (!value.contains('://')) value = 'https://$value';
  final uri = Uri.tryParse(value);
  if (uri == null || !uri.hasAuthority || uri.host.isEmpty ||
      !['http', 'https'].contains(uri.scheme.toLowerCase())) return null;
  return uri.replace(scheme: uri.scheme.toLowerCase(), host: uri.host.toLowerCase()).toString();
}
String keyOf(String url) => Uri.parse(url).replace(fragment: '').toString();

class LinkHubApp extends StatelessWidget {
  const LinkHubApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'LinkHub',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(
      useMaterial3: true,
      colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF315B9A)),
      scaffoldBackgroundColor: const Color(0xFFF7F8FA),
    ),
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
        links.addAll((jsonDecode(raw) as List).map(
          (e) => SavedLink.fromJson(Map<String, dynamic>.from(e as Map))));
      }
    } catch (_) {}
    if (mounted) setState(() => loading = false);
  }
  Future<void> _save() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(storageKey, jsonEncode(links.map((e) => e.toJson()).toList()));
  }
  void _say(String value) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(value)));
  }

  Future<void> _edit({int? index}) async {
    final name = TextEditingController(text: index == null ? '' : links[index].name);
    final url = TextEditingController(text: index == null ? '' : links[index].url);
    final result = await showDialog<SavedLink>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(index == null ? 'ذخیره لینک' : 'ویرایش لینک'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: name, autofocus: true,
            decoration: const InputDecoration(labelText: 'نام لینک')),
          const SizedBox(height: 12),
          TextField(controller: url, keyboardType: TextInputType.url,
            textDirection: TextDirection.ltr,
            decoration: const InputDecoration(labelText: 'آدرس لینک')),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('انصراف')),
          FilledButton(onPressed: () {
            final normalized = cleanUrl(url.text);
            if (name.text.trim().isEmpty || normalized == null) {
              ScaffoldMessenger.of(ctx).showSnackBar(
                const SnackBar(content: Text('نام و آدرس معتبر را وارد کن.')));
              return;
            }
            Navigator.pop(ctx, SavedLink(name.text.trim(), normalized));
          }, child: const Text('ذخیره')),
        ],
      ),
    );
    name.dispose(); url.dispose();
    if (result == null || !mounted) return;
    final old = index == null ? '' : links[index].url;
    if (links.any((e) => keyOf(e.url) == keyOf(result.url) && e.url != old)) {
      _say('این آدرس قبلاً ذخیره شده است.'); return;
    }
    setState(() {
      if (index == null) { links.add(result); } else { links[index] = result; }
    });
    await _save();
    _say('اطلاعات لینک ذخیره شد.');
  }

  Future<void> _delete(int index) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('حذف لینک'),
        content: Text('«' + links[index].name + '» حذف شود؟'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('انصراف')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('حذف')),
        ],
      ));
    if (yes != true || !mounted) return;
    setState(() => links.removeAt(index)); await _save();
  }

  Future<void> _chrome(SavedLink link) async {
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      try {
        await AndroidIntent(action: 'action_view', data: link.url,
          package: 'com.android.chrome').launch();
        return;
      } catch (_) {}
    }
    if (!await launchUrl(Uri.parse(link.url), mode: LaunchMode.externalApplication)) {
      _say('بازکردن لینک ممکن نشد.');
    }
  }

  Future<void> _import() async {
    try {
      final picked = await FilePicker.platform.pickFiles(
        type: FileType.custom, allowedExtensions: ['xlsx'], withData: true);
      if (picked == null) return;
      final bytes = picked.files.single.bytes;
      if (bytes == null) { _say('فایل قابل خواندن نیست.'); return; }
      final book = Excel.decodeBytes(bytes);
      if (book.tables.isEmpty) { _say('فایل اکسل خالی است.'); return; }
      final sheet = book.tables.values.first;
      final known = links.map((e) => keyOf(e.url)).toSet();
      final added = <SavedLink>[];
      var invalid = 0;
      for (var i = 0; i < sheet.rows.length; i++) {
        final row = sheet.rows[i];
        if (row.length < 2) continue;
        final rawUrl = row[0]?.value?.toString().trim() ?? '';
        final rawName = row[1]?.value?.toString().trim() ?? '';
        if (i == 0 && (rawUrl.contains('لینک') || rawUrl.toLowerCase().contains('url'))) continue;
        final normalized = cleanUrl(rawUrl);
        if (normalized == null || rawName.isEmpty) { invalid++; continue; }
        if (known.add(keyOf(normalized))) added.add(SavedLink(rawName, normalized));
      }
      if (added.isNotEmpty) { setState(() => links.addAll(added)); await _save(); }
      _say(added.length.toString() + ' لینک جدید اضافه شد؛ ' +
        invalid.toString() + ' ردیف نامعتبر نادیده گرفته شد.');
    } catch (e) { _say('خطا در خواندن فایل: $e'); }
  }

  Future<void> _export() async {
    if (links.isEmpty) { _say('هنوز لینکی برای خروجی وجود ندارد.'); return; }
    try {
      final book = Excel.createExcel();
      final sheet = book['لینک‌ها'];
      sheet.appendRow([TextCellValue('لینک'), TextCellValue('نام لینک')]);
      for (final link in links) {
        sheet.appendRow([TextCellValue(link.url), TextCellValue(link.name)]);
      }
      final bytes = book.save();
      if (bytes == null) { _say('ساخت فایل اکسل ناموفق بود.'); return; }
      final path = await FilePicker.platform.saveFile(
        dialogTitle: 'ذخیره خروجی لینک‌ها',
        fileName: 'linkhub_links.xlsx',
        type: FileType.custom, allowedExtensions: ['xlsx'],
        bytes: Uint8List.fromList(bytes));
      if (path != null) _say('فایل خروجی ذخیره شد.');
    } catch (e) { _say('خطا در ساخت فایل اکسل: $e'); }
  }

  void _settings() => Navigator.push(context, MaterialPageRoute<void>(
    builder: (_) => SettingsPage(count: links.length, onImport: _import, onExport: _export)));

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('LinkHub', style: TextStyle(fontWeight: FontWeight.bold)),
      actions: [IconButton(tooltip: 'تنظیمات', onPressed: _settings,
        icon: const Icon(Icons.settings_outlined)), const SizedBox(width: 8)]),
    floatingActionButton: FloatingActionButton.extended(
      onPressed: () => _edit(), icon: const Icon(Icons.add_link), label: const Text('ذخیره لینک')),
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
          const Spacer(), Text(links.length.toString() + ' لینک'),
        ])),
        Container(margin: const EdgeInsets.symmetric(horizontal: 12), padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(color: const Color(0xFFECEFF4),
            borderRadius: BorderRadius.circular(10)),
          child: const Row(children: [
            Expanded(child: Text('نام لینک')),
            SizedBox(width: 48, child: Center(child: Text('Chrome'))),
            SizedBox(width: 48, child: Center(child: Text('داخلی'))),
            SizedBox(width: 34, child: Center(child: Text('بیشتر'))),
          ])),
        Expanded(child: ListView.separated(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 96),
          itemCount: links.length,
          separatorBuilder: (_, __) => const SizedBox(height: 8),
          itemBuilder: (ctx, i) {
            final link = links[i];
            return Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFE5E9EF))),
              child: Row(children: [
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(link.name, maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w600)),
                  Text(link.url, maxLines: 1, overflow: TextOverflow.ellipsis,
                    textDirection: TextDirection.ltr,
                    style: const TextStyle(fontSize: 11, color: Colors.blueGrey)),
                ])),
                IconButton(tooltip: 'بازکردن در Chrome', onPressed: () => _chrome(link),
                  icon: const Icon(Icons.public)),
                IconButton(tooltip: 'مرورگر داخلی',
                  onPressed: () => Navigator.push(context, MaterialPageRoute<void>(
                    builder: (_) => BrowserPage(url: link.url))),
                  icon: const Icon(Icons.language, color: Color(0xFF27836A))),
                PopupMenuButton<String>(onSelected: (v) {
                  if (v == 'edit') _edit(index: i);
                  if (v == 'delete') _delete(i);
                }, itemBuilder: (_) => const [
                  PopupMenuItem(value: 'edit', child: Text('ویرایش نام لینک')),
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
  final Future<void> Function() onImport;
  final Future<void> Function() onExport;
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('تنظیمات')),
    body: ListView(padding: const EdgeInsets.all(16), children: [
      const Text('مدیریت اطلاعات', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17)),
      const SizedBox(height: 10),
      _SettingTile(icon: Icons.file_upload_outlined, title: 'واردکردن از فایل Excel',
        subtitle: 'ستون اول: لینک | ستون دوم: نام لینک', onTap: onImport),
      const SizedBox(height: 8),
      _SettingTile(icon: Icons.file_download_outlined, title: 'خروجی گرفتن در فایل Excel',
        subtitle: 'ساخت فایل XLSX از لینک‌های ذخیره‌شده', onTap: onExport),
      const SizedBox(height: 24),
      const Text('درباره برنامه', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17)),
      const SizedBox(height: 10),
      _SettingTile(icon: Icons.storage_outlined, title: 'ذخیره‌سازی محلی',
        subtitle: count.toString() + ' لینک روی همین دستگاه ذخیره شده است.'),
      const SizedBox(height: 8),
      const _SettingTile(icon: Icons.info_outline, title: 'LinkHub',
        subtitle: 'مدیریت سبک لینک‌ها - نسخه 1.0.0'),
    ]),
  );
}

class _SettingTile extends StatelessWidget {
  const _SettingTile({required this.icon, required this.title, required this.subtitle, this.onTap});
  final IconData icon;
  final String title;
  final String subtitle;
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
          setState(() { loading = true; address.text = value; }); _backState();
        },
        onProgress: (value) { if (mounted) setState(() => progress = value); },
        onPageFinished: (value) {
          if (!mounted) return;
          setState(() { loading = false; progress = 100; address.text = value; }); _backState();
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
        const SnackBar(content: Text('آدرس واردشده معتبر نیست.'))); return;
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
