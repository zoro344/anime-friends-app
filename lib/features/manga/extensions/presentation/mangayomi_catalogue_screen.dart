import 'package:flutter/material.dart';

import '../../../../app/app_colors.dart';
import '../data/mangayomi/mangayomi_extension_manager.dart';
import '../data/mangayomi/mangayomi_manga_catalogue.dart';

class MangayomiCatalogueScreen extends StatefulWidget {
  const MangayomiCatalogueScreen({super.key});

  @override
  State<MangayomiCatalogueScreen> createState() =>
      _MangayomiCatalogueScreenState();
}

class _MangayomiCatalogueScreenState
    extends State<MangayomiCatalogueScreen> {
  static const String _defaultRepository =
      'https://m2k3a.github.io/mangayomi-extensions/index.json';

  final MangayomiExtensionManager _manager = MangayomiExtensionManager();
  late final TextEditingController _repositoryController;

  bool _loading = true;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _repositoryController = TextEditingController(
      text: _defaultRepository,
    );
    _initialize();
  }

  @override
  void dispose() {
    _repositoryController.dispose();
    _manager.dispose();
    super.dispose();
  }

  Future<void> _initialize() async {
    try {
      await _manager.initialize();
      await _manager.refreshAll();
    } catch (error) {
      if (mounted) {
        setState(() => _error = error.toString());
      }
    } finally {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  Future<void> _perform(Future<void> Function() operation) async {
    if (_busy) return;

    setState(() {
      _busy = true;
      _error = null;
    });

    try {
      await operation();
    } catch (error) {
      if (mounted) {
        setState(() => _error = error.toString());
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  Future<void> _addRepository() async {
    final value = _repositoryController.text.trim();
    if (value.isEmpty) {
      setState(() => _error = 'Enter a repository URL.');
      return;
    }

    await _perform(() async {
      await _manager.addRepository(value);
      await _manager.refreshRepository(value);
      _repositoryController.clear();
    });
  }

  Future<void> _refreshRepository(String url) async {
    await _perform(() async {
      await _manager.refreshRepository(url);
    });
  }

  Future<void> _removeRepository(String url) async {
    await _perform(() async {
      await _manager.removeRepository(url);
    });
  }

  Future<void> _saveMetadata(String key) async {
    await _perform(() async {
      await _manager.saveSourceMetadata(key);
    });
  }

  Future<void> _removeMetadata(String key) async {
    await _perform(() async {
      await _manager.removeSourceMetadata(key);
    });
  }

  Future<void> _setEnabled(String key, bool enabled) async {
    await _perform(() async {
      await _manager.setEnabled(key, enabled);
    });
  }

  @override
  Widget build(BuildContext context) {
    final repositories = _manager.repositories;
    final savedSources = _manager.savedSources;
    final savedByKey = {
      for (final source in savedSources) source.entry.key: source,
    };

    // NSFW catalogue entries are deliberately excluded from this screen.
    final entries = _manager.catalogueEntries
        .where((entry) => !entry.isNsfw)
        .toList()
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));

    final repositoryErrors = _manager.repositoryErrors;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.background,
        foregroundColor: AppColors.textPrimary,
        title: const Text('Mangayomi Catalogue'),
      ),
      body: _loading
          ? const Center(
              child: CircularProgressIndicator(
                color: AppColors.primary,
              ),
            )
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                _informationCard(),
                const SizedBox(height: 16),
                _sectionTitle('Repository'),
                const SizedBox(height: 8),
                TextField(
                  controller: _repositoryController,
                  enabled: !_busy,
                  keyboardType: TextInputType.url,
                  style: const TextStyle(color: AppColors.textPrimary),
                  decoration: InputDecoration(
                    hintText: 'https://example.com/index.json',
                    hintStyle:
                        const TextStyle(color: AppColors.textDisabled),
                    filled: true,
                    fillColor: AppColors.surface,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide:
                          const BorderSide(color: AppColors.border),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide:
                          const BorderSide(color: AppColors.border),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: _busy ? null : _addRepository,
                    icon: const Icon(Icons.add_link),
                    label: const Text('Add and refresh repository'),
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      foregroundColor: AppColors.background,
                    ),
                  ),
                ),
                if (repositories.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  ...repositories.map(
                    (repository) => Card(
                      color: AppColors.surface,
                      child: ListTile(
                        dense: true,
                        title: Text(
                          repository.name,
                          style: const TextStyle(
                            color: AppColors.textPrimary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        subtitle: Text(
                          repository.url.toString(),
                          style: const TextStyle(
                            color: AppColors.textSecondary,
                            fontSize: 11,
                          ),
                        ),
                        trailing: Wrap(
                          spacing: 0,
                          children: [
                            IconButton(
                              tooltip: 'Refresh repository',
                              onPressed: _busy
                                  ? null
                                  : () => _refreshRepository(
                                        repository.url.toString(),
                                      ),
                              icon: const Icon(
                                Icons.refresh,
                                color: AppColors.primary,
                              ),
                            ),
                            IconButton(
                              tooltip: 'Remove repository',
                              onPressed: _busy
                                  ? null
                                  : () => _removeRepository(
                                        repository.url.toString(),
                                      ),
                              icon: const Icon(
                                Icons.delete_outline,
                                color: AppColors.error,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
                if (repositoryErrors.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  _sectionTitle('Repository warnings'),
                  ...repositoryErrors.map(
                    (error) => _messageCard(
                      error,
                      color: AppColors.accentOrange,
                    ),
                  ),
                ],
                if (_error != null) ...[
                  const SizedBox(height: 8),
                  _messageCard(_error!, color: AppColors.error),
                ],
                const SizedBox(height: 20),
                _sectionTitle('Catalogue'),
                const SizedBox(height: 4),
                Text(
                  '${entries.length} manga source entries',
                  style: const TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 12,
                  ),
                ),
                const SizedBox(height: 8),
                if (entries.isEmpty)
                  _messageCard(
                    repositories.isEmpty
                        ? 'Add a repository to load its manga catalogue.'
                        : 'No manga entries are currently available. Refresh the repository or check its warnings above.',
                  )
                else
                  ...entries.map(
                    (entry) => _catalogueCard(
                      entry,
                      saved: savedByKey[entry.key],
                    ),
                  ),
                const SizedBox(height: 20),
                _sectionTitle('Saved metadata'),
                const SizedBox(height: 8),
                if (savedSources.isEmpty)
                  _messageCard('No source metadata has been saved yet.')
                else
                  ...savedSources
                      .where((source) => !source.entry.isNsfw)
                      .map(_savedSourceCard),
                const SizedBox(height: 24),
              ],
            ),
    );
  }

  Widget _informationCard() {
    return Card(
      color: AppColors.surfaceElevated,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: AppColors.border),
      ),
      child: const Padding(
        padding: EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.info_outline, color: AppColors.primary),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Metadata-only catalogue',
                    style: TextStyle(
                      color: AppColors.textPrimary,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
            SizedBox(height: 8),
            Text(
              'This screen reads repository catalogue information and saves '
              'source metadata only. It does not download or execute source '
              'code, install a reader adapter, or activate a manga source. '
              'Existing MangaDex and built-in extension behaviour is unchanged.',
              style: TextStyle(
                color: AppColors.textSecondary,
                height: 1.4,
                fontSize: 12,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _sectionTitle(String value) {
    return Text(
      value,
      style: const TextStyle(
        color: AppColors.textPrimary,
        fontSize: 17,
        fontWeight: FontWeight.bold,
      ),
    );
  }

  Widget _messageCard(String value, {Color color = AppColors.textSecondary}) {
    return Card(
      color: AppColors.surface,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Text(
          value,
          style: TextStyle(color: color, fontSize: 12),
        ),
      ),
    );
  }

  Widget _catalogueCard(
    MangayomiMangaCatalogueEntry entry, {
    required MangayomiSavedSource? saved,
  }) {
    return Card(
      color: AppColors.surface,
      margin: const EdgeInsets.only(bottom: 8),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: AppColors.border),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              entry.name,
              style: const TextStyle(
                color: AppColors.textPrimary,
                fontWeight: FontWeight.w600,
                fontSize: 15,
              ),
            ),
            const SizedBox(height: 5),
            Text(
              'Language: ${entry.language}  •  Version: ${entry.version}',
              style: const TextStyle(
                color: AppColors.textSecondary,
                fontSize: 12,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              'Code: ${entry.codeLanguage.name}  •  ID: ${entry.id}',
              style: const TextStyle(
                color: AppColors.textSecondary,
                fontSize: 11,
              ),
            ),
            const SizedBox(height: 10),
            if (saved == null)
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: _busy
                      ? null
                      : () => _saveMetadata(entry.key),
                  icon: const Icon(Icons.bookmark_add_outlined),
                  label: const Text('Save metadata'),
                ),
              )
            else
              Column(
                children: [
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: _busy
                          ? null
                          : () => _saveMetadata(entry.key),
                      icon: const Icon(Icons.sync),
                      label: const Text('Update saved metadata'),
                    ),
                  ),
                  const SizedBox(height: 6),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: _busy
                          ? null
                          : () => _removeMetadata(entry.key),
                      icon: const Icon(Icons.bookmark_remove_outlined),
                      label: const Text('Remove saved metadata'),
                    ),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  Widget _savedSourceCard(MangayomiSavedSource source) {
    final entry = source.entry;

    return Card(
      color: AppColors.surface,
      margin: const EdgeInsets.only(bottom: 8),
      child: Column(
        children: [
          SwitchListTile(
            value: source.enabled,
            onChanged: _busy
                ? null
                : (value) => _setEnabled(entry.key, value),
            activeThumbColor: AppColors.primary,
            title: Text(
              entry.name,
              style: const TextStyle(color: AppColors.textPrimary),
            ),
            subtitle: Text(
              'Saved metadata • ${entry.version}',
              style: const TextStyle(
                color: AppColors.textSecondary,
                fontSize: 11,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
            child: Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: _busy
                    ? null
                    : () => _removeMetadata(entry.key),
                icon: const Icon(Icons.delete_outline),
                label: const Text('Remove metadata'),
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.error,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
