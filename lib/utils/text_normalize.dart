/// Name/title normalisation used to compare artists and de-duplicate songs
/// across sources (YouTube titles vs Deezer catalog names).
library;

const Map<String, String> _diacritics = {
  'á': 'a',
  'à': 'a',
  'â': 'a',
  'ä': 'a',
  'ã': 'a',
  'å': 'a',
  'é': 'e',
  'è': 'e',
  'ê': 'e',
  'ë': 'e',
  'í': 'i',
  'ì': 'i',
  'î': 'i',
  'ï': 'i',
  'ó': 'o',
  'ò': 'o',
  'ô': 'o',
  'ö': 'o',
  'õ': 'o',
  'ø': 'o',
  'ú': 'u',
  'ù': 'u',
  'û': 'u',
  'ü': 'u',
  'ñ': 'n',
  'ç': 'c',
  'ý': 'y',
  'ÿ': 'y',
  'ß': 'ss',
};

final RegExp _bracketed = RegExp(r'[\(\[][^\)\]]*[\)\]]');
final RegExp _nonAlphaNum = RegExp(r'[^a-z0-9 ]');
final RegExp _spaces = RegExp(r'\s+');

String _fold(String input) {
  final buffer = StringBuffer();
  for (final rune in input.toLowerCase().runes) {
    final char = String.fromCharCode(rune);
    buffer.write(_diacritics[char] ?? char);
  }
  return buffer.toString();
}

/// "The Beatles", "beatles", "Beatles (UK)" → "beatles";
/// "Oscar D'León" → "oscar dleon"; "Simon & Garfunkel" → "simon and garfunkel".
String normalizeArtistName(String name) {
  var value = _fold(name).replaceAll(_bracketed, ' ').replaceAll('&', ' and ');
  value = value.replaceAll("'", '').replaceAll(_nonAlphaNum, ' ');
  value = value.replaceAll(_spaces, ' ').trim();
  if (value.startsWith('the ')) {
    value = value.substring(4);
  }
  return value;
}

/// "Song (feat. X)", "Song - Remastered 2011", "Song [Live]" → "song".
String normalizeTitle(String title) {
  var value = _fold(title).replaceAll(_bracketed, ' ');
  final dash = value.indexOf(' - ');
  if (dash > 0) {
    value = value.substring(0, dash);
  }
  value = value.replaceAll("'", '').replaceAll(_nonAlphaNum, ' ');
  return value.replaceAll(_spaces, ' ').trim();
}
