/// Rational gold equivalence; round once, at the displayed centigram boundary.
const normalizationKarats = <int>[14, 18, 21, 22, 24];

BigInt normalizedGoldCentigrams(
  Iterable<({int karat, BigInt milligrams})> weights,
  int targetKarat,
) {
  if (!normalizationKarats.contains(targetKarat)) {
    throw ArgumentError.value(targetKarat, 'targetKarat');
  }
  var weighted = BigInt.zero;
  for (final weight in weights) {
    if (!normalizationKarats.contains(weight.karat)) {
      throw ArgumentError('Invalid gold weight');
    }
    // A stock balance may be below zero (ADR 0051), so the total may be too.
    weighted += weight.milligrams * BigInt.from(weight.karat);
  }
  final divisor = BigInt.from(targetKarat * 10);
  final magnitude = weighted.abs();
  final whole = magnitude ~/ divisor;
  // Half rounds away from zero, as every displayed weight does.
  final rounded =
      whole +
      ((magnitude % divisor) * BigInt.two >= divisor
          ? BigInt.one
          : BigInt.zero);
  return weighted.isNegative ? -rounded : rounded;
}
