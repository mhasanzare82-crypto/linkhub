import 'package:flutter/material.dart';
import '../models/saved_link.dart';
import '../services/secure_credential_store.dart';

class LinkInfoDialog extends StatelessWidget {
  const LinkInfoDialog({
    super.key,
    required this.link,
    required this.credentials,
  });

  final SavedLink link;
  final Map<String, SiteCredentials> credentials;

  @override
  Widget build(BuildContext context) {
    final entries = <(String, String)>[
      ('لینک اصلی', link.link),
      ('TradingView', link.tradingView),
      ('Faraz', link.faraz),
    ];
    return AlertDialog(
      title: Text(link.name),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ...entries.where((entry) => entry.$2.isNotEmpty).map((entry) =>
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(entry.$1,
                      style: const TextStyle(fontWeight: FontWeight.w700)),
                    const SizedBox(height: 3),
                    SelectableText(entry.$2,
                      textDirection: TextDirection.ltr),
                    Text(
                      credentials[entry.$1 == 'TradingView'
                        ? 'tradingView'
                        : entry.$1 == 'Faraz' ? 'faraz' : 'main']?.isEmpty == false
                        ? 'اطلاعات ورود ذخیره شده است'
                        : 'اطلاعات ورود ثبت نشده است',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              )),
            Row(
              children: [
                const Text('وضعیت پین: '),
                Text(link.isPinned ? 'پین‌شده' : 'عادی'),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                const Text('رنگ اختصاصی: '),
                Container(
                  width: 14,
                  height: 14,
                  decoration: BoxDecoration(
                    color: link.accent.color,
                    shape: BoxShape.circle,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('بستن'),
        ),
      ],
    );
  }
}
