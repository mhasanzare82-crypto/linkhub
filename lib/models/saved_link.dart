import 'package:flutter/material.dart';

enum LinkAccent { green, red, purple }

extension LinkAccentStyle on LinkAccent {
  Color get color => switch (this) {
    LinkAccent.green => const Color(0xFF219653),
    LinkAccent.red => const Color(0xFFEB5757),
    LinkAccent.purple => const Color(0xFF8E44AD),
  };

  String get storageValue => name;

  static LinkAccent fromStorage(Object? value) => LinkAccent.values.firstWhere(
    (item) => item.name == value,
    orElse: () => LinkAccent.green,
  );
}

class SavedLink {
  const SavedLink({
    required this.id,
    required this.name,
    this.link = '',
    this.tradingView = '',
    this.faraz = '',
    this.information = '',
    this.isPinned = false,
    this.accent = LinkAccent.green,
  });

  final String id;
  final String name;
  final String link;
  final String tradingView;
  final String faraz;
  final String information;
  final bool isPinned;
  final LinkAccent accent;

  SavedLink copyWith({
    String? name,
    String? link,
    String? tradingView,
    String? faraz,
    String? information,
    bool? isPinned,
    LinkAccent? accent,
  }) => SavedLink(
    id: id,
    name: name ?? this.name,
    link: link ?? this.link,
    tradingView: tradingView ?? this.tradingView,
    faraz: faraz ?? this.faraz,
    information: information ?? this.information,
    isPinned: isPinned ?? this.isPinned,
    accent: accent ?? this.accent,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'link': link,
    'tradingView': tradingView,
    'faraz': faraz,
    'information': information,
    'isPinned': isPinned,
    'accent': accent.storageValue,
  };

  factory SavedLink.fromJson(
    Map<String, dynamic> map, {
    required String fallbackId,
  }) => SavedLink(
    id: (map['id'] ?? fallbackId).toString(),
    name: (map['name'] ?? '').toString(),
    link: (map['link'] ?? map['url'] ?? '').toString(),
    tradingView: (map['tradingView'] ?? map['trading_view'] ?? '').toString(),
    faraz: (map['faraz'] ?? '').toString(),
    information: (map['information'] ?? '').toString(),
    isPinned: map['isPinned'] == true,
    accent: LinkAccentStyle.fromStorage(map['accent']),
  );
}
