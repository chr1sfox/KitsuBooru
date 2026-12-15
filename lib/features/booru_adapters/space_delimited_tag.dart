final _tagWhitespace = RegExp(r'\s+');

/// Converts one known tag to a token for a whitespace-delimited query.
String normalizeSpaceDelimitedTag(String tag) =>
    tag.trim().replaceAll(_tagWhitespace, '_');
