import 'package:luminhaw/core/services/supabase_backend.dart';
import 'package:shared_preferences/shared_preferences.dart';

class AccountDeletionRequestService {
  AccountDeletionRequestService._();

  static const _localRequestKey = 'pending_account_deletion_user_id';

  static Future<Map<String, dynamic>?> readCurrentRequest() async {
    final userId = SupabaseAuthService.currentUser?.id;
    if (userId == null) return null;

    return SupabaseBackend.client
        .from('account_deletion_requests')
        .select('id, status, requested_at, rejection_reason')
        .eq('user_id', userId)
        .maybeSingle();
  }

  static Future<void> rememberRequest(String userId) async {
    final preferences = await SharedPreferences.getInstance();
    final saved = await preferences.setString(_localRequestKey, userId);
    if (!saved) {
      throw StateError('The account deletion request could not be saved.');
    }
  }

  static Future<bool> hasRememberedRequest(String userId) async {
    final preferences = await SharedPreferences.getInstance();
    return preferences.getString(_localRequestKey) == userId;
  }

  static Future<void> clearRememberedRequest(String userId) async {
    final preferences = await SharedPreferences.getInstance();
    if (preferences.getString(_localRequestKey) != userId) return;
    final removed = await preferences.remove(_localRequestKey);
    if (!removed) {
      throw StateError('The account deletion request could not be cleared.');
    }
  }
}
