const _accents = {
  'à': 'a', 'â': 'a', 'ä': 'a', 'á': 'a', 'ã': 'a', 'ç': 'c', 'é': 'e', 'è': 'e', 'ê': 'e', 'ë': 'e', //
  'î': 'i',
  'ï': 'i',
  'í': 'i',
  'ô': 'o',
  'ö': 'o',
  'ó': 'o',
  'ù': 'u',
  'û': 'u',
  'ü': 'u',
  'ú': 'u',
  'ñ': 'n',
  'œ': 'oe',
};

/// Minuscules, sans accent ni ponctuation, pour comparer et chercher. Le japonais reste intact.
String fold(String s) {
  final out = StringBuffer();
  var gap = false;
  for (final rune in s.toLowerCase().runes) {
    final char = String.fromCharCode(rune);
    final plain = _accents[char] ?? char;
    final keep = rune > 0x2FFF || RegExp(r'^[a-z0-9δ]+$').hasMatch(plain);
    if (!keep) {
      gap = true;
      continue;
    }
    if (gap && out.isNotEmpty) out.write(' ');
    gap = false;
    out.write(plain);
  }
  return out.toString();
}

/// `044` et `44` sont la même carte ; `GG19` reste `gg19`.
String foldNumber(String s) {
  final match = RegExp(r'^([a-z]*)0*(\d+)([a-z]*)$').firstMatch(s.trim().toLowerCase());
  return match == null ? s.trim().toLowerCase() : '${match[1]}${match[2]}${match[3]}';
}

String euros(double value) {
  final cents = (value * 100).round();
  final whole = (cents ~/ 100).toString().replaceAllMapped(RegExp(r'(?<=\d)(?=(\d{3})+$)'), (_) => '\u202F');
  final rest = cents % 100;
  return rest == 0 ? '$whole\u00A0€' : '$whole,${rest.toString().padLeft(2, '0')}\u00A0€';
}

/// Accepte « 12,5 », « 12.50 € » ; vide ou illisible = null.
double? parsePrice(String s) {
  final value = double.tryParse(s.replaceAll(RegExp(r'[€\s\u00A0\u202F]'), '').replaceAll(',', '.'));
  return value == null || value < 0 || !value.isFinite ? null : value;
}

/// « 1 classeur », « 3 classeurs ».
String count(int n, String word) => '$n ${n < 2 ? word : '${word}s'}';

/// « +4,50 € depuis l'achat (+30 %) », ou une baisse avec un signe moins.
String gap(double diff, double paid) {
  final sign = diff > 0.005
      ? '+'
      : diff < -0.005
      ? '−'
      : '';
  final percent = paid > 0 ? ' ($sign${(diff.abs() / paid * 100).round()} %)' : '';
  return '$sign${euros(diff.abs())} depuis l’achat$percent';
}

const _months = [
  'janvier',
  'février',
  'mars',
  'avril',
  'mai',
  'juin',
  'juillet',
  'août',
  'septembre',
  'octobre',
  'novembre',
  'décembre',
];

/// « 16 décembre 2000 ».
String longDate(DateTime date) => '${date.day} ${_months[date.month - 1]} ${date.year}';
