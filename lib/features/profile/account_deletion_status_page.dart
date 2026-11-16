import 'dart:async';

import 'package:flutter/material.dart';
import 'package:luminhaw/core/constants/app_colors.dart';
import 'package:luminhaw/core/services/account_deletion_request_service.dart';
import 'package:luminhaw/core/services/ai_conversation_service.dart';
import 'package:luminhaw/core/services/local_plant_data_store.dart';
import 'package:luminhaw/core/services/saved_plant_details_store.dart';
import 'package:luminhaw/core/services/supabase_backend.dart';
import 'package:luminhaw/core/widgets/app_ui.dart';

class AccountDeletionStatusPage extends StatefulWidget {
  const AccountDeletionStatusPage({super.key});

  @override
  State<AccountDeletionStatusPage> createState() =>
      _AccountDeletionStatusPageState();
}

class _AccountDeletionStatusPageState extends State<AccountDeletionStatusPage> {
  Timer? _refreshTimer;
  Map<String, dynamic>? _request;
  Object? _loadError;
  bool _loading = true;
  bool _handlingCompletion = false;
  bool _refreshing = false;

  String? get _userId => SupabaseAuthService.currentUser?.id;

  @override
  void initState() {
    super.initState();
    _refresh();
    _refreshTimer = Timer.periodic(
      const Duration(seconds: 20),
      (_) => _refresh(),
    );
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    super.dispose();
  }

  Future<void> _refresh() async {
    if (_refreshing) return;
    final userId = _userId;
    if (userId == null) {
      if (mounted) {
        Navigator.pushNamedAndRemoveUntil(context, '/login', (_) => false);
      }
      return;
    }

    if (mounted) {
      setState(() {
        _loading = true;
        _loadError = null;
      });
    }
    _refreshing = true;
    try {
      final request = await AccountDeletionRequestService.readCurrentRequest();
      if (request != null) {
        await AccountDeletionRequestService.rememberRequest(userId);
        if (!mounted) return;
        setState(() {
          _request = request;
          _loading = false;
        });
        return;
      }

      final wasRequested =
          await AccountDeletionRequestService.hasRememberedRequest(userId);
      if (!wasRequested) {
        if (!mounted) return;
        Navigator.pushNamedAndRemoveUntil(context, '/home', (_) => false);
        return;
      }
      await _finishApprovedDeletion(userId);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loadError = error;
        _loading = false;
      });
    } finally {
      _refreshing = false;
    }
  }

  Future<void> _finishApprovedDeletion(String userId) async {
    if (_handlingCompletion) return;
    _handlingCompletion = true;
    _refreshTimer?.cancel();

    final messenger = ScaffoldMessenger.maybeOf(context);
    final localDataErrors = <String>[];
    for (final clearData in <Future<void> Function()>[
      () => LocalPlantDataStore.instance.clearPersonalData(ownerId: userId),
      () => SavedPlantDetailsStore.instance.clearPersonalData(ownerId: userId),
      () => AiConversationService.clearPersonalData(ownerId: userId),
    ]) {
      try {
        await clearData();
      } catch (error) {
        localDataErrors.add(error.toString());
      }
    }
    try {
      await SupabaseAuthService.signOut();
    } catch (error) {
      localDataErrors.add('The device session could not be signed out: $error');
    }
    try {
      await AccountDeletionRequestService.clearRememberedRequest(userId);
    } catch (error) {
      localDataErrors.add(error.toString());
    }

    if (mounted) {
      Navigator.pushNamedAndRemoveUntil(context, '/login', (_) => false);
    }
    messenger?.showSnackBar(
      SnackBar(
        content: Text(
          localDataErrors.isEmpty
              ? 'The administrator approved your request. Your account and cloud data have been deleted.'
              : 'Your account was deleted, but some device data could not be cleared: '
                    '${localDataErrors.join('; ')}',
        ),
      ),
    );
  }

  Future<void> _continueAfterRejection() async {
    final userId = _userId;
    if (userId == null) return;
    try {
      await AccountDeletionRequestService.clearRememberedRequest(userId);
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.toString())));
      }
      return;
    }
    if (mounted) {
      Navigator.pushNamedAndRemoveUntil(context, '/home', (_) => false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final status = _request?['status'];
    final rejected = status == 'rejected';
    final processing = status == 'processing';

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('Account deletion request'),
        automaticallyImplyLeading: false,
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: AppCard(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Icon(
                      rejected ? Icons.info_outline : Icons.hourglass_top,
                      size: 44,
                      color: rejected ? Colors.red.shade700 : AppColors.green,
                    ),
                    const SizedBox(height: 16),
                    Text(
                      rejected
                          ? 'Your deletion request was not approved'
                          : 'Your account deletion is awaiting review',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: AppColors.green,
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      rejected
                          ? (_request?['rejection_reason'] as String? ??
                                'Your account and data have not been deleted.')
                          : processing
                          ? 'An administrator is processing your approved request. Keep this screen open or check back later.'
                          : 'Your account and data remain in place while an administrator reviews your request. Normal app access is paused until a decision is made.',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: AppColors.muted,
                        height: 1.5,
                      ),
                    ),
                    if (_loadError != null) ...[
                      const SizedBox(height: 16),
                      Text(
                        'Could not check the request status: $_loadError',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: Colors.red.shade700),
                      ),
                    ],
                    if (_loading) ...[
                      const SizedBox(height: 20),
                      const Center(
                        child: CircularProgressIndicator(
                          color: AppColors.green,
                        ),
                      ),
                    ] else ...[
                      const SizedBox(height: 20),
                      if (rejected)
                        PrimaryButton(
                          label: 'Continue to your account',
                          onPressed: _continueAfterRejection,
                        )
                      else
                        OutlinedButton.icon(
                          onPressed: _refresh,
                          icon: const Icon(Icons.refresh),
                          label: const Text('Check request status'),
                        ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
