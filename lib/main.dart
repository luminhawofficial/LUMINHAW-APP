import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show AuthChangeEvent;

import 'app/app.dart';
import 'core/services/account_deletion_request_service.dart';
import 'core/services/app_version_service.dart';
import 'core/services/plan_entitlement_store.dart';
import 'core/services/plant_notification_service.dart';
import 'core/services/supabase_backend.dart';

export 'app/app.dart';

@visibleForTesting
void handleAuthNavigation(
  AuthChangeEvent event, {
  required bool emailVerified,
  bool accountDeletionPending = false,
}) {
  final route = switch (event) {
    AuthChangeEvent.passwordRecovery => '/update-password',
    AuthChangeEvent.signedIn when emailVerified =>
      accountDeletionPending ? '/account-deletion-status' : '/home',
    AuthChangeEvent.signedOut => '/login',
    _ => null,
  };
  if (route == null) return;

  void navigate() {
    appNavigatorKey.currentState?.pushNamedAndRemoveUntil(route, (_) => false);
  }

  if (event == AuthChangeEvent.passwordRecovery ||
      appNavigatorKey.currentState == null) {
    WidgetsBinding.instance.addPostFrameCallback((_) => navigate());
  } else {
    navigate();
  }
}

@visibleForTesting
bool shouldHandleAuthNavigation(
  AuthChangeEvent event, {
  required bool accountDeletionInProgress,
  required String? currentUserId,
  required String? eventUserId,
}) {
  if (accountDeletionInProgress &&
      (event == AuthChangeEvent.signedIn ||
          event == AuthChangeEvent.signedOut)) {
    return false;
  }
  return switch (event) {
    AuthChangeEvent.signedIn =>
      currentUserId != null && currentUserId == eventUserId,
    AuthChangeEvent.signedOut => currentUserId == null,
    _ => true,
  };
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SupabaseBackend.startAuthLinkObserver();
  try {
    await SupabaseBackend.initialize();
  } catch (error, stackTrace) {
    SupabaseBackend.recordInitializationError(error);
    FlutterError.reportError(
      FlutterErrorDetails(
        exception: error,
        stack: stackTrace,
        library: 'Supabase initialization',
      ),
    );
  }
  if (SupabaseBackend.sessionRestorationError != null) {
    FlutterError.reportError(
      FlutterErrorDetails(
        exception: StateError(
          'The saved session could not be refreshed. The app will retry when online.',
        ),
        library: 'Supabase session restoration',
      ),
    );
  }
  try {
    final packageInfo = await PackageInfo.fromPlatform();
    await AppVersionService.recordInstalledVersion(
      '${packageInfo.version}+${packageInfo.buildNumber}',
    );
  } catch (error, stackTrace) {
    FlutterError.reportError(
      FlutterErrorDetails(
        exception: error,
        stack: stackTrace,
        library: 'app version update handling',
      ),
    );
  }
  if (SupabaseBackend.isInitialized) {
    SupabaseBackend.client.auth.onAuthStateChange.listen(
      (authState) async {
        final googleAccountDeletionReauthEvent =
            authState.event == AuthChangeEvent.signedIn &&
            SupabaseAuthService.completeGoogleAccountDeletionReauthentication(
              userId: authState.session?.user.id,
              accessToken: authState.session?.accessToken,
            );
        final accountDeletionAuthEvent =
            (SupabaseAuthService.isAccountDeletionInProgress ||
                googleAccountDeletionReauthEvent) &&
            (authState.event == AuthChangeEvent.signedIn ||
                authState.event == AuthChangeEvent.signedOut);
        final googleRegistrationMatchedExistingAccount =
            authState.event == AuthChangeEvent.signedIn &&
            SupabaseAuthService.googleAuthMode == 'registration' &&
            SupabaseAuthService.sessionUsesGoogleProvider(authState.session);
        if (googleRegistrationMatchedExistingAccount) {
          SupabaseAuthService.clearGoogleAuthMode();
          try {
            await SupabaseAuthService.signOut();
            appNavigatorKey.currentState?.pushNamedAndRemoveUntil(
              '/login',
              (_) => false,
            );
            final context = appNavigatorKey.currentContext;
            if (context != null && context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text(
                    'This Google account is already registered. Please log in instead.',
                  ),
                ),
              );
            }
          } catch (error, stackTrace) {
            FlutterError.reportError(
              FlutterErrorDetails(
                exception: error,
                stack: stackTrace,
                library: 'Google registration account check',
              ),
            );
          }
          return;
        }
        if (authState.event == AuthChangeEvent.signedIn &&
            SupabaseAuthService.sessionUsesGoogleProvider(authState.session)) {
          SupabaseAuthService.clearGoogleAuthMode();
        }
        if (authState.event == AuthChangeEvent.passwordRecovery) {
          SupabaseAuthService.recordPasswordRecoverySession(authState.session);
        } else if (authState.event == AuthChangeEvent.signedIn ||
            authState.event == AuthChangeEvent.signedOut) {
          SupabaseAuthService.clearPasswordRecoverySession();
        }
        if (authState.event == AuthChangeEvent.signedIn &&
            !accountDeletionAuthEvent) {
          try {
            await SupabaseAuthService.ensureCurrentUserProfile();
          } catch (error, stackTrace) {
            FlutterError.reportError(
              FlutterErrorDetails(
                exception: error,
                stack: stackTrace,
                library: 'Supabase account profile',
              ),
            );
          }
        }
        var accountDeletionPending = false;
        final canNavigate =
            !accountDeletionAuthEvent &&
            shouldHandleAuthNavigation(
              authState.event,
              accountDeletionInProgress:
                  SupabaseAuthService.isAccountDeletionInProgress,
              currentUserId: SupabaseAuthService.currentUser?.id,
              eventUserId: authState.session?.user.id,
            );
        if (canNavigate &&
            authState.event == AuthChangeEvent.signedIn &&
            authState.session?.user.emailConfirmedAt != null) {
          final userId = authState.session!.user.id;
          try {
            final request =
                await AccountDeletionRequestService.readCurrentRequest();
            final wasRemembered =
                await AccountDeletionRequestService.hasRememberedRequest(
                  userId,
                );
            accountDeletionPending =
                request?['status'] == 'pending' ||
                request?['status'] == 'processing' ||
                (request?['status'] == 'rejected' && wasRemembered) ||
                (request == null && wasRemembered);
            if (request != null) {
              await AccountDeletionRequestService.rememberRequest(userId);
            }
          } catch (error, stackTrace) {
            accountDeletionPending = true;
            FlutterError.reportError(
              FlutterErrorDetails(
                exception: error,
                stack: stackTrace,
                library: 'account deletion request status',
              ),
            );
          }
        }
        if (canNavigate) {
          handleAuthNavigation(
            authState.event,
            emailVerified: authState.session?.user.emailConfirmedAt != null,
            accountDeletionPending: accountDeletionPending,
          );
        }
        if (googleAccountDeletionReauthEvent) {
          final context = appNavigatorKey.currentContext;
          if (context != null && context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text(
                  'Google verification complete. Tap Delete account again to submit your request.',
                ),
              ),
            );
          }
        }
        if (authState.event == AuthChangeEvent.initialSession ||
            authState.event == AuthChangeEvent.signedIn ||
            authState.event == AuthChangeEvent.signedOut) {
          try {
            await PlantNotificationService.instance
                .refreshUnreadNotificationState();
          } catch (error, stackTrace) {
            FlutterError.reportError(
              FlutterErrorDetails(
                exception: error,
                stack: stackTrace,
                library: 'unread notification state',
              ),
            );
          }
        }
        try {
          await PlanEntitlementStore.instance.refreshFromServer();
        } catch (error, stackTrace) {
          FlutterError.reportError(
            FlutterErrorDetails(
              exception: error,
              stack: stackTrace,
              library: 'subscription entitlement refresh',
            ),
          );
        }
        try {
          await refreshEnabledCareReminders();
        } catch (error, stackTrace) {
          FlutterError.reportError(
            FlutterErrorDetails(
              exception: error,
              stack: stackTrace,
              library: 'care reminder scheduling',
            ),
          );
        }
      },
      onError: (Object _, StackTrace _) {
        if (!SupabaseBackend.consumePendingPasswordResetCallback()) return;
        appNavigatorKey.currentState?.pushNamedAndRemoveUntil(
          '/update-password',
          (_) => false,
        );
      },
    );
  }
  runApp(const LuminhawApp());
  if (SupabaseBackend.isInitialized) {
    await SupabaseBackend.processPendingAuthLinks(
      onPasswordResetError: () {
        appNavigatorKey.currentState?.pushNamedAndRemoveUntil(
          '/update-password',
          (_) => false,
        );
      },
      onAuthLinkError: (message) {
        appNavigatorKey.currentState?.pushNamedAndRemoveUntil(
          '/login',
          (_) => false,
        );
        final context = appNavigatorKey.currentContext;
        if (context == null) return;
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(message)));
      },
    );
  }
  try {
    await refreshEnabledCareReminders();
  } catch (error, stackTrace) {
    FlutterError.reportError(
      FlutterErrorDetails(
        exception: error,
        stack: stackTrace,
        library: 'care reminder scheduling',
      ),
    );
  }
}
