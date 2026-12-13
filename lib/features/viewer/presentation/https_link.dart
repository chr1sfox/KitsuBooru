Uri? httpsLink(String? raw) {
  final uri = Uri.tryParse(raw?.trim() ?? '');
  if (uri == null ||
      uri.scheme != 'https' ||
      uri.host.isEmpty ||
      uri.userInfo.isNotEmpty ||
      uri.authority.contains('@')) return null;
  return uri;
}
