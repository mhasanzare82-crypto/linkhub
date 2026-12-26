String? cleanUrl(String input) {
  final value = input.trim();
  if (value.isEmpty || value.contains(RegExp(r'\s'))) return null;

  final hasExplicitScheme =
      RegExp(r'^[a-zA-Z][a-zA-Z0-9+.-]*:').hasMatch(value);
  final candidate = hasExplicitScheme ? value : 'https://$value';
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
    if (uri.hasPort && (uri.port < 1 || uri.port > 65535)) return null;
  } on FormatException {
    return null;
  }

  return uri.replace(
    scheme: uri.scheme.toLowerCase(),
    host: host.toLowerCase(),
  ).toString();
}

String keyOf(String url) =>
    Uri.parse(url).replace(fragment: '').toString();

String linkIdentity({
  required String link,
  required String tradingView,
  required String faraz,
  String information = '',
}) => [link, tradingView, faraz, information]
    .where((value) => value.isNotEmpty)
    .map(keyOf)
    .toSet()
    .toList()
    .join('|');
