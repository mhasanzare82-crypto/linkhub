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
      expect(cleanUrl('not a url'), isNull);
      expect(cleanUrl(''), isNull);
    });

    test('duplicate key ignores URL fragments', () {
      expect(keyOf('https://example.com/page#first'),
          keyOf('https://example.com/page#second'));
    });
  });

  test('saved link serializes and restores its two fields', () {
    const original = SavedLink('Example', 'https://example.com');
    final restored = SavedLink.fromJson(original.toJson());
    expect(restored.name, original.name);
    expect(restored.url, original.url);
  });
}
