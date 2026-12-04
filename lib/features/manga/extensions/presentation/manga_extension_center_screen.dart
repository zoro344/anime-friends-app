import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../../../../app/app_colors.dart';
import '../../data/manga_source_service.dart';
import '../../data/preferences/manga_content_preferences.dart';
import '../data/manga_extension_repository_service.dart';
import '../data/manga_extension_runtime.dart';
import '../domain/manga_extension_manifest.dart';
import 'mangayomi_catalogue_screen.dart';

class MangaExtensionCenterScreen extends StatefulWidget {
  const MangaExtensionCenterScreen({super.key});

  @override
  State<MangaExtensionCenterScreen> createState() =>
      _MangaExtensionCenterScreenState();
}

class _MangaExtensionCenterScreenState
    extends State<MangaExtensionCenterScreen> {
  final MangaExtensionRuntime _runtime =
      MangaSourceService.instance.extensionRuntime;

  final MangaContentPreferences _contentPreferences =
      MangaContentPreferences();

  final MangaExtensionRepositoryService _repositoryService =
      MangaExtensionRepositoryService();

  static const FlutterSecureStorage _storage = FlutterSecureStorage();

  static const String _repositoryUrlKey =
      'anime_friends_manga_extension_repository_url_v1';

  static const Set<String> _allowedExtensionIds = {
    'mangafire',
    'comix',
  };

  bool _includeSuggestive = false;

  Map<String, bool> _enabled = const {
    'mangafire': true,
    'comix': true,
  };

  Set<String> _configured = const {};
  Map<String, MangaExtensionManifest> _repositoryManifests = const {};

  String? _repositoryUrl;
  String? _repositoryError;

  bool _loading = true;
  bool _repositoryLoading = false;

  final Set<String> _saving = {};

  static const _extensions = [
    (
      id: 'mangafire',
      name: 'MangaFire',
      description: 'Built-in manga extension entry.',
      icon: Icons.local_fire_department_outlined,
    ),
    (
      id: 'comix',
      name: 'Comix',
      description: 'Built-in manga extension entry.',
      icon: Icons.menu_book_outlined,
    ),
  ];

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _repositoryService.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    bool includeSuggestive = false;
    String? savedUrl;
    String? repositoryError;
    final manifests = <String, MangaExtensionManifest>{};

    try {
      await MangaSourceService.instance.initialize();

      includeSuggestive =
          await _contentPreferences.isSuggestiveEnabled();

      savedUrl = await _storage.read(key: _repositoryUrlKey);

      if (savedUrl != null && savedUrl.trim().isNotEmpty) {
        final repository = MangaExtensionRepository.fromUrl(savedUrl);
        final result = await _repositoryService.fetch(repository);

        for (final manifest in result.extensions) {
          if (_allowedExtensionIds.contains(manifest.id)) {
            manifests[manifest.id] = manifest;
          }
        }

        if (result.errors.isNotEmpty) {
          repositoryError =
              '${result.errors.length} repository entr(y/ies) were invalid.';
        }
      }
    } catch (error) {
      repositoryError = 'Could not load extension settings: $error';
    }

    if (!mounted) return;

    setState(() {
      _enabled = _runtime.enabledExtensions;
      _configured = {
        for (final id in MangaExtensionRuntime.extensionIds)
          if (_runtime.isConfigured(id)) id,
      };
      _includeSuggestive = includeSuggestive;
      _repositoryUrl = savedUrl;
      _repositoryManifests = manifests;
      _repositoryError = repositoryError;
      _loading = false;
    });
  }

  Future<void> _setEnabled(String id, bool value) async {
    if (_saving.contains(id)) return;

    final previous = _enabled[id] ?? true;

    setState(() {
      _enabled = {..._enabled, id: value};
      _saving.add(id);
    });

    try {
      await _runtime.setEnabled(id, value);

      if (!mounted) return;

      setState(() {
        _configured = {
        for (final id in MangaExtensionRuntime.extensionIds)
          if (_runtime.isConfigured(id)) id,
      };
      });
    } catch (_) {
      if (!mounted) return;

      setState(() {
        _enabled = {..._enabled, id: previous};
        _configured = {
        for (final id in MangaExtensionRuntime.extensionIds)
          if (_runtime.isConfigured(id)) id,
      };
      });

      _showMessage('Could not update the extension setting.');
    } finally {
      if (mounted) {
        setState(() => _saving.remove(id));
      }
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  Future<void> _configureRepository() async {
    final controller = TextEditingController(
      text: _repositoryUrl ?? '',
    );

    final value = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: const Text(
          'Extension repository',
          style: TextStyle(color: AppColors.textPrimary),
        ),
        content: TextField(
          controller: controller,
          keyboardType: TextInputType.url,
          autocorrect: false,
          decoration: const InputDecoration(
            labelText: 'HTTPS repository index URL',
            hintText: 'https://example.com/extensions/index.json',
          ),
          style: const TextStyle(color: AppColors.textPrimary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.pop(dialogContext, controller.text.trim()),
            child: const Text('Save and refresh'),
          ),
        ],
      ),
    );

    controller.dispose();

    if (value == null || value.isEmpty) return;

    try {
      MangaExtensionRepository.fromUrl(value);
    } on FormatException catch (error) {
      _showMessage(error.message);
      return;
    }

    try {
      await _storage.write(
        key: _repositoryUrlKey,
        value: value,
      );

      if (!mounted) return;

      setState(() {
        _repositoryUrl = value;
        _repositoryManifests = {};
        _repositoryError = null;
      });

      await _refreshRepository();
    } catch (error) {
      if (mounted) {
        _showMessage('Could not save repository settings: $error');
      }
    }
  }

  Future<void> _refreshRepository() async {
    final url = _repositoryUrl;
    if (url == null || url.isEmpty || _repositoryLoading) return;

    setState(() {
      _repositoryLoading = true;
      _repositoryError = null;
    });

    try {
      final repository = MangaExtensionRepository.fromUrl(url);
      final result = await _repositoryService.fetch(repository);

      final manifests = <String, MangaExtensionManifest>{};

      for (final manifest in result.extensions) {
        if (_allowedExtensionIds.contains(manifest.id)) {
          manifests[manifest.id] = manifest;
        }
      }

      if (!mounted) return;

      setState(() {
        _repositoryManifests = manifests;
        _repositoryError = result.errors.isEmpty
            ? null
            : '${result.errors.length} invalid entr(y/ies) were skipped.';
      });

      _showMessage('Repository metadata refreshed.');
    } catch (error) {
      if (!mounted) return;

      setState(() {
        _repositoryError = 'Repository refresh failed: $error';
      });
    } finally {
      if (mounted) {
        setState(() => _repositoryLoading = false);
      }
    }
  }

  Future<void> _removeRepository() async {
    try {
      await _storage.delete(key: _repositoryUrlKey);

      if (!mounted) return;

      setState(() {
        _repositoryUrl = null;
        _repositoryManifests = {};
        _repositoryError = null;
      });

      _showMessage('Repository removed.');
    } catch (error) {
      _showMessage('Could not remove repository: $error');
    }
  }

  Widget _buildRepositoryCard() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Repository',
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  color: AppColors.textPrimary,
                  fontWeight: FontWeight.w700,
                ),
          ),
          const SizedBox(height: 8),
          Text(
            _repositoryUrl == null
                ? 'No repository configured. The two built-in entries remain available.'
                : _repositoryUrl!,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: AppColors.textSecondary,
              fontSize: 12,
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              OutlinedButton.icon(
                onPressed: _repositoryLoading ? null : _configureRepository,
                icon: const Icon(Icons.add_link),
                label: Text(
                  _repositoryUrl == null ? 'Add repository' : 'Change',
                ),
              ),
              if (_repositoryUrl != null)
                OutlinedButton.icon(
                  onPressed:
                      _repositoryLoading ? null : _refreshRepository,
                  icon: _repositoryLoading
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.refresh),
                  label: const Text('Refresh'),
                ),
              if (_repositoryUrl != null)
                TextButton(
                  onPressed:
                      _repositoryLoading ? null : _removeRepository,
                  child: const Text('Remove'),
                ),
            ],
          ),
          if (_repositoryError != null) ...[
            const SizedBox(height: 8),
            Text(
              _repositoryError!,
              style: const TextStyle(
                color: AppColors.error,
                fontSize: 12,
              ),
            ),
          ],
          const SizedBox(height: 6),
          const Text(
            'Repository indexes provide extension metadata only. '
            'A manifest does not install or connect an adapter.',
            style: TextStyle(
              color: AppColors.textSecondary,
              fontSize: 11,
              height: 1.4,
            ),
          ),
        ],
      ),
    );
  }

  String _manifestStatus(String id) {
    final manifest = _repositoryManifests[id];

    if (manifest == null) {
      return 'No repository manifest found';
    }

    if (!manifest.isApiCompatible) {
      return 'Manifest v${manifest.version} · incompatible API';
    }

    return 'Manifest v${manifest.version} · API compatible';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.background,
        foregroundColor: AppColors.textPrimary,
        title: const Text('Manga Extension Center'),
        actions: [
          IconButton(
            tooltip: 'Mangayomi Catalogue',
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const MangayomiCatalogueScreen(),
                ),
              );
            },
            icon: const Icon(Icons.library_books_outlined),
          ),
        ],
      ),
      body: _loading
          ? const Center(
              child: CircularProgressIndicator(
                color: AppColors.secondary,
              ),
            )
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Text(
                  'Installed extensions',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        color: AppColors.textPrimary,
                        fontWeight: FontWeight.w700,
                      ),
                ),
                const SizedBox(height: 6),
                const Text(
                  'Only the two built-in extension entries are available.',
                  style: TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 13,
                  ),
                ),
                const SizedBox(height: 16),
                _buildRepositoryCard(),
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Shared content-rating preference',
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                              color: AppColors.textPrimary,
                              fontWeight: FontWeight.w700,
                            ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Safe: always allowed\n'
                        'Suggestive: ${_includeSuggestive ? 'allowed' : 'blocked'} '
                        '(controlled in Settings)\n'
                        'Erotica and Pornographic: blocked',
                        style: const TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 12,
                          height: 1.5,
                        ),
                      ),
                      const SizedBox(height: 6),
                      const Text(
                        'Any future authorized adapter must apply the same rating policy.',
                        style: TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                for (final extension in _extensions) ...[
                  Container(
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: ListTile(
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 8,
                      ),
                      leading: Icon(
                        extension.icon,
                        color: AppColors.secondary,
                        size: 28,
                      ),
                      title: Text(
                        extension.name,
                        style: const TextStyle(
                          color: AppColors.textPrimary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      subtitle: Padding(
                        padding: const EdgeInsets.only(top: 5),
                        child: Text(
                          '${extension.description}\n'
                          'Preinstalled entry · '
                          '${_configured.contains(extension.id) ? 'Transport configured · access not verified' : 'Installed · transport not configured'}\n'
                          '${_manifestStatus(extension.id)}',
                          style: const TextStyle(
                            color: AppColors.textSecondary,
                            fontSize: 11,
                            height: 1.4,
                          ),
                        ),
                      ),
                      isThreeLine: true,
                      trailing: _saving.contains(extension.id)
                          ? const SizedBox(
                              width: 22,
                              height: 22,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: AppColors.secondary,
                              ),
                            )
                          : Switch(
                              value: _enabled[extension.id] ?? true,
                              activeThumbColor: AppColors.secondary,
                              onChanged: (value) =>
                                  _setEnabled(extension.id, value),
                            ),
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                const SizedBox(height: 8),
                const Text(
                  'Both entries are preinstalled and use the native reader. '
                  'Reader content becomes available when their API transports '
                  'are configured in the app build.',
                  style: TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
    );
  }
}
