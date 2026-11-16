import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:luminhaw/core/services/supabase_backend.dart';

void main() {
  group('account deletion recent authentication', () {
    final now = DateTime.utc(2026, 11, 16, 12);

    String accessToken({required String userId, required int authenticatedAt}) {
      String encode(Map<String, Object> value) =>
          base64Url.encode(utf8.encode(jsonEncode(value))).replaceAll('=', '');

      return '${encode({'alg': 'none'})}.'
          '${encode({'sub': userId, 'auth_time': authenticatedAt})}.signature';
    }

    test('accepts a recently authenticated session for the same user', () {
      expect(
        SupabaseAuthService.hasRecentAuthentication(
          accessToken: accessToken(
            userId: 'user-id',
            authenticatedAt: now.millisecondsSinceEpoch ~/ 1000,
          ),
          userId: 'user-id',
          now: now,
        ),
        isTrue,
      );
    });

    test('rejects stale, mismatched, and malformed sessions', () {
      expect(
        SupabaseAuthService.hasRecentAuthentication(
          accessToken: accessToken(
            userId: 'user-id',
            authenticatedAt: now.millisecondsSinceEpoch ~/ 1000 - 301,
          ),
          userId: 'user-id',
          now: now,
        ),
        isFalse,
      );
      expect(
        SupabaseAuthService.hasRecentAuthentication(
          accessToken: accessToken(
            userId: 'other-user',
            authenticatedAt: now.millisecondsSinceEpoch ~/ 1000,
          ),
          userId: 'user-id',
          now: now,
        ),
        isFalse,
      );
      expect(
        SupabaseAuthService.hasRecentAuthentication(
          accessToken: 'not-a-jwt',
          userId: 'user-id',
          now: now,
        ),
        isFalse,
      );
    });
  });

  group('accountDeletionFailureMessage', () {
    test('explains recent-authentication failures', () {
      expect(
        SupabaseAuthService.accountDeletionFailureMessage({
          'error': {'code': 'reauthentication_required'},
        }),
        contains('Sign in again just before deleting'),
      );
    });

    test('explains server-side cleanup failures', () {
      expect(
        SupabaseAuthService.accountDeletionFailureMessage(
          '{"error":{"code":"account_deletion_cleanup_failed"}}',
        ),
        contains('stored files could not be removed'),
      );
    });

    test('includes unknown server codes to make failures diagnosable', () {
      expect(
        SupabaseAuthService.accountDeletionFailureMessage({
          'code': 'unexpected_failure',
        }),
        contains('unexpected_failure'),
      );
    });

    test('explains pending review and requests already being processed', () {
      expect(
        SupabaseAuthService.accountDeletionFailureMessage({
          'error': {'code': 'account_deletion_processing'},
        }),
        contains('already being processed'),
      );
      expect(
        SupabaseAuthService.accountDeletionFailureMessage({
          'error': {'code': 'account_deletion_request_failed'},
        }),
        contains('could not be submitted'),
      );
    });
  });
}
