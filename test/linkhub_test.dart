import 'package:flutter_test/flutter_test.dart';
import 'package:linkhub/main.dart';

void main() {
  group('LinkHub URL handling', () {
    test('adds HTTPS when a scheme is omitted', () {
      expect(cleanUrl('example.com'), 'https://example.com');
    });
    test('normalizes scheme and host casing', () {
      expect(cleanUrl('HTTPS://Example.COM/path'), 'https://example.com/path');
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
      const first = SavedLink(name: 'Chart',
        tradingView: 'https://tradingview.com/chart#one', faraz: 'https://faraz.io/market');
      const second = SavedLink(name: 'Chart',
        tradingView: 'https://tradingview.com/chart#two', faraz: 'https://faraz.io/market');
      expect(linkIdentity(first), linkIdentity(second));
    });
  });
  test('legacy data migrates from the old url field', () {
    final item = SavedLink.fromJson({'name': 'Old link', 'url': 'https://example.com'});
    expect(item.link, 'https://example.com');
    expect(item.tradingView, isEmpty);
    expect(item.faraz, isEmpty);
  });
  test('new link serialization retains all four fields', () {
    const item = SavedLink(name: 'Gold', link: 'https://example.com',
      tradingView: 'https://tradingview.com/chart', faraz: 'https://faraz.io/chart');
    final restored = SavedLink.fromJson(item.toJson());
    expect(restored.name, item.name);
    expect(restored.link, item.link);
    expect(restored.tradingView, item.tradingView);
    expect(restored.faraz, item.faraz);
  });
}
