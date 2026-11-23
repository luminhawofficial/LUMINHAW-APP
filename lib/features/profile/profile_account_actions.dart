import 'package:flutter/material.dart';
import 'package:luminhaw/core/services/account_deletion_request_service.dart';
import 'package:luminhaw/core/services/supabase_backend.dart';

Future<void> confirmAndDeleteAccount(BuildContext context) async {
  final userId = SupabaseAuthService.currentUser?.id;
  if (userId == null) return;
  final requiresPassword =
      !SupabaseAuthService.hasGoogleProvider ||
      SupabaseAuthService.hasEmailPasswordProvider;
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Request account deletion?'),
      content: Text(
        'Your request will be sent to an administrator for review. '
        'Your account and cloud data will remain until the request is approved. '
        'If approved, this account’s locally stored saved Library plant details and care-task data will also be removed. '
        'Device-only records created while signed out remain on this device.'
        '${requiresPassword ? '' : ' For Google accounts, verify with Google before submitting.'}',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context, true),
          style: TextButton.styleFrom(foregroundColor: Colors.red.shade800),
          child: const Text('Request deletion'),
        ),
      ],
    ),
  );
  if (!context.mounted || confirmed != true) return;

  if (!requiresPassword &&
      !SupabaseAuthService.isCurrentSessionRecentlyAuthenticated) {
    try {
      final launched =
          await SupabaseAuthService.startGoogleAccountDeletionReauthentication();
      if (!context.mounted) return;
      if (!launched) {
        throw StateError('Google sign-in did not open. Please try again.');
      }
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Complete Google sign-in, then tap Delete account again to submit your request.',
          ),
        ),
      );
    } catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Could not verify with Google: '
              '${error.toString().replaceFirst('Bad state: ', '')}',
            ),
          ),
        );
      }
    }
    return;
  }

  String? password;
  if (requiresPassword) {
    password = await showDialog<String>(
      context: context,
      builder: (_) => const _DeleteAccountReauthenticationDialog(),
    );
    if (!context.mounted || password == null || password.isEmpty) return;
  }

  try {
    await SupabaseAuthService.requestAccountDeletion(password: password);
  } catch (error) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Could not submit your deletion request: '
            '${error.toString().replaceFirst('Bad state: ', '')}',
          ),
        ),
      );
    }
    return;
  }

  try {
    await AccountDeletionRequestService.rememberRequest(userId);
  } catch (error) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Your request was submitted, but its local status could not be '
            'saved. Restart the app while online to check its status: $error',
          ),
        ),
      );
    }
  }
  if (!context.mounted) return;

  Navigator.pushNamedAndRemoveUntil(
    context,
    '/account-deletion-status',
    (_) => false,
  );
  ScaffoldMessenger.of(context).showSnackBar(
    const SnackBar(
      content: Text(
        'Your account deletion request has been submitted successfully. Our team will review your request.',
      ),
    ),
  );
}

class _DeleteAccountReauthenticationDialog extends StatefulWidget {
  const _DeleteAccountReauthenticationDialog();

  @override
  State<_DeleteAccountReauthenticationDialog> createState() =>
      _DeleteAccountReauthenticationDialogState();
}

class _DeleteAccountReauthenticationDialogState
    extends State<_DeleteAccountReauthenticationDialog> {
  final _password = TextEditingController();

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Verify it’s you'),
    content: TextField(
      controller: _password,
      obscureText: true,
      autofocus: true,
      decoration: const InputDecoration(labelText: 'Account password'),
      onChanged: (_) => setState(() {}),
      onSubmitted: (value) {
        if (value.isNotEmpty) Navigator.pop(context, value);
      },
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      TextButton(
        onPressed: _password.text.isEmpty
            ? null
            : () => Navigator.pop(context, _password.text),
        style: TextButton.styleFrom(foregroundColor: Colors.red.shade800),
        child: const Text('Continue'),
      ),
    ],
  );
}
