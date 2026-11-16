import 'package:flutter/material.dart';
import 'package:luminhaw/core/constants/app_colors.dart';
import 'package:luminhaw/core/services/supabase_backend.dart';

class AdminAccountDeletionReviewPage extends StatefulWidget {
  const AdminAccountDeletionReviewPage({super.key});

  @override
  State<AdminAccountDeletionReviewPage> createState() =>
      _AdminAccountDeletionReviewPageState();
}

class _AdminAccountDeletionReviewPageState
    extends State<AdminAccountDeletionReviewPage> {
  List<Map<String, dynamic>> _requests = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final response = await SupabaseBackend.client.functions.invoke(
        'admin-api',
        body: {'action': 'account_deletions.list', 'limit': 100},
      );
      if (response.status < 200 ||
          response.status >= 300 ||
          response.data is! Map ||
          response.data['requests'] is! List) {
        throw StateError('Account deletion requests could not be loaded.');
      }
      final requests = (response.data['requests'] as List)
          .whereType<Map>()
          .map((row) => Map<String, dynamic>.from(row))
          .toList(growable: false);
      if (!mounted) return;
      setState(() {
        _requests = requests;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.toString().replaceFirst('Bad state: ', '');
        _loading = false;
      });
    }
  }

  Future<void> _review(Map<String, dynamic> request, String decision) async {
    final approved = decision == 'approve';
    final reasonController = TextEditingController();
    final accepted = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          approved ? 'Approve account deletion?' : 'Reject deletion request?',
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              approved
                  ? 'This permanently deletes the account, its cloud records, and its stored photos. This cannot be undone.'
                  : 'The account and its data will remain. Enter a reason the user can see.',
            ),
            if (!approved) ...[
              const SizedBox(height: 12),
              TextField(
                controller: reasonController,
                minLines: 2,
                maxLines: 4,
                maxLength: 1000,
                decoration: const InputDecoration(
                  labelText: 'Reason for rejection',
                ),
              ),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              if (!approved && reasonController.text.trim().isEmpty) return;
              Navigator.pop(context, true);
            },
            style: approved
                ? FilledButton.styleFrom(backgroundColor: Colors.red.shade800)
                : null,
            child: Text(approved ? 'Delete account' : 'Reject request'),
          ),
        ],
      ),
    );
    if (accepted != true || !mounted) {
      reasonController.dispose();
      return;
    }

    try {
      final response = await SupabaseBackend.client.functions.invoke(
        'admin-api',
        body: {
          'action': 'account_deletions.review',
          'request_id': request['id'],
          'decision': decision,
          if (!approved) 'rejection_reason': reasonController.text.trim(),
        },
      );
      if (response.status < 200 || response.status >= 300) {
        throw StateError(
          approved
              ? 'The account could not be deleted. The request remains pending.'
              : 'The request could not be rejected.',
        );
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            approved
                ? 'Account deleted.'
                : 'Request rejected. The account remains active.',
          ),
        ),
      );
      await _load();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(error.toString().replaceFirst('Bad state: ', '')),
          ),
        );
      }
    } finally {
      reasonController.dispose();
    }
  }

  String _requestedAt(Object? value) {
    if (value is! String) return 'Date unavailable';
    final date = DateTime.tryParse(value);
    if (date == null) return 'Date unavailable';
    final local = date.toLocal();
    return '${local.year}-${local.month.toString().padLeft(2, '0')}-'
        '${local.day.toString().padLeft(2, '0')} '
        '${local.hour.toString().padLeft(2, '0')}:'
        '${local.minute.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Account deletion requests'),
        actions: [
          IconButton(
            onPressed: _loading ? null : _load,
            tooltip: 'Refresh',
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: _loading
          ? const Center(
              child: CircularProgressIndicator(color: AppColors.green),
            )
          : _error != null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(_error!, textAlign: TextAlign.center),
                    const SizedBox(height: 12),
                    OutlinedButton(
                      onPressed: _load,
                      child: const Text('Try again'),
                    ),
                  ],
                ),
              ),
            )
          : _requests.isEmpty
          ? const Center(child: Text('No pending deletion requests.'))
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView.separated(
                padding: const EdgeInsets.all(16),
                itemCount: _requests.length,
                separatorBuilder: (_, _) => const SizedBox(height: 12),
                itemBuilder: (context, index) {
                  final request = _requests[index];
                  final name = request['display_name'] as String?;
                  final email =
                      request['email'] as String? ?? 'Email unavailable';
                  return Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            name?.isNotEmpty == true ? name! : email,
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          if (name?.isNotEmpty == true) Text(email),
                          const SizedBox(height: 4),
                          Text(
                            'Requested ${_requestedAt(request['requested_at'])}',
                          ),
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              Expanded(
                                child: OutlinedButton(
                                  onPressed: () => _review(request, 'reject'),
                                  child: const Text('Reject'),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: FilledButton(
                                  style: FilledButton.styleFrom(
                                    backgroundColor: Colors.red.shade800,
                                  ),
                                  onPressed: () => _review(request, 'approve'),
                                  child: const Text('Approve deletion'),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
    );
  }
}
