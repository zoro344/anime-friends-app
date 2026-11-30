import 'package:flutter/material.dart';

import '../../../../app/app_colors.dart';
import '../../../../app/app_typography.dart';
import '../../../../core/widgets/af_card.dart';
import '../../data/yuzono/yuzono_repository_service.dart';

class YuzonoExtensionCenterScreen extends StatefulWidget {
  final bool embedded;

  const YuzonoExtensionCenterScreen({
    super.key,
    this.embedded = false,
  });

  @override
  State<YuzonoExtensionCenterScreen> createState() =>
      _YuzonoExtensionCenterScreenState();
}

class _YuzonoExtensionCenterScreenState
    extends State<YuzonoExtensionCenterScreen> {
  late final YuzonoRepositoryService _service;

  List<YuzonoExtensionEntry> _entries = [];
  bool _loading = true;
  String? _error;
  String _search = '';
  String _language = 'all';

  @override
  void initState() {
    super.initState();
    _service = YuzonoRepositoryService();
    _loadIndex();
  }

  @override
  void dispose() {
    _service.dispose();
    super.dispose();
  }

  Future<void> _loadIndex() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final entries = await _service.fetchIndex();

      if (!mounted) return;

      setState(() {
        // Never expose entries marked as NSFW in this catalogue.
        _entries = entries.where((entry) => !entry.isNsfw).toList();
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;

      setState(() {
        _error = error.toString();
        _loading = false;
      });
    }
  }

  List<String> get _languages {
    final values = <String>{};

    for (final entry in _entries) {
      values.add(entry.language);
      for (final source in entry.sources) {
        values.add(source.language);
      }
    }

    final result = values.toList()..sort();
    return ['all', ...result.where((value) => value != 'all')];
  }

  List<YuzonoExtensionEntry> get _filteredEntries {
    final query = _search.trim().toLowerCase();

    return _entries.where((entry) {
      final matchesLanguage = _language == 'all' ||
          entry.language == _language ||
          entry.sources.any((source) => source.language == _language);

      final matchesSearch = query.isEmpty ||
          entry.name.toLowerCase().contains(query) ||
          entry.packageName.toLowerCase().contains(query) ||
          entry.sources.any(
            (source) => source.name.toLowerCase().contains(query),
          );

      return matchesLanguage && matchesSearch;
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final visibleEntries = _filteredEntries;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: widget.embedded
          ? null
          : AppBar(
              backgroundColor: AppColors.background,
              foregroundColor: AppColors.textPrimary,
              title: const Text('Yuzono Extensions'),
              actions: [
                IconButton(
                  tooltip: 'Refresh catalogue',
                  onPressed: _loading ? null : _loadIndex,
                  icon: const Icon(Icons.refresh_rounded),
                ),
              ],
            ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: AFCard(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(
                        Icons.extension_rounded,
                        color: AppColors.primary,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Independent Yuzono repository',
                          style: AppTypography.bodyMedium.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      if (widget.embedded)
                        IconButton(
                          tooltip: 'Refresh Yuzono catalogue',
                          onPressed: _loading ? null : _loadIndex,
                          icon: const Icon(Icons.refresh_rounded),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Browse compatible extension metadata from the Yuzono '
                    'index. This catalogue does not install or run APKs.',
                    style: AppTypography.bodySmall.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'NSFW entries are excluded.',
                    style: AppTypography.bodySmall.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: TextField(
              onChanged: (value) => setState(() => _search = value),
              decoration: InputDecoration(
                hintText: 'Search extensions or sources',
                prefixIcon: const Icon(Icons.search_rounded),
                filled: true,
                fillColor: AppColors.surface,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
            child: DropdownButtonFormField<String>(
              value: _language,
              isExpanded: true,
              dropdownColor: AppColors.surface,
              decoration: InputDecoration(
                labelText: 'Language',
                filled: true,
                fillColor: AppColors.surface,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide.none,
                ),
              ),
              items: _languages.map((language) {
                return DropdownMenuItem<String>(
                  value: language,
                  child: Text(
                    language == 'all' ? 'All languages' : language,
                  ),
                );
              }).toList(),
              onChanged: (value) {
                if (value != null) {
                  setState(() => _language = value);
                }
              },
            ),
          ),
          Expanded(
            child: _buildCatalogue(visibleEntries),
          ),
        ],
      ),
    );
  }

  Widget _buildCatalogue(List<YuzonoExtensionEntry> entries) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.cloud_off_rounded,
                size: 42,
                color: AppColors.iconMuted,
              ),
              const SizedBox(height: 12),
              Text(
                'Could not load Yuzono',
                style: AppTypography.bodyMedium,
              ),
              const SizedBox(height: 6),
              Text(
                _error!,
                textAlign: TextAlign.center,
                style: AppTypography.bodySmall.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: _loadIndex,
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('Retry'),
              ),
            ],
          ),
        ),
      );
    }

    if (entries.isEmpty) {
      return Center(
        child: Text(
          'No matching extensions found.',
          style: AppTypography.bodyMedium.copyWith(
            color: AppColors.textSecondary,
          ),
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      itemCount: entries.length,
      itemBuilder: (context, index) {
        return _buildEntryCard(entries[index]);
      },
    );
  }

  Widget _buildEntryCard(YuzonoExtensionEntry entry) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: AFCard(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(
                  Icons.extension_rounded,
                  color: AppColors.primary,
                  size: 26,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        entry.name,
                        style: AppTypography.bodyMedium.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'v${entry.version} • ${entry.language}',
                        style: AppTypography.bodySmall.copyWith(
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              entry.packageName,
              style: AppTypography.bodySmall.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Text(
                  '${entry.sources.length} source(s)',
                  style: AppTypography.bodySmall,
                ),
                const Spacer(),
                if (entry.isTorrent)
                  Text(
                    'Torrent source',
                    style: AppTypography.bodySmall.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  ),
              ],
            ),
            if (entry.sources.isNotEmpty) ...[
              const SizedBox(height: 8),
              ExpansionTile(
                tilePadding: EdgeInsets.zero,
                childrenPadding: const EdgeInsets.only(bottom: 6),
                title: Text(
                  'View source details',
                  style: AppTypography.bodySmall.copyWith(
                    color: AppColors.primary,
                  ),
                ),
                children: entry.sources.map((source) {
                  return ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: Text(source.name),
                    subtitle: Text(
                      '${source.language} • ${source.baseUrl.host}',
                    ),
                  );
                }).toList(),
              ),
            ],
            const SizedBox(height: 4),
            Text(
              'Catalogue entry only — not installed',
              style: AppTypography.bodySmall.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
