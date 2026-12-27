import 'package:flutter_test/flutter_test.dart';
import 'package:linkhub/models/saved_link.dart';
import 'package:linkhub/utils/url_tools.dart';

void main() {
  group('LinkHub URL handling', () {
    test('adds HTTPS when a scheme is omitted', () {
      expect(cleanUrl('example.com'), 'https://example.com');
    });

    test('normalizes scheme and host casing', () {
      expect(
        cleanUrl('HTTPS://Example.COM/path'),
        'https://example.com/path',
      );
    });

    test('rejects unsupported schemes and malformed addresses', () {
      expect(cleanUrl('ftp://example.com'), isNull);
      expect(cleanUrl('javascript:alert(1)'), isNull);
      expect(cleanUrl('not a url'), isNull);
      expect(cleanUrl('https://bad host.com'), isNull);
      expect(cleanUrl('https://-invalid.com'), isNull);
      expect(cleanUrl('https://example..com'), isNull);
      expect(cleanUrl(''), isNull);
    });

    test('duplicate identity ignores URL fragments', () {
      final first = linkIdentity(
        tradingView: 'https://tradingview.com/chart#one',
        faraz: 'https://faraz.io/market',
      );
      final second = linkIdentity(
        tradingView: 'https://tradingview.com/chart#two',
        faraz: 'https://faraz.io/market',
      );
      expect(first, second);
    });
  });

  test('Information URL participates in duplicate identity', () {
    final first = linkIdentity(
      tradingView: '',
      faraz: '',
      information: 'https://example.com/info',
    );
    final second = linkIdentity(
      tradingView: '',
      faraz: '',
      information: 'https://example.com/other',
    );
    expect(first, isNot(second));
  });

  test('legacy main URL is ignored when reading saved data', () {
    final item = SavedLink.fromJson(
      {'name': 'Old link', 'url': 'https://example.com'},
      fallbackId: 'legacy-1',
    );
    expect(item.id, 'legacy-1');
    expect(item.link, isEmpty);
    expect(item.tradingView, isEmpty);
    expect(item.faraz, isEmpty);
    expect(item.information, isEmpty);
    expect(item.isPinned, isFalse);
  });

  test('serialization retains preferences but excludes the main URL', () {
    final item = SavedLink(
      id: 'link-1',
      name: 'Gold',
      link: 'https://example.com',
      tradingView: 'https://tradingview.com/chart',
      faraz: 'https://faraz.io/chart',
      information: 'https://example.com/info',
      isPinned: true,
      accent: LinkAccent.purple,
    );
    final json = item.toJson();
    expect(json.containsKey('link'), isFalse);

    final restored = SavedLink.fromJson(
      json,
      fallbackId: 'fallback',
    );
    expect(restored.id, item.id);
    expect(restored.name, item.name);
    expect(restored.link, isEmpty);
    expect(restored.tradingView, item.tradingView);
    expect(restored.faraz, item.faraz);
    expect(restored.information, item.information);
    expect(restored.isPinned, isTrue);
    expect(restored.accent, LinkAccent.purple);
  });
  test('company symbol and LBank URL survive local serialization', () {
    final item = SavedLink(
      id: 'company-1',
      name: 'Bitcoin',
      symbol: 'BTC',
      lbankUrl: 'https://www.lbank.com/futures/BTC',
      tradingView: 'https://www.tradingview.com/chart',
      faraz: 'https://faraz.io',
    );
    final restored = SavedLink.fromJson(item.toJson(), fallbackId: 'fallback');
    expect(restored.symbol, 'BTC');
    expect(restored.lbankUrl, 'https://www.lbank.com/futures/BTC');
    expect(restored.tradingView, item.tradingView);
    expect(restored.faraz, item.faraz);
  });

}
