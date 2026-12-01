/// Old app order (owner, 2026-11-10). Plural, as stored for new lines.
const jewelryBuiltIns = <String>[
  'محابس',
  'توينز',
  'غوايش',
  'سلاسل',
  'انسيالات',
  'حلقان',
  'اساور',
  'تعاليق',
  'كوليهات',
  'دبل',
  'خواتم',
];

/// Names stored before 2026-11-10 → their built-in.
const jewelryLegacyNames = <String, String>{
  'خاتم': 'خواتم',
  'حلق': 'حلقان',
  'سلسلة': 'سلاسل',
  'تعليقة': 'تعاليق',
  'دبلة': 'دبل',
  'محبس': 'محابس',
  'غويشة': 'غوايش',
  'إسورة': 'اساور',
  'اسورة': 'اساور',
  'انسيال': 'انسيالات',
  'كوليه': 'كوليهات',
};

/// Stock confirmed before item names existed (opening balances, ADR 0043).
const pooledOpeningItemName = 'رصيد افتتاحي مجمّع';

/// O2: an older backfill named the pooled opening lots this way.
const legacyPooledOpeningItemName = 'رصيد سابق مجمّع';

String canonicalJewelryName(String name) {
  final trimmed = name.trim();
  if (trimmed == legacyPooledOpeningItemName) return pooledOpeningItemName;
  return jewelryLegacyNames[trimmed] ?? trimmed;
}

/// The pooled opening stock is not an item the owner can choose.
bool isPooledOpeningItem(String name) =>
    canonicalJewelryName(name) == pooledOpeningItemName;

/// Built-ins shown as the four main trade tiles (glyphs).
const jewelryMainTileNames = <String>['خواتم', 'حلقان', 'سلاسل', 'تعاليق'];

/// «أخرى» list: built-ins that are not main tiles, old-app order.
List<String> get tradeOtherJewelryNames => [
  for (final name in jewelryBuiltIns)
    if (!jewelryMainTileNames.contains(name)) name,
];

/// The shop's own decisions about jewelry item names (owner feedback of
/// 2026-11-24, «إضافة أو حذف صنف»): `true` for a name the owner added, `false`
/// for one he deleted. A name with no entry behaves as it always did.
typedef ItemNameStates = Map<String, bool>;

/// Names the item lists never offer as a jewelry item.
const reservedItemNames = <String>{'جنيهات', 'سبائك', 'كسر', 'أخرى'};

bool itemDeleted(ItemNameStates states, String name) =>
    states[canonicalJewelryName(name)] == false;

/// The jewelry items a shop chooses from: the built-ins he did not delete, in
/// the old app's order, then the names he added, then [alsoKnown] (names that
/// hold stock or were used before) unless he deleted them.
List<String> shopJewelryItems(
  ItemNameStates states, {
  Iterable<String> alsoKnown = const [],
}) {
  final items = <String>[
    for (final name in jewelryBuiltIns)
      if (states[name] != false) name,
  ];
  void offer(String raw) {
    final name = canonicalJewelryName(raw);
    if (name.isEmpty ||
        isPooledOpeningItem(name) ||
        reservedItemNames.contains(name) ||
        states[name] == false ||
        items.contains(name)) {
      return;
    }
    items.add(name);
  }

  for (final entry in states.entries) {
    if (entry.value) offer(entry.key);
  }
  alsoKnown.forEach(offer);
  return items;
}

/// The scrap karat a bought bar or coin is booked at when the shop does not
/// add it to its bars or coins.
///
/// Owner, 2026-11-30: a bar «بتكون إجباري كسر عيار ٢٤، لأن السبايك كلها عيار
/// ٢٤» and a coin «بتروح إجباري في كسر الـ ٢١». The form never asks.
int purchaseScrapKarat(String category) => category == 'coin' ? 21 : 24;
