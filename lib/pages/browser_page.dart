import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';
import '../utils/url_tools.dart';

class BrowserPage extends StatefulWidget {
  const BrowserPage({super.key, required this.url});
  final String url;

  @override
  State<BrowserPage> createState() => _BrowserPageState();
}

class _BrowserPageState extends State<BrowserPage> {
  late final WebViewController web;
  late final TextEditingController address;
  bool loading = true;
  bool canBack = false;
  bool canForward = false;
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
          setState(() {
            loading = true;
            progress = 0;
            address.text = value;
          });
          _updateNavigationState();
        },
        onProgress: (value) {
          if (mounted) setState(() => progress = value);
        },
        onPageFinished: (value) {
          if (!mounted) return;
          setState(() {
            loading = false;
            progress = 100;
            address.text = value;
          });
          _updateNavigationState();
        },
        onWebResourceError: (_) {
          if (mounted) setState(() => loading = false);
        },
      ))
      ..loadRequest(Uri.parse(widget.url));
  }

  Future<void> _updateNavigationState() async {
    final results = await Future.wait([
      web.canGoBack(),
      web.canGoForward(),
    ]);
    if (!mounted) return;
    setState(() {
      canBack = results[0];
      canForward = results[1];
    });
  }

  Future<void> _goBack() async {
    if (!canBack) return;
    await web.goBack();
    _updateNavigationState();
  }

  Future<void> _goForward() async {
    if (!canForward) return;
    await web.goForward();
    _updateNavigationState();
  }

  Future<void> _go() async {
    final value = cleanUrl(address.text);
    if (value == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('آدرس واردشده معتبر نیست.')),
      );
      return;
    }
    FocusScope.of(context).unfocus();
    await web.loadRequest(Uri.parse(value));
  }

  Widget _compactAction({
    required String tooltip,
    required IconData icon,
    required VoidCallback? onPressed,
  }) {
    return IconButton(
      tooltip: tooltip,
      visualDensity: VisualDensity.compact,
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints.tightFor(width: 34, height: 40),
      onPressed: onPressed,
      icon: Icon(icon, size: 19),
    );
  }

  @override
  void dispose() {
    address.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      automaticallyImplyLeading: false,
      titleSpacing: 4,
      leadingWidth: 36,
      leading: _compactAction(
        tooltip: 'بستن مرورگر',
        icon: Icons.close,
        onPressed: () => Navigator.of(context).maybePop(),
      ),
      title: TextField(
        controller: address,
        textDirection: TextDirection.ltr,
        keyboardType: TextInputType.url,
        textInputAction: TextInputAction.go,
        onSubmitted: (_) => _go(),
        style: const TextStyle(fontSize: 14),
        decoration: InputDecoration(
          hintText: 'آدرس صفحه',
          hintStyle: const TextStyle(fontSize: 13),
          isDense: true,
          filled: true,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 10,
            vertical: 9,
          ),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(9),
            borderSide: BorderSide.none,
          ),
          suffixIconConstraints: const BoxConstraints(
            minWidth: 34,
            minHeight: 36,
          ),
          suffixIcon: IconButton(
            tooltip: 'رفتن به آدرس',
            visualDensity: VisualDensity.compact,
            padding: EdgeInsets.zero,
            onPressed: _go,
            icon: const Icon(Icons.arrow_forward, size: 18),
          ),
        ),
      ),
      actions: [
        _compactAction(
          tooltip: 'صفحه قبلی',
          icon: Icons.arrow_back,
          onPressed: canBack ? _goBack : null,
        ),
        _compactAction(
          tooltip: 'صفحه بعدی',
          icon: Icons.arrow_forward,
          onPressed: canForward ? _goForward : null,
        ),
        _compactAction(
          tooltip: loading ? 'توقف بارگذاری' : 'بارگذاری مجدد',
          icon: loading ? Icons.stop : Icons.refresh,
          onPressed: loading
              ? () => web.runJavaScript('window.stop();')
              : () => web.reload(),
        ),
        const SizedBox(width: 2),
      ],
    ),
    body: Column(
      children: [
        if (loading)
          LinearProgressIndicator(
            value: progress == 0 ? null : progress / 100,
          ),
        Expanded(child: WebViewWidget(controller: web)),
      ],
    ),
  );
}
