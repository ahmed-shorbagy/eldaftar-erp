import '../../shop_accounts/domain/shop_account.dart';

class ShopStaffMember {
  const ShopStaffMember({
    required this.userId,
    required this.role,
    required this.displayName,
    required this.grants,
    this.phone,
  });

  final String userId;
  final String role;
  final String displayName;
  final String? phone;

  /// The six grants and, for a partner, his pages.
  final Set<ShopPermission> grants;
}

class ShopStaffDirectory {
  const ShopStaffDirectory({required this.shopId, required this.members});
  final String shopId;
  final List<ShopStaffMember> members;
}

enum ShopStaffFailure {
  unauthorized,
  unavailable,
  invalidInput,
  identifierTaken,
  staffLimit,

  /// A partner managing staff asked to give or take a grant or page he does
  /// not hold, or «الموظفون والصلاحيات» (ADR 0056 decision 5, guards 3 and 4).
  notHeld,
  rejected,
  invalidResponse,
}

class ShopStaffException implements Exception {
  const ShopStaffException(this.failure);
  final ShopStaffFailure failure;
}

abstract class ShopStaffGateway {
  Future<ShopStaffDirectory> listStaff({
    required String userId,
    required String shopId,
  });

  Future<String> createStaff({
    required String userId,
    required String key,
    required String name,
    required String phone,
    required String password,
    required String role,
    required Set<ShopPermission> grants,
  });

  Future<void> setGrants({
    required String userId,
    required String key,
    required String memberUserId,
    required Set<ShopPermission> grants,
  });

  /// Replaces everything a member holds beyond the six grants: a partner's
  /// pages (ADR 0055, ADR 0056) and «تعديل أو مسح العمليات» for a partner or
  /// an employee. Grants are set apart.
  Future<void> setPages({
    required String userId,
    required String key,
    required String memberUserId,
    required Set<ShopPermission> pages,
  });

  Future<void> revokeStaff({
    required String userId,
    required String key,
    required String memberUserId,
  });
}
