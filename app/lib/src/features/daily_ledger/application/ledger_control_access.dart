import '../../shop_accounts/domain/shop_account.dart';

/// Which ledger controls a member may use (ADR 0033). The server enforces
/// every grant; this only keeps the screen from offering what it would refuse.
class LedgerControlAccess {
  const LedgerControlAccess._(this._shop);

  factory LedgerControlAccess.of(ShopAccount shop) =>
      LedgerControlAccess._(shop);

  final ShopAccount _shop;

  bool get sale => _shop.hasPermission(ShopPermission.sale);
  bool get purchase => _shop.hasPermission(ShopPermission.purchase);
  bool get expense => _shop.hasPermission(ShopPermission.expense);

  /// Scrap sales are sales on the server.
  bool get scrapSale => sale;

  /// Customer returns are posted under the sale grant.
  bool get customerReturn => sale;

  /// Moving cash between methods needs the shop's balances, which an
  /// employee never receives.
  bool get cashTransfer => expense && !_shop.isEmployee;

  /// Scrap-to-stock needs the scrap balances, which an employee never receives.
  bool get scrapToStock =>
      _shop.hasPermission(ShopPermission.inventory) && !_shop.isEmployee;

  /// Opening and closing the financial day: the owner, or a partner given
  /// «تقفيل اليومية» (ADR 0056 decision 5).
  bool get openDay => _shop.hasPermission(ShopPermission.dayClose);
  bool get closeDay => _shop.hasPermission(ShopPermission.dayClose);

  /// Editing or deleting an operation of [kind]: «تعديل أو مسح العمليات» and
  /// the kind's grant (ADR 0056 decision 4). Notes stay the owner's.
  bool changeOperation(String kind) => _shop.canChangeOperation(kind);

  bool get pendingInvoices => _shop.hasPermission(ShopPermission.invoiceSend);
  bool get sendInvoice => _shop.hasPermission(ShopPermission.invoiceSend);
  bool get archive => _shop.hasPermission(ShopPermission.reports);

  /// «الملاحظات»: the owner, or a partner given the page (ADR 0055).
  bool get dailyNotes => _shop.hasPermission(ShopPermission.dailyNotes);

  /// Note images go through `r2-media`, which signs for the owner and for a
  /// partner given «الملاحظات» (ADR 0056 decision 5).
  bool get noteImages => _shop.hasPermission(ShopPermission.dailyNotes);

  /// Employees see their own operations and totals, never the shop's cash.
  bool get hidesShopBalances => _shop.isEmployee;
}
