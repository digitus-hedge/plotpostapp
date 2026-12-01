// How listing details are shown on cards, the same way everywhere:
//   price  "1.2cr" -> "₹1.2 Cr", "200000" -> "₹2 L", rent -> "₹25,000/month"
//   places "thrissur" -> "Thrissur"
//   time   "21h ago" -> "21h"
// The seller's own text is never changed, only how it's shown.

final _number = r'(\d[\d,]*(?:\.\d+)?)';
// Longer words first, so "lakhs" isn't read as "l".
final _unit = r'(crores?|cr|lakhs?|lacs?|lakh|lac|l|thousands?|k)\b';
final RegExp _pricePattern = RegExp(
  '$_number(?:\\s*(?:-|–|to)\\s*$_number)?\\s*(?:$_unit)?',
  caseSensitive: false,
);
const Map<String, double> _multiplier = {
  'cr': 1e7,
  'crore': 1e7,
  'l': 1e5,
  'lakh': 1e5,
  'lac': 1e5,
  'k': 1e3,
  'thousand': 1e3,
};
const double _maxPrice = 1e11; // ₹10,000 crore; anything bigger is a typo

/// Rupees from the price text, like the server's priceParser.js:
/// "₹38 lakh" -> 3800000, "1.2cr" -> 12000000, "₹18,000 / month" -> 18000.
/// A range counts as its lower end. Null when there's no clear price
/// (a bare small number like "₹38" is ambiguous, so it's null too).
int? parsePriceRupees(String text) {
  if (text.trim().isEmpty) return null;
  int? bare;
  for (final match in _pricePattern.allMatches(text)) {
    final amount = double.tryParse(match.group(1)!.replaceAll(',', ''));
    if (amount == null || amount <= 0) continue;
    final unit = match.group(3);
    if (unit != null) {
      final key = unit.toLowerCase().replaceFirst(RegExp(r's$'), '');
      final value = (amount * (_multiplier[key] ?? 1)).round();
      return value > 0 && value <= _maxPrice ? value : null;
    }
    if (bare == null && amount >= 1000) bare = amount.round();
  }
  return bare != null && bare <= _maxPrice ? bare : null;
}

bool isRental(String deal) => deal.toLowerCase().contains('rent');

/// 2500000 -> "25,00,000" (Indian grouping).
String groupIndian(int value) {
  final digits = value.abs().toString();
  if (digits.length <= 3) return value < 0 ? '-$digits' : digits;
  final last3 = digits.substring(digits.length - 3);
  var rest = digits.substring(0, digits.length - 3);
  final parts = <String>[];
  while (rest.length > 2) {
    parts.insert(0, rest.substring(rest.length - 2));
    rest = rest.substring(0, rest.length - 2);
  }
  if (rest.isNotEmpty) parts.insert(0, rest);
  return '${value < 0 ? '-' : ''}${parts.join(',')},$last3';
}

// 1.20 -> "1.2", 38.00 -> "38", 1.456 -> "1.46"
String _short(double value) {
  final fixed = value.toStringAsFixed(2);
  return fixed.replaceFirst(RegExp(r'\.?0+$'), '');
}

/// The price as it's shown on cards. [main] is the big part ("₹1.2 Cr",
/// "₹25,000") and [suffix] is "/month" for rentals (empty otherwise).
/// With no clear price, [main] is the seller's text, or "Price on request".
({String main, String suffix}) formatPrice(String price, String deal) {
  final rupees = parsePriceRupees(price);
  final suffix = isRental(deal) ? '/month' : '';
  // A range ("40-50 lakh") is shown as the seller wrote it, so it isn't
  // cut down to its lower end.
  final isRange = _pricePattern
      .allMatches(price)
      .any((m) => m.group(2) != null);
  if (isRange) return (main: price.trim(), suffix: '');
  if (rupees == null) {
    final text = price.trim();
    return (main: text.isEmpty ? 'Price on request' : text, suffix: '');
  }
  if (rupees >= 10000000)
    return (main: '₹${_short(rupees / 1e7)} Cr', suffix: suffix);
  if (rupees >= 100000)
    return (main: '₹${_short(rupees / 1e5)} L', suffix: suffix);
  return (main: '₹${groupIndian(rupees)}', suffix: suffix);
}

/// One line, for places where the price is plain text ("₹25,000/month").
String priceLabel(String price, String deal) {
  final p = formatPrice(price, deal);
  return '${p.main}${p.suffix}';
}

/// "thrissur" -> "Thrissur", "west hill, kozhikode" -> "West Hill, Kozhikode".
/// Words the seller already capitalised ("MG Road") are left alone.
String titleCasePlace(String text) {
  return text.trim().replaceAllMapped(RegExp(r"[A-Za-z][A-Za-z'’]*"), (m) {
    final word = m.group(0)!;
    if (word != word.toLowerCase()) return word;
    return word[0].toUpperCase() + word.substring(1);
  });
}

/// "21h ago" -> "21h", "Just now" -> "now", "3/11/2026" stays.
String shortAge(String age) {
  final text = age.trim();
  if (text.toLowerCase() == 'just now') return 'now';
  return text.replaceFirst(RegExp(r'\s*ago$', caseSensitive: false), '');
}

/// "3" -> "3 BHK", "3 BHK" stays, "" -> "".
String bedroomsLabel(String bedrooms) {
  final text = bedrooms.trim();
  if (text.isEmpty) return '';
  return RegExp(r'^\d+\+?$').hasMatch(text) ? '$text BHK' : text;
}

/// "1 like", "12 likes".
String plural(int count, String one, String many) =>
    '$count ${count == 1 ? one : many}';

/// 10.0 -> "10", 2.50 -> "2.5", 3.444 -> "3.44" (for numbers people typed).
String plainNumber(double value) => _short(value);

// Kerala land units. The server keeps every size in square feet.
const double sqftPerCent = 435.6;
const double sqftPerAcre = 43560;

/// Square feet from a size in 'cents' or 'sq ft', as the size filter sends
/// it: the bottom of a range rounds down and the top rounds up, so a post
/// right on the edge is included.
int toSquareFeet(double amount, String unit, {bool roundUp = false}) {
  final sqft = unit == 'cents' ? amount * sqftPerCent : amount;
  return roundUp ? sqft.ceil() : sqft.floor();
}
