enum ShopEntitlement { pending, active, expired }

enum ShopMemberRole { owner, partner, employee }

enum ShopPermission {
  sale,
  purchase,
  inventory,
  expense,
  reports,
  invoiceSend,

  /// «الحسابات» (ADR 0055).
  traders,

  /// «بيانات العملاء».
  customers,

  /// «النوتة».
  debts,

  /// «المرمات».
  repairs,

  /// «الملاحظات» on the daily ledger.
  dailyNotes,

  /// «سجل العمليات».
  auditTrail,

  /// «تعديل أو مسح العمليات»: editing and deleting operations of the daily
  /// ledger (ADR 0056 decision 4). An employee may hold it too.
  tradeChange,

  /// The owner's own pages a partner may hold (ADR 0056 decision 5).
  /// «تقفيل اليومية» with «فريق عد التقفيل».
  dayClose,

  /// «الموظفون والصلاحيات». Only the owner gives or removes it.
  staff,

  /// «بيانات المتجر».
  shopProfile,

  /// «لوجو المحل».
  shopLogo,

  /// «وسائل الدفع».
  paymentMethods,

  /// «مظهر الفاتورة».
  invoiceAppearance,

  /// «رسالة الفاتورة».
  invoiceMessage,

  /// The subscription, redeeming a code included.
  subscription,

  /// «الرسائل».
  broadcasts,

  /// «تواصل مع الدعم».
  support,
}

/// What an employee may hold (owner answer of 2026-11-25: «الموظف ما بيبانلوش
/// غير صفحة الدفتر اليومي، البيع والشراء، أي صلاحيات تانية ما تدخلوش»). The
/// owner sets a partner's grants freely.
/// C5 (2026-11-27) adds «تعديل أو مسح العمليات» for his own sales and purchases.
const kEmployeeShopPermissions = {
  ShopPermission.sale,
  ShopPermission.purchase,
  ShopPermission.tradeChange,
};

/// The six grants of ADR 0033, sent and read as `grants`.
const kLedgerShopPermissions = {
  ShopPermission.sale,
  ShopPermission.purchase,
  ShopPermission.inventory,
  ShopPermission.expense,
  ShopPermission.reports,
  ShopPermission.invoiceSend,
};

/// The pages the owner gives a partner one by one (B8: «يشيل منه الصفحة دي …
/// يشيل منه كذا صفحة»), sent and read as `pages` (ADR 0055).
const kShopPagePermissions = {
  ShopPermission.traders,
  ShopPermission.customers,
  ShopPermission.debts,
  ShopPermission.repairs,
  ShopPermission.dailyNotes,
  ShopPermission.auditTrail,
};

/// The owner's own pages he may give a partner one by one (C5: «زيه زي صاحب
/// المحل بالظبط»), sent and read as `pages` (ADR 0056 decision 5).
const kOwnerPagePermissions = {
  ShopPermission.dayClose,
  ShopPermission.staff,
  ShopPermission.shopProfile,
  ShopPermission.shopLogo,
  ShopPermission.paymentMethods,
  ShopPermission.invoiceAppearance,
  ShopPermission.invoiceMessage,
  ShopPermission.subscription,
  ShopPermission.broadcasts,
  ShopPermission.support,
};

/// Everything beyond the six grants, sent with `set_shop_staff_pages_v2` and
/// read as `pages`: the pages of both lists and «تعديل أو مسح العمليات».
const kExtraShopPermissions = {
  ...kShopPagePermissions,
  ...kOwnerPagePermissions,
  ShopPermission.tradeChange,
};

/// The grants the owner may give a member of [role].
Set<ShopPermission> grantablePermissions(String role) => switch (role) {
  'employee' => kEmployeeShopPermissions,
  'partner' => kAllShopPermissions,
  _ => const {},
};

/// Everything a member can hold; the owner holds all of it implicitly.
const kAllShopPermissions = {
  ...kLedgerShopPermissions,
  ...kExtraShopPermissions,
};

ShopPermission? shopPermissionFromApi(String value) => switch (value) {
  'sale' => ShopPermission.sale,
  'purchase' => ShopPermission.purchase,
  'inventory' => ShopPermission.inventory,
  'expense' => ShopPermission.expense,
  'reports' => ShopPermission.reports,
  'invoice_send' => ShopPermission.invoiceSend,
  _ => null,
};

/// A page grant from the server's `pages`, or null for one this build does
/// not know (a later page must not lock an older build out).
ShopPermission? shopPageFromApi(String value) => switch (value) {
  'traders' => ShopPermission.traders,
  'customers' => ShopPermission.customers,
  'debts' => ShopPermission.debts,
  'repairs' => ShopPermission.repairs,
  'daily_notes' => ShopPermission.dailyNotes,
  'audit_trail' => ShopPermission.auditTrail,
  'trade_change' => ShopPermission.tradeChange,
  'day_close' => ShopPermission.dayClose,
  'staff' => ShopPermission.staff,
  'shop_profile' => ShopPermission.shopProfile,
  'shop_logo' => ShopPermission.shopLogo,
  'payment_methods' => ShopPermission.paymentMethods,
  'invoice_appearance' => ShopPermission.invoiceAppearance,
  'invoice_message' => ShopPermission.invoiceMessage,
  'subscription' => ShopPermission.subscription,
  'broadcasts' => ShopPermission.broadcasts,
  'support' => ShopPermission.support,
  _ => null,
};

String shopPermissionToApi(ShopPermission value) => switch (value) {
  ShopPermission.sale => 'sale',
  ShopPermission.purchase => 'purchase',
  ShopPermission.inventory => 'inventory',
  ShopPermission.expense => 'expense',
  ShopPermission.reports => 'reports',
  ShopPermission.invoiceSend => 'invoice_send',
  ShopPermission.traders => 'traders',
  ShopPermission.customers => 'customers',
  ShopPermission.debts => 'debts',
  ShopPermission.repairs => 'repairs',
  ShopPermission.dailyNotes => 'daily_notes',
  ShopPermission.auditTrail => 'audit_trail',
  ShopPermission.tradeChange => 'trade_change',
  ShopPermission.dayClose => 'day_close',
  ShopPermission.staff => 'staff',
  ShopPermission.shopProfile => 'shop_profile',
  ShopPermission.shopLogo => 'shop_logo',
  ShopPermission.paymentMethods => 'payment_methods',
  ShopPermission.invoiceAppearance => 'invoice_appearance',
  ShopPermission.invoiceMessage => 'invoice_message',
  ShopPermission.subscription => 'subscription',
  ShopPermission.broadcasts => 'broadcasts',
  ShopPermission.support => 'support',
};

/// The grant an operation of [kind] needs to be edited or deleted besides
/// [ShopPermission.tradeChange] (ADR 0056 decision 4), or null when no member
/// may change it.
ShopPermission? tradeChangeKindPermission(String kind) => switch (kind) {
  'sale' || 'customer_return' => ShopPermission.sale,
  'purchase' => ShopPermission.purchase,
  'expense' => ShopPermission.expense,
  _ => null,
};

enum SubscriptionNoticeKind { renewalDue, expired, retentionEnding }

String subscriptionNoticeKindToApi(SubscriptionNoticeKind kind) =>
    switch (kind) {
      SubscriptionNoticeKind.renewalDue => 'renewal_due',
      SubscriptionNoticeKind.expired => 'expired',
      SubscriptionNoticeKind.retentionEnding => 'retention_ending',
    };

class SubscriptionNotice {
  const SubscriptionNotice({
    required this.shopId,
    required this.kind,
    required this.expiresAt,
    this.retentionEndsOn,
  });

  final String shopId;
  final SubscriptionNoticeKind kind;

  /// Entitlement expiry that keys the dismissal. This is not the retention end.
  final DateTime expiresAt;

  /// Shop-local calendar date `YYYY-MM-DD` when [kind] is [SubscriptionNoticeKind.retentionEnding].
  final String? retentionEndsOn;
}

final _subscriptionNoticeShopId = RegExp(
  r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
);
final _retentionEndsOn = RegExp(r'^\d{4}-\d{2}-\d{2}$');

SubscriptionNotice subscriptionNoticeFromApi(Map<String, dynamic> value) {
  final id = value['shop_id'];
  final kind = value['kind'];
  final expires = value['entitlement_expires_at'];
  final expiresAt = expires is String ? DateTime.tryParse(expires) : null;
  if (id is! String ||
      !_subscriptionNoticeShopId.hasMatch(id) ||
      expiresAt == null) {
    throw const SubscriptionNoticeException(
      SubscriptionNoticeFailure.invalidResponse,
    );
  }
  final parsedKind = switch (kind) {
    'renewal_due' => SubscriptionNoticeKind.renewalDue,
    'expired' => SubscriptionNoticeKind.expired,
    'retention_ending' => SubscriptionNoticeKind.retentionEnding,
    _ => null,
  };
  if (parsedKind == null) {
    throw const SubscriptionNoticeException(
      SubscriptionNoticeFailure.invalidResponse,
    );
  }
  String? retentionEndsOn;
  if (parsedKind == SubscriptionNoticeKind.retentionEnding) {
    final endsOn = value['retention_ends_on'];
    if (endsOn is! String || !_retentionEndsOn.hasMatch(endsOn)) {
      throw const SubscriptionNoticeException(
        SubscriptionNoticeFailure.invalidResponse,
      );
    }
    retentionEndsOn = endsOn;
  }
  return SubscriptionNotice(
    shopId: id,
    kind: parsedKind,
    expiresAt: expiresAt.toUtc(),
    retentionEndsOn: retentionEndsOn,
  );
}

enum SubscriptionNoticeFailure {
  unauthorized,
  unavailable,
  invalidResponse,
  stale,
  rejected,
}

class SubscriptionNoticeException implements Exception {
  const SubscriptionNoticeException(this.failure);

  final SubscriptionNoticeFailure failure;

  @override
  String toString() => 'SubscriptionNoticeException($failure)';
}

class ShopAccount {
  const ShopAccount({
    required this.id,
    required this.name,
    required this.role,
    required this.entitlement,
    this.expiresAt,
    this.imageSha256,
    this.grants = const {},
  });

  final String id;
  final String name;
  final String role;
  final ShopEntitlement entitlement;
  final DateTime? expiresAt;

  /// Present when the owner saved a shop image for the ledger header.
  final String? imageSha256;

  /// Server grants. Owners receive every grant implicitly from the API.
  final Set<ShopPermission> grants;

  ShopMemberRole? get memberRole => switch (role) {
    'owner' => ShopMemberRole.owner,
    'partner' => ShopMemberRole.partner,
    'employee' => ShopMemberRole.employee,
    _ => null,
  };

  bool get isOwner => memberRole == ShopMemberRole.owner;
  bool get isEmployee => memberRole == ShopMemberRole.employee;

  bool hasPermission(ShopPermission permission) =>
      isOwner ||
      (grants.contains(permission) &&
          (!isEmployee || kEmployeeShopPermissions.contains(permission)));

  /// Whether this member may edit or delete an operation of [kind] (ADR 0056
  /// decision 4): the owner always; otherwise «تعديل أو مسح العمليات» and the
  /// grant of the kind. An employee changes his own sales and purchases only;
  /// his ledger lists no one else's operations, and the server checks the
  /// recorder.
  bool canChangeOperation(String kind) {
    if (isOwner) return true;
    final kindGrant = tradeChangeKindPermission(kind);
    if (kindGrant == null || !hasPermission(ShopPermission.tradeChange)) {
      return false;
    }
    if (isEmployee && kind != 'sale' && kind != 'purchase') return false;
    return hasPermission(kindGrant);
  }

  ShopAccount copyWith({
    String? name,
    ShopEntitlement? entitlement,
    DateTime? expiresAt,
    String? imageSha256,
    Set<ShopPermission>? grants,
    bool clearImage = false,
  }) => ShopAccount(
    id: id,
    name: name ?? this.name,
    role: role,
    entitlement: entitlement ?? this.entitlement,
    expiresAt: expiresAt ?? this.expiresAt,
    imageSha256: clearImage ? null : (imageSha256 ?? this.imageSha256),
    grants: grants ?? this.grants,
  );

  bool get needsActivation =>
      entitlement == ShopEntitlement.pending ||
      entitlement == ShopEntitlement.expired;
}

enum ShopAccountFailure { unauthorized, unavailable, invalidResponse, rejected }

enum SubscriptionActivationFailure {
  invalidInput,
  invalidCode,
  expiredCode,
  reusedCode,
  foreignOwner,
  rateLimited,
  requestKeyReused,
  unauthorized,
  unavailable,
  unknownOutcome,
}

class SubscriptionActivationException implements Exception {
  const SubscriptionActivationException(this.failure);

  final SubscriptionActivationFailure failure;

  @override
  String toString() => 'SubscriptionActivationException($failure)';
}

class SubscriptionActivationResult {
  const SubscriptionActivationResult({
    required this.shopId,
    required this.startsAt,
    required this.expiresAt,
    required this.replayed,
  });

  final String shopId;
  final DateTime startsAt;
  final DateTime expiresAt;
  final bool replayed;
}
