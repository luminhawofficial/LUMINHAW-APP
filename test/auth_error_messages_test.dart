import 'package:flutter_test/flutter_test.dart';
import 'package:luminhaw/core/services/supabase_backend.dart';
import 'package:luminhaw/features/authentication/auth_screens.dart';

void main() {
  test(
    'classifies confirmation delivery failure without claiming account exists',
    () {
      final message = signUpFailureMessage(
        '{"code":"unexpected_failure","message":"Error sending confirmation email"}',
      );

      expect(message, contains('could not send the confirmation email'));
      expect(message, contains('email-provider logs'));
      expect(message, contains('Authentication → Users'));
      expect(message, isNot(contains('already uses this email')));
    },
  );

  test('distinguishes existing account errors', () {
    expect(
      signUpFailureMessage(
        '{"code":"email_exists","message":"User already registered"}',
      ),
      contains('An account already uses this email'),
    );
  });

  test('detects Supabase duplicate-signup response identities', () {
    expect(signupResponseIndicatesExistingAccount(const []), isTrue);
    expect(signupResponseIndicatesExistingAccount(const ['identity']), isFalse);
    expect(signupResponseIndicatesExistingAccount(null), isFalse);
  });

  test('classifies signup rate limits', () {
    expect(
      signUpFailureMessage(
        '{"code":"over_email_send_rate_limit","message":"Too many requests"}',
      ),
      contains('temporarily rate-limited'),
    );
  });

  test('redacts email addresses from plain provider errors', () {
    expect(
      verificationEmailFailureMessage(
        'SMTP delivery to person@example.com failed',
      ),
      isNot(contains('person@example.com')),
    );
  });

  test('shows the required message for an unregistered Google login', () {
    expect(
      SupabaseAuthService.googleAuthFailureMessage(
        'This Google account is not registered in LUMINHAW. Please create an account first.',
      ),
      'This Google account is not registered in LUMINHAW. Please create an account first.',
    );
  });

  test('maps Google OAuth failures to understandable messages', () {
    expect(
      SupabaseAuthService.googleAuthFailureMessage('access_denied'),
      'Google sign-in was cancelled.',
    );
    expect(
      SupabaseAuthService.googleAuthFailureMessage('SocketException: timeout'),
      'Could not connect to Google. Check your internet connection and try again.',
    );
    expect(
      SupabaseAuthService.googleAuthFailureMessage('invalid OAuth state'),
      'Google sign-in could not be verified. Please try again.',
    );
  });

  test('does not present Google registration as login rejection', () {
    expect(
      SupabaseAuthService.googleAuthFailureMessage(
        'This Google account is not registered in LUMINHAW. Please create an account first.',
        isRegistration: true,
      ),
      'Google sign-up is unavailable. Please create an account with your email and password.',
    );
  });
}
