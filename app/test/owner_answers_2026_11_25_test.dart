// Owner answers of 2026-11-25 (docs/operations/owner-answers-2026-11-25.md).
import 'package:eldafttar/src/features/daily_ledger/domain/nominal_weight_suggestions.dart';
import 'package:eldafttar/src/features/inventory/data/inventory_codec.dart';
import 'package:eldafttar/src/features/shop_accounts/domain/shop_account.dart';
import 'package:flutter_test/flutter_test.dart';

ShopAccount _shop(String role, Set<ShopPermission> grants) => ShopAccount(
  id: 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
  name: 'محل',
  role: role,
  entitlement: ShopEntitlement.active,
  grants: grants,
);

void main() {
  // «الموظف ما بيبانلوش غير صفحة الدفتر اليومي، البيع والشراء، أي صلاحيات
  // تانية ما تدخلوش».
  test('an employee holds sale and purchase only, whatever he was given', () {
    final employee = _shop('employee', kAllShopPermissions);
    expect(
      [
        for (final permission in ShopPermission.values)
          if (employee.hasPermission(permission)) permission,
      ],
      // C5 (2026-11-27) adds «تعديل أو مسح العمليات» (ADR 0056 decision 4).
      [
        ShopPermission.sale,
        ShopPermission.purchase,
        ShopPermission.tradeChange,
      ],
    );
    expect(
      _shop('employee', {
        ShopPermission.sale,
      }).hasPermission(ShopPermission.purchase),
      isFalse,
    );
    expect(grantablePermissions('employee'), kEmployeeShopPermissions);
  });

  // «صاحب المحل هو اللي هيحدد صلاحياته».
  test('a partner holds what the owner gave him', () {
    final partner = _shop('partner', {
      ShopPermission.inventory,
      ShopPermission.reports,
    });
    expect(partner.hasPermission(ShopPermission.inventory), isTrue);
    expect(partner.hasPermission(ShopPermission.reports), isTrue);
    expect(partner.hasPermission(ShopPermission.sale), isFalse);
    expect(grantablePermissions('partner'), kAllShopPermissions);
    expect(
      _shop('owner', const {}).hasPermission(ShopPermission.inventory),
      isTrue,
    );
  });

  // «البيع لازم يكون الأصناف اللي موجودة في السيستم».
  test('a sale offers the shop\'s own bullion and coin items only', () {
    const catalog = [
      CatalogNominalChoice(label: '0.25 جرام', grams: '0.250', active: true),
      CatalogNominalChoice(
        label: '100.00 جرام',
        grams: '100.000',
        active: true,
      ),
      CatalogNominalChoice(label: '50.00 جرام', grams: '50.000', active: false),
    ];
    final items = nominalSuggestionsFor(
      category: 'bullion',
      catalog: catalog,
      shopItemsOnly: true,
    );
    expect(items.map((item) => item.label), ['0.25 جرام', '100.00 جرام']);
    expect(items.every((item) => item.fromCatalog), isTrue);
    expect(
      nominalSuggestionsFor(category: 'coin', shopItemsOnly: true),
      isEmpty,
    );
    // A server without the shop's items keeps the old list.
    expect(nominalSuggestionsFor(category: 'coin'), isNotEmpty);
  });

  // «دي الوزنة اللي أنا مستلمها من التجار».
  test('the totals read the weight received from traders, by karat', () {
    final totals = parseInventoryTotals({
      'ok': true,
      'buckets': <Object?>[],
      'original_held_milligrams': '200000',
      'trader_received': [
        {'karat': 18, 'milligrams': '100000'},
        {'karat': 21, 'milligrams': '100000'},
      ],
    });
    expect(totals.traderReceived, [
      (karat: 18, milligrams: BigInt.from(100000)),
      (karat: 21, milligrams: BigInt.from(100000)),
    ]);
    // An older server does not send it.
    expect(
      parseInventoryTotals({
        'ok': true,
        'buckets': <Object?>[],
        'original_held_milligrams': '0',
      }).traderReceived,
      isNull,
    );
  });
}
