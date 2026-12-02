import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../app/app_colors.dart';
import '../../../../app/app_typography.dart';
import '../../../../core/services/provider_link_service.dart';
import '../../../../core/services/supabase_service.dart';

class LinkedAccountsScreen extends StatefulWidget {
  const LinkedAccountsScreen({super.key});

  @override
  State<LinkedAccountsScreen> createState() =>
      _LinkedAccountsScreenState();
}

class _LinkedAccountsScreenState
    extends State<LinkedAccountsScreen> {
  late Future<List<Map<String, dynamic>>> _accountsFuture;

  final TextEditingController _usernameController =
      TextEditingController();

  AniListChallenge? _challenge;
  bool _busy = false;
  String? _error;
  String? _success;

  @override
  void initState() {
    super.initState();
    _accountsFuture = _loadAccounts();
  }

  @override
  void dispose() {
    _usernameController.dispose();
    super.dispose();
  }

  Future<List<Map<String, dynamic>>> _loadAccounts() async {
    if (!SupabaseService.isInitialized ||
        SupabaseService.currentUser == null) {
      throw StateError('Sign in to view your linked accounts.');
    }

    final result = await SupabaseService.client
        .from('linked_provider_accounts')
        .select(
          'provider, provider_user_id, provider_username, '
          'profile_url, linked_at',
        )
        .order('provider');

    return List<Map<String, dynamic>>.from(result);
  }

  void _refreshAccounts() {
    setState(() {
      _accountsFuture = _loadAccounts();
    });
  }

  Future<void> _generateChallenge() async {
    if (_busy) return;

    setState(() {
      _busy = true;
      _error = null;
      _success = null;
      _challenge = null;
    });

    try {
      final result =
          await ProviderLinkService.createAniListChallenge();

      if (!mounted) return;

      setState(() {
        _challenge = result;
        _busy = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.toString();
        _busy = false;
      });
    }
  }

  Future<void> _copyChallenge() async {
    final challenge = _challenge;
    if (challenge == null) return;

    await Clipboard.setData(
      ClipboardData(text: challenge.challengeLine),
    );

    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Verification text copied.'),
      ),
    );
  }

  Future<void> _verifyAniList() async {
    if (_busy) return;

    if (_challenge == null) {
      setState(() {
        _error = 'Generate a verification challenge first.';
      });
      return;
    }

    final username = _usernameController.text.trim();
    if (username.isEmpty) {
      setState(() {
        _error = 'Enter your AniList username.';
      });
      return;
    }

    setState(() {
      _busy = true;
      _error = null;
      _success = null;
    });

    try {
      final result =
          await ProviderLinkService.verifyAniListProfile(username);

      if (!mounted) return;

      setState(() {
        _challenge = null;
        _busy = false;
        _success =
            'AniList account @${result.username} verified successfully.';
        _accountsFuture = _loadAccounts();
      });

      _usernameController.clear();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.toString();
        _busy = false;
      });
    }
  }

  String _expiryText(DateTime expiresAt) {
    final local = expiresAt.toLocal();
    final value = local.toString();
    return value.substring(0, 16);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.background,
        title: Text(
          'Linked Accounts',
          style: AppTypography.headingMedium,
        ),
      ),
      body: FutureBuilder<List<Map<String, dynamic>>>(
        future: _accountsFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(
              child: CircularProgressIndicator(
                color: AppColors.primary,
              ),
            );
          }

          if (snapshot.hasError) {
            return _ErrorView(
              message: snapshot.error.toString(),
              onRetry: _refreshAccounts,
            );
          }

          final accounts = snapshot.data ?? [];
          final byProvider = <String, Map<String, dynamic>>{
            for (final account in accounts)
              account['provider'] as String: account,
          };

          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text(
                'Connect your anime profiles',
                style: AppTypography.headingMedium,
              ),
              const SizedBox(height: 7),
              Text(
                'Verify ownership of your anime profiles for '
                'Watch Together. This does not sync anime lists '
                'or grant access to private account data.',
                style: AppTypography.bodyMedium.copyWith(
                  color: AppColors.textSecondary,
                  height: 1.5,
                ),
              ),
              const SizedBox(height: 20),
              _AniListCard(
                account: byProvider['anilist'],
                challenge: _challenge,
                usernameController: _usernameController,
                busy: _busy,
                error: _error,
                success: _success,
                onGenerate: _generateChallenge,
                onCopy: _copyChallenge,
                onVerify: _verifyAniList,
                expiryText: _challenge == null
                    ? null
                    : _expiryText(_challenge!.expiresAt),
              ),
              const SizedBox(height: 12),
              _UnavailableProviderCard(
                name: 'MyAnimeList',
                subtitle: 'Verification is not implemented yet.',
              ),
              const SizedBox(height: 10),
              _UnavailableProviderCard(
                name: 'Simkl',
                subtitle: 'Verification is not implemented yet.',
              ),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppColors.border),
                ),
                child: Text(
                  'AniList verification uses a temporary code in '
                  'your public profile bio. Remove the code from '
                  'your bio after verification. Never share your '
                  'AniList password or provider credentials here.',
                  style: AppTypography.bodySmall.copyWith(
                    color: AppColors.textSecondary,
                    height: 1.5,
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _AniListCard extends StatelessWidget {
  const _AniListCard({
    required this.account,
    required this.challenge,
    required this.usernameController,
    required this.busy,
    required this.error,
    required this.success,
    required this.onGenerate,
    required this.onCopy,
    required this.onVerify,
    required this.expiryText,
  });

  final Map<String, dynamic>? account;
  final AniListChallenge? challenge;
  final TextEditingController usernameController;
  final bool busy;
  final String? error;
  final String? success;
  final VoidCallback onGenerate;
  final VoidCallback onCopy;
  final VoidCallback onVerify;
  final String? expiryText;

  @override
  Widget build(BuildContext context) {
    final linked = account != null;
    final username = account?['provider_username']?.toString();

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.verified_user_outlined,
                color: AppColors.primary,
                size: 28,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'AniList',
                      style: AppTypography.bodyLarge.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      linked
                          ? '@${username ?? 'Verified account'}'
                          : 'Not connected',
                      style: AppTypography.bodySmall.copyWith(
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              Text(
                linked ? 'Linked' : 'Not linked',
                style: AppTypography.label.copyWith(
                  color: linked
                      ? AppColors.success
                      : AppColors.textSecondary,
                ),
              ),
            ],
          ),
          if (!linked) ...[
            const SizedBox(height: 16),
            Text(
              'Step 1: Generate a temporary challenge',
              style: AppTypography.bodyMedium.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            OutlinedButton(
              onPressed: busy ? null : onGenerate,
              child: const Text('Generate challenge'),
            ),
            if (challenge != null) ...[
              const SizedBox(height: 12),
              SelectableText(
                challenge!.challengeLine,
                style: AppTypography.bodyMedium.copyWith(
                  color: AppColors.primary,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 5),
              Text(
                'Expires: $expiryText (local time)',
                style: AppTypography.bodySmall.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: onCopy,
                icon: const Icon(Icons.copy_rounded),
                label: const Text('Copy verification text'),
              ),
              const SizedBox(height: 14),
              Text(
                'Step 2: Add the exact text above to your '
                'public AniList bio.',
                style: AppTypography.bodyMedium,
              ),
              const SizedBox(height: 14),
              Text(
                'Step 3: Enter your AniList username',
                style: AppTypography.bodyMedium.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: usernameController,
                enabled: !busy,
                textInputAction: TextInputAction.done,
                autocorrect: false,
                decoration: InputDecoration(
                  hintText: 'AniList username',
                  filled: true,
                  fillColor: AppColors.background,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                onSubmitted: (_) {
                  if (!busy) onVerify();
                },
              ),
              const SizedBox(height: 10),
              ElevatedButton(
                onPressed: busy ? null : onVerify,
                child: const Text('Verify AniList profile'),
              ),
            ],
          ],
          if (busy) ...[
            const SizedBox(height: 12),
            const LinearProgressIndicator(
              color: AppColors.primary,
            ),
            const SizedBox(height: 6),
            Text(
              'Please wait…',
              style: AppTypography.bodySmall.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
          ],
          if (error != null) ...[
            const SizedBox(height: 12),
            Text(
              error!,
              style: AppTypography.bodySmall.copyWith(
                color: AppColors.error,
              ),
            ),
          ],
          if (success != null) ...[
            const SizedBox(height: 12),
            Text(
              success!,
              style: AppTypography.bodySmall.copyWith(
                color: AppColors.success,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _UnavailableProviderCard extends StatelessWidget {
  const _UnavailableProviderCard({
    required this.name,
    required this.subtitle,
  });

  final String name;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.link_rounded,
            color: AppColors.iconMuted,
          ),
          const SizedBox(width: 13),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  style: AppTypography.bodyLarge.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  subtitle,
                  style: AppTypography.bodySmall.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          Text(
            'Soon',
            style: AppTypography.label.copyWith(
              color: AppColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}

class _ErrorView extends StatelessWidget {
  const _ErrorView({
    required this.message,
    required this.onRetry,
  });

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.cloud_off_outlined,
              color: AppColors.iconMuted,
              size: 38,
            ),
            const SizedBox(height: 12),
            Text(
              'Could not load linked accounts',
              style: AppTypography.headingSmall,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              message,
              style: AppTypography.bodySmall.copyWith(
                color: AppColors.textSecondary,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            OutlinedButton(
              onPressed: onRetry,
              child: const Text('Retry'),
            ),
          ],
        ),
      ),
    );
  }
}
