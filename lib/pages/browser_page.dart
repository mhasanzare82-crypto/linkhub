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
            address.text = value;
          });
          _backState();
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
          _backState();
        },
        onWebResourceError: (_) {
          if (mounted) setState(() => loading = false);
        },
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
        const SnackBar(content: Text('آدرس واردشده معتبر نیست.')),
      );
      return;
    }
    FocusScope.of(context).unfocus();
    await web.loadRequest(Uri.parse(value));
  }

  @override
  void dispose() {
    address.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('مرورگر داخلی'),
      actions: [
        IconButton(
          tooltip: 'بازگشت',
          onPressed: canBack ? () async {
            await web.goBack();
            _backState();
          } : null,
          icon: const Icon(Icons.arrow_back),
        ),
        IconButton(
          tooltip: 'بارگذاری مجدد',
          onPressed: () => web.reload(),
          icon: const Icon(Icons.refresh),
        ),
        IconButton(
          tooltip: 'توقف بارگذاری',
          onPressed: loading
            ? () => web.runJavaScript('window.stop();')
            : null,
          icon: const Icon(Icons.close),
        ),
      ],
    ),
    body: Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: address,
                  textDirection: TextDirection.ltr,
                  keyboardType: TextInputType.url,
                  textInputAction: TextInputAction.go,
                  onSubmitted: (_) => _go(),
                  decoration: const InputDecoration(
                    hintText: 'آدرس وب‌سایت',
                    prefixIcon: Icon(Icons.lock_outline),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              IconButton.filled(
                onPressed: _go,
                icon: const Icon(Icons.arrow_forward),
              ),
            ],
          ),
        ),
        if (loading)
          LinearProgressIndicator(
            value: progress == 0 ? null : progress / 100,
          ),
        Expanded(child: WebViewWidget(controller: web)),
      ],
    ),
  );
}
