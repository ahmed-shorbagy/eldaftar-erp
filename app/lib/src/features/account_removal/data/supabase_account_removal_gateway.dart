import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/account_removal.dart';

/// `get_shop_account_request_v1`, `request_shop_account_action_v1` and
/// `cancel_shop_account_request_v1` (ADR 0059).
class SupabaseAccountRemovalGateway implements AccountRemovalGateway {
  const SupabaseAccountRemovalGateway(this._client);

  final SupabaseClient _client;

  static const _timeout = Duration(seconds: 15);

  @override
  Future<AccountRemovalRequest?> latest() async {
    final raw = await _call('get_shop_account_request_v1', const {});
    if (raw == null) return null;
    return _parse(raw);
  }

  @override
  Future<AccountRemovalRequest> request({
    required AccountRemovalKind kind,
    required String requestKey,
  }) async {
    final raw = await _call('request_shop_account_action_v1', {
      'p_kind': accountRemovalKindToApi(kind),
      'p_request_key': requestKey,
    });
    return _parse(raw);
  }

  @override
  Future<AccountRemovalRequest> cancel(String requestId) async {
    final raw = await _call('cancel_shop_account_request_v1', {
      'p_request_id': requestId,
    });
    return _parse(raw);
  }

  AccountRemovalRequest _parse(Object? raw) {
    final parsed = AccountRemovalRequest.fromJson(raw);
    if (parsed == null) {
      throw const AccountRemovalException(AccountRemovalFailure.unavailable);
    }
    return parsed;
  }

  Future<Object?> _call(String name, Map<String, Object?> params) async {
    try {
      return await _client.rpc(name, params: params).timeout(_timeout);
    } on PostgrestException catch (error) {
      throw AccountRemovalException(mapAccountRemovalError(error.message));
    } catch (_) {
      throw const AccountRemovalException(AccountRemovalFailure.unavailable);
    }
  }
}

/// The server's refusal by its message.
AccountRemovalFailure mapAccountRemovalError(String message) {
  final text = message.toLowerCase();
  if (text.contains('request_open')) return AccountRemovalFailure.requestOpen;
  if (text.contains('request_decided')) return AccountRemovalFailure.decided;
  if (text.contains('forbidden') ||
      text.contains('unauthenticated') ||
      text.contains('session_expired')) {
    return AccountRemovalFailure.forbidden;
  }
  return AccountRemovalFailure.unavailable;
}
