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
        link: '',
        tradingView: 'https://tradingview.com/chart#one',
        faraz: 'https://faraz.io/market',
      );
      final second = linkIdentity(
        link: '',
        tradingView: 'https://tradingview.com/chart#two',
        faraz: 'https://faraz.io/market',
      );
      expect(first, second);
    });
  });

  test('Information URL participates in duplicate identity', () {
    final first = linkIdentity(
      link: 'https://example.com',
      tradingView: '',
      faraz: '',
      information: 'https://example.com/info',
    );
    final second = linkIdentity(
      link: 'https://example.com',
      tradingView: '',
      faraz: '',
      information: 'https://example.com/other',
    );
    expect(first, isNot(second));
  });

  test('legacy data migrates from the old url field', () {
    final item = SavedLink.fromJson(
      {'name': 'Old link', 'url': 'https://example.com'},
      fallbackId: 'legacy-1',
    );
    expect(item.id, 'legacy-1');
    expect(item.link, 'https://example.com');
    expect(item.tradingView, isEmpty);
    expect(item.faraz, isEmpty);
    expect(item.information, isEmpty);
    expect(item.isPinned, isFalse);
  });

  test('serialization retains pin and accent preferences', () {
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
    final restored = SavedLink.fromJson(
      item.toJson(),
      fallbackId: 'fallback',
    );
    expect(restored.id, item.id);
    expect(restored.name, item.name);
    expect(restored.link, item.link);
    expect(restored.tradingView, item.tradingView);
    expect(restored.faraz, item.faraz);
    expect(restored.information, item.information);
    expect(restored.isPinned, isTrue);
    expect(restored.accent, LinkAccent.purple);
  });
}
