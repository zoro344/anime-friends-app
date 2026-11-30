import 'package:flutter/material.dart';

import '../../../../app/app_colors.dart';
import '../../../../app/app_typography.dart';
import '../../../../core/widgets/af_card.dart';
import '../../data/extension_repository_service.dart';
import '../../domain/models/extension_manifest.dart';
import 'yuzono_extension_center_screen.dart';

class ExtensionCenterScreen extends StatefulWidget {
  const ExtensionCenterScreen({super.key});

  @override
  State<ExtensionCenterScreen> createState() =>
      _ExtensionCenterScreenState();
}

class _ExtensionCenterScreenState extends State<ExtensionCenterScreen> {
  late final ExtensionRepositoryService _service;

  List<String> _repositoryUrls = [];
  final Map<String, ExtensionRepositoryManifest> _catalogues = {};

  int _selectedSection = 0;

  bool _loading = true;
  bool _adding = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _service = ExtensionRepositoryService();
    _loadRepositories();
  }

  @override
  void dispose() {
    _service.dispose();
    super.dispose();
  }

  Future<void> _loadRepositories() async {
    if (mounted) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }

    try {
      final urls = await _service.getRepositoryUrls();
      final catalogues = <String, ExtensionRepositoryManifest>{};
      final errors = <String>[];

      for (final url in urls) {
        try {
          catalogues[url] = await _service.refreshRepository(url);
        } catch (error) {
          errors.add('$url: $error');
        }
      }

      if (!mounted) return;

      setState(() {
        _repositoryUrls = urls;
        _catalogues
          ..clear()
          ..addAll(catalogues);
        _error = errors.isEmpty ? null : errors.join('\n');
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

  Future<void> _addRepository() async {
    final controller = TextEditingController();

    final rawUrl = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: const Text('Add repository'),
        content: TextField(
          controller: controller,
          keyboardType: TextInputType.url,
          autocorrect: false,
          decoration: const InputDecoration(
            hintText: 'https://example.com/repository.json',
            labelText: 'Repository manifest URL',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              Navigator.pop(dialogContext, controller.text.trim());
            },
            child: const Text('Preview'),
          ),
        ],
      ),
    );

    controller.dispose();

    if (rawUrl == null || rawUrl.isEmpty || !mounted) return;

    setState(() {
      _adding = true;
      _error = null;
    });

    try {
      final manifest = await _service.previewRepository(rawUrl);
      if (!mounted) return;

      final shouldAdd = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          backgroundColor: AppColors.surface,
          title: Text(manifest.name),
          content: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(manifest.description),
                const SizedBox(height: 12),
                Text(
                  'Repository ID: ${manifest.repositoryId}',
                  style: AppTypography.bodySmall,
                ),
                const SizedBox(height: 12),
                Text(
                  '${manifest.extensions.length} extensions found',
                  style: AppTypography.bodyMedium.copyWith(
                    color: AppColors.primary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 8),
                ...manifest.extensions.take(12).map(
                  (extension) => Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          extension.name,
                          style: AppTypography.bodyMedium,
                        ),
                        Text(
                          '${extension.author} • v${extension.version}',
                          style: AppTypography.bodySmall.copyWith(
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                if (manifest.extensions.length > 12)
                  Text(
                    'And ${manifest.extensions.length - 12} more...',
                    style: AppTypography.bodySmall,
                  ),
                const SizedBox(height: 12),
                Text(
                  'Previewing metadata does not install or execute extensions.',
                  style: AppTypography.bodySmall.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Add repository'),
            ),
          ],
        ),
      );

      if (shouldAdd == true) {
        await _service.addRepository(rawUrl);
        await _loadRepositories();
      }
    } catch (error) {
      if (mounted) {
        setState(() => _error = error.toString());
      }
    } finally {
      if (mounted) {
        setState(() => _adding = false);
      }
    }
  }

  Future<void> _removeRepository(String url) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: const Text('Remove repository?'),
        content: const Text(
          'This removes the saved repository URL from this device.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    try {
      await _service.removeRepository(url);
      await _loadRepositories();
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.background,
        foregroundColor: AppColors.textPrimary,
        title: const Text('Extensions'),
        actions: [
          if (_selectedSection == 0)
            IconButton(
              tooltip: 'Refresh repositories',
              onPressed: _loading ? null : _loadRepositories,
              icon: const Icon(Icons.refresh_rounded),
            ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 10, 18, 8),
            child: Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppColors.border),
              ),
              child: Row(
                children: [
                  _sectionButton('Repositories', 0),
                  _sectionButton('Yuzono', 1),
                ],
              ),
            ),
          ),
          Expanded(
            child: IndexedStack(
              index: _selectedSection,
              children: [
                _buildRepositoriesBody(),
                const YuzonoExtensionCenterScreen(embedded: true),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _sectionButton(String label, int index) {
    final selected = _selectedSection == index;

    return Expanded(
      child: Semantics(
        button: true,
        selected: selected,
        child: GestureDetector(
          onTap: () {
            if (_selectedSection == index) return;
            setState(() => _selectedSection = index);
          },
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            padding: const EdgeInsets.symmetric(vertical: 11),
            decoration: BoxDecoration(
              color: selected
                  ? AppColors.primary.withValues(alpha: 0.16)
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              label,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: selected
                    ? AppColors.primary
                    : AppColors.textSecondary,
                fontSize: 13,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildRepositoriesBody() {
    return _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _loadRepositories,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  AFCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Icon(
                              Icons.extension_rounded,
                              color: AppColors.primary,
                              size: 26,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                'Extension repositories',
                                style: AppTypography.bodyMedium.copyWith(
                                  color: AppColors.textPrimary,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Add repository manifest URLs to discover extensions '
                          'and view their metadata.',
                          style: AppTypography.bodySmall.copyWith(
                            color: AppColors.textSecondary,
                          ),
                        ),
                        const SizedBox(height: 14),
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton.icon(
                            onPressed: _adding ? null : _addRepository,
                            icon: const Icon(Icons.add_rounded),
                            label: Text(
                              _adding ? 'Checking repository...' : 'Add repository',
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),
                  Text(
                    'YOUR REPOSITORIES',
                    style: AppTypography.label.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 10),
                  if (_error != null) ...[
                    AFCard(
                      child: Text(
                        _error!,
                        style: AppTypography.bodySmall.copyWith(
                          color: AppColors.error,
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                  ],
                  if (_repositoryUrls.isEmpty)
                    AFCard(
                      child: Column(
                        children: [
                          const Icon(
                            Icons.inventory_2_outlined,
                            size: 34,
                            color: AppColors.iconMuted,
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'No repositories added',
                            style: AppTypography.bodyMedium.copyWith(
                              color: AppColors.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Add a compatible HTTPS repository to browse its catalogue.',
                            textAlign: TextAlign.center,
                            style: AppTypography.bodySmall.copyWith(
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    )
                  else
                    ..._repositoryUrls.map(_buildRepositoryCard),
                  const SizedBox(height: 18),
                  AFCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Compatibility and safety',
                          style: AppTypography.bodyMedium.copyWith(
                            color: AppColors.textPrimary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Only HTTPS repository URLs and the Anime Friends '
                          'manifest format are currently supported. This '
                          'screen discovers metadata only. AnymeX packages, '
                          'Wotaku listings and third-party code are not '
                          'automatically compatible or executable.',
                          style: AppTypography.bodySmall.copyWith(
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            );
  }

  Widget _buildRepositoryCard(String url) {
    final manifest = _catalogues[url];

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: AFCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.source_outlined,
                  color: AppColors.primary,
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: Text(
                    manifest?.name ?? 'Repository unavailable',
                    style: AppTypography.bodyMedium.copyWith(
                      color: AppColors.textPrimary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                PopupMenuButton<String>(
                  onSelected: (value) {
                    if (value == 'remove') _removeRepository(url);
                    if (value == 'refresh') _loadRepositories();
                  },
                  itemBuilder: (_) => const [
                    PopupMenuItem(
                      value: 'refresh',
                      child: Text('Refresh'),
                    ),
                    PopupMenuItem(
                      value: 'remove',
                      child: Text('Remove repository'),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 5),
            Text(
              url,
              style: AppTypography.bodySmall.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
            if (manifest != null) ...[
              const SizedBox(height: 8),
              Text(
                manifest.description,
                style: AppTypography.bodySmall.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                '${manifest.extensions.length} extensions discovered',
                style: AppTypography.bodySmall.copyWith(
                  color: AppColors.primary,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const Divider(height: 20),
              ...manifest.extensions.map(
                (extension) => Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(
                        Icons.extension_outlined,
                        size: 19,
                        color: AppColors.iconMuted,
                      ),
                      const SizedBox(width: 9),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              extension.name,
                              style: AppTypography.bodyMedium.copyWith(
                                color: AppColors.textPrimary,
                              ),
                            ),
                            Text(
                              '${extension.author} • v${extension.version}',
                              style: AppTypography.bodySmall.copyWith(
                                color: AppColors.textSecondary,
                              ),
                            ),
                            if (extension.description.isNotEmpty)
                              Text(
                                extension.description,
                                style: AppTypography.bodySmall.copyWith(
                                  color: AppColors.textSecondary,
                                ),
                              ),
                            Text(
                              'Capabilities: ${extension.capabilities.join(', ')}',
                              style: AppTypography.bodySmall.copyWith(
                                color: AppColors.primary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ] else
              Text(
                'Could not load this repository. Check the URL and manifest.',
                style: AppTypography.bodySmall.copyWith(
                  color: AppColors.error,
                ),
              ),
          ],
        ),
      ),
    );
  }
}
