import 'package:material_ui/material_ui.dart';

/// A set of carefully chosen cover color pairs that look like real book covers.
const _coverPalettes = <(Color, Color)>[
  (Color(0xFF1565C0), Color(0xFF42A5F5)), // deep blue
  (Color(0xFF00695C), Color(0xFF4DB6AC)), // teal
  (Color(0xFF4527A0), Color(0xFF7E57C2)), // deep purple
  (Color(0xFFC62828), Color(0xFFEF5350)), // red
  (Color(0xFF283593), Color(0xFF5C6BC0)), // indigo
  (Color(0xFF2E7D32), Color(0xFF66BB6A)), // green
  (Color(0xFFE65100), Color(0xFFFF8A65)), // deep orange
  (Color(0xFF4E342E), Color(0xFF8D6E63)), // brown
  (Color(0xFF37474F), Color(0xFF78909C)), // blue-grey
  (Color(0xFF880E4F), Color(0xFFEC407A)), // pink
  (Color(0xFF006064), Color(0xFF4DD0E1)), // cyan
  (Color(0xFF33691E), Color(0xFF8BC34A)), // light green
  (Color(0xFF311B92), Color(0xFF9575CD)), // purple
  (Color(0xFFBF360C), Color(0xFFFF7043)), // orange
  (Color(0xFF01579B), Color(0xFF29B6F6)), // light blue
  (Color(0xFF1B5E20), Color(0xFF43A047)), // forest
];

/// Returns a consistent gradient pair for a book based on its title.
(Color, Color) coverColors(String title) {
  var hash = 0;
  for (final c in title.codeUnits) {
    hash = (hash * 31 + c) & 0x7FFFFFFF;
  }
  return _coverPalettes[hash % _coverPalettes.length];
}

/// The first letter(s) for a book cover — first letter of first two words.
String coverInitials(String title) {
  final words = title.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
  if (words.isEmpty) return '?';
  if (words.length == 1) return words[0][0].toUpperCase();
  return '${words[0][0]}${words[1][0]}'.toUpperCase();
}
