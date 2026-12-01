import 'package:flutter/material.dart';

import '../../data/anymex/anymex_bridge_service.dart';

import '../../../../app/app_colors.dart';
import '../../../../app/app_typography.dart';
import '../../../../core/widgets/af_card.dart';
import '../../data/extension_repository_service.dart';
import '../../data/downloads/extension_download_service.dart';
import '../../data/mihon/mihon_repository_service.dart';
import '../../data/yuzono/yuzono_repository_service.dart';
import '../../domain/models/extension_manifest.dart';

class ExtensionCenterScreen extends StatefulWidget {
  const ExtensionCenterScreen({super.key});

  @override
  State<ExtensionCenterScreen> createState() =>
      _ExtensionCenterScreenState();
}

class _ExtensionCenterScreenState extends State<ExtensionCenterScreen> {
  late final ExtensionRepositoryService _service;
  late final YuzonoRepositoryService _yuzonoService;
  late final MihonRepositoryService _mihonService;
  late final ExtensionDownloadService _downloadService;
  final Set<String> _downloadingPackages = {};
  List<YuzonoExtensionEntry> _yuzonoEntries = [];
  List<MihonExtensionEntry> _mihonEntries = [];
  bool _mihonLoading = true;
  String? _mihonError;
  bool _yuzonoLoading = true;
  String? _yuzonoError;
  String _storeSearch = '';
  String _selectedLanguage = 'All languages';
  String _selectedCapability = 'All capabilities';

  List<String> _repositoryUrls = [];
  final Map<String, ExtensionRepositoryManifest> _catalogues = {};

  int _selectedSection = 0;
  bool _anymexLoading = false;
  String? _anymexError;
  int _selectedMediaSection = 0;

  bool _loading = true;
  bool _adding = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _service = ExtensionRepositoryService();
    _yuzonoService = YuzonoRepositoryService();
    _mihonService = MihonRepositoryService();
    _downloadService = ExtensionDownloadService();
    _loadRepositories();
    _loadYuzonoIndex();
    _loadMihonIndex();
    _initializeAnymeX();
  }

  @override
  void dispose() {
    _service.dispose();
    _yuzonoService.dispose();
    _mihonService.dispose();
    _downloadService.dispose();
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
        title: Text(
          _selectedSection == 0
              ? 'Extension Center'
              : _selectedSection == 1
                  ? '2nd Extension Center'
                  : 'Downloads',
        ),
        actions: [
          if (_selectedSection == 0 || _selectedSection == 1)
            IconButton(
              tooltip: _selectedSection == 0
                  ? 'Refresh repositories'
                  : 'Refresh 2nd Extension Center metadata',
              onPressed: _selectedSection == 0
                  ? (_loading ? null : _refreshStore)
                  : (_anymexLoading ? null : _refreshAnymeXMetadata),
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
                  _mainSectionButton('Extension Center', 0),
                  _mainSectionButton('2nd Extension Center', 1),
                  _mainSectionButton('Downloads', 2),
                ],
              ),
            ),
          ),
          Expanded(
            child: _selectedSection == 0
                ? _buildRepositoriesBody()
                : _selectedSection == 1
                    ? _buildAnymeXBody()
                    : _buildDownloadedBody(),
          ),
        ],
      ),
    );
  }

  Widget _mainSectionButton(String label, int index) {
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

  Widget _mediaSectionButton(String label, int index) {
    final selected = _selectedMediaSection == index;
    return Expanded(
      child: GestureDetector(
        onTap: () {
          if (_selectedMediaSection == index) return;
          setState(() {
            _selectedMediaSection = index;
            _selectedCapability = "All capabilities";
            _selectedLanguage = "All languages";
          });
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
              color: selected ? AppColors.primary : AppColors.textSecondary,
              fontSize: 13,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _initializeAnymeX() async {
    if (_anymexLoading || !mounted) return;

    setState(() {
      _anymexLoading = true;
      _anymexError = null;
    });

    try {
      await AnymeXBridgeService.initialize();

      await AnymeXBridgeService.refreshSourceMetadata();
      if (!mounted) return;
    } catch (error) {
      if (!mounted) return;
      setState(() => _anymexError = error.toString());
    } finally {
      if (mounted) {
        setState(() => _anymexLoading = false);
      }
    }
  }

  Future<void> _refreshAnymeXMetadata() async {
    if (_anymexLoading || !mounted) return;

    setState(() {
      _anymexLoading = true;
      _anymexError = null;
    });

    try {
      if (!AnymeXBridgeService.isInitialized) {
        await AnymeXBridgeService.initialize();
      }

      await AnymeXBridgeService.refreshSourceMetadata();
      if (!mounted) return;
    } catch (error) {
      if (!mounted) return;
      setState(() => _anymexError = error.toString());
    } finally {
      if (mounted) {
        setState(() => _anymexLoading = false);
      }
    }
  }

  Widget _buildAnymeXBody() {
    final initialized = AnymeXBridgeService.isInitialized;
    final managerCount = AnymeXBridgeService.registeredManagerCount;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          '2nd Extension Center',
          style: AppTypography.bodyMedium.copyWith(
            color: AppColors.textPrimary,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 10),
        AFCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    initialized
                        ? Icons.check_circle_outline_rounded
                        : Icons.info_outline_rounded,
                    color: initialized
                        ? AppColors.primary
                        : AppColors.textSecondary,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      initialized
                          ? 'Bridge initialized'
                          : 'Bridge not initialized',
                      style: AppTypography.bodyMedium.copyWith(
                        color: AppColors.textPrimary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                'Registered managers: $managerCount',
                style: AppTypography.bodySmall.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                'Metadata only. This section does not install, execute, '
                'or open extensions.',
                style: AppTypography.bodySmall.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: Text(
                'Source catalogue verification',
                style: AppTypography.bodyMedium.copyWith(
                  color: AppColors.textPrimary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            if (_anymexLoading)
              const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
          ],
        ),
        if (_anymexError != null) ...[
          const SizedBox(height: 10),
          AFCard(
            child: Text(
              'Could not refresh 2nd Extension Center metadata: '
              '$_anymexError',
              style: AppTypography.bodySmall.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
          ),
        ],
        const SizedBox(height: 10),
        AFCard(
          child: Text(
            initialized
                ? 'AnymeX catalogue metadata may be loaded, but its safety '
                  'classification cannot be reliably verified. Sources are '
                  'therefore not displayed here.'
                : 'The bridge is not initialized. Source metadata is unavailable.',
            style: AppTypography.bodySmall.copyWith(
              color: AppColors.textSecondary,
            ),
          ),
        ),

      ],
    );
  }

  Widget _buildDownloadedBody() {
    return FutureBuilder<List<DownloadedExtension>>(
      future: _downloadService.getDownloads(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return Center(child: Text("Could not load downloads."));
        }
        final items = snapshot.data ?? [];
        if (items.isEmpty) {
          return Center(
            child: Text(
              "No extensions downloaded yet.",
              style: AppTypography.bodyMedium.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
          );
        }
        return ListView(
          padding: const EdgeInsets.all(16),
          children: items.map((item) => Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: AFCard(
              child: Row(children: [
                const Icon(Icons.extension_rounded,
                    color: AppColors.primary),
                const SizedBox(width: 10),
                Expanded(child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(item.name,
                      style: AppTypography.bodyMedium.copyWith(
                        color: AppColors.textPrimary)),
                    Text("v" + item.version + " • " + item.language + " • APK",
                      style: AppTypography.bodySmall.copyWith(
                        color: AppColors.textSecondary)),
                  ],
                )),
                IconButton(
                  tooltip: "Delete download",
                  icon: const Icon(Icons.delete_outline_rounded),
                  onPressed: () async {
                    await _downloadService.delete(item);
                    if (mounted) setState(() {});
                  },
                ),
              ]),
            ),
          )).toList(),
        );
      },
    );
  }

  Widget _buildRepositoriesBody() {
    final languages = <String>{
      'All languages',
      ..._yuzonoEntries.map((entry) => entry.language),
      ..._yuzonoEntries.expand(
        (entry) => entry.sources.map((source) => source.language),
      ),
    }.where((language) => language.trim().isNotEmpty).toList()
      ..sort((a, b) {
        if (a == 'All languages') return -1;
        if (b == 'All languages') return 1;
        return a.compareTo(b);
      });

    return RefreshIndicator(
              onRefresh: _refreshStore,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Container(
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: Row(
                      children: [
                        _mediaSectionButton("Anime", 0),
                        _mediaSectionButton("Manga", 1),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    onChanged: (value) => setState(() => _storeSearch = value),
                    decoration: const InputDecoration(
                      hintText: 'Search extensions and sources',
                      prefixIcon: Icon(Icons.search_rounded),
                    ),
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    value: languages.contains(_selectedLanguage)
                        ? _selectedLanguage
                        : 'All languages',
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Filter Yuzono by language',
                    ),
                    items: languages.map((language) {
                      return DropdownMenuItem<String>(
                        value: language,
                        child: Text(language),
                      );
                    }).toList(),
                    onChanged: (language) {
                      if (language != null) {
                        setState(() => _selectedLanguage = language);
                      }
                    },
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    value: _selectedCapability,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Filter custom extensions by capability',
                    ),
                    items: [
                      "All capabilities",
                      ...(_selectedMediaSection == 0
                          ? [
                              "Anime search",
                              "Anime details",
                              "Episode list",
                              "Stream resolver",
                              "Subtitle metadata",
                            ]
                          : [
                              "Manga search",
                              "Manga details",
                              "Chapter list",
                              "Page resolver",
                            ]),
                    ].map((value) => DropdownMenuItem<String>(
                      value: value,
                      child: Text(value),
                    )).toList(),
                    onChanged: (value) {
                      if (value != null) {
                        setState(() => _selectedCapability = value);
                      }
                    },
                  ),
                  const SizedBox(height: 12),
                  if (_loading) const LinearProgressIndicator(),
                  const SizedBox(height: 12),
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
                    ..._repositoryUrls.where((url) => _matchesRepositorySearch(url) && _repositoryHasSelectedMedia(url)).map(_buildRepositoryCard),
                  const SizedBox(height: 18),
                  if (_selectedMediaSection == 0) _buildYuzonoSection() else _buildMihonSection(),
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



  bool _repositoryHasSelectedMedia(String url) {
    final extensions = _catalogues[url]?.extensions ?? [];
    return extensions.any(_matchesCapability);
  }

  bool _matchesCapability(ExtensionManifest extension) {
    const animeCapabilities = {
      "anime_search",
      "anime_details",
      "episode_list",
      "stream_resolve",
      "subtitle_metadata",
    };
    const mangaCapabilities = {
      "manga_search",
      "manga_details",
      "chapter_list",
      "page_resolve",
    };
    const capabilityIds = {
      "Anime search": "anime_search",
      "Anime details": "anime_details",
      "Episode list": "episode_list",
      "Stream resolver": "stream_resolve",
      "Subtitle metadata": "subtitle_metadata",
      "Manga search": "manga_search",
      "Manga details": "manga_details",
      "Chapter list": "chapter_list",
      "Page resolver": "page_resolve",
    };
    final allowed = _selectedMediaSection == 0
        ? animeCapabilities
        : mangaCapabilities;
    if (!extension.capabilities.any(allowed.contains)) return false;
    if (_selectedCapability == "All capabilities") return true;
    return extension.capabilities.contains(
      capabilityIds[_selectedCapability],
    );
  }

  bool _matchesRepositorySearch(String url) {
    final query = _storeSearch.trim().toLowerCase();
    if (query.isEmpty) return true;

    if (url.toLowerCase().contains(query)) return true;

    final manifest = _catalogues[url];
    if (manifest == null) return false;

    return manifest.name.toLowerCase().contains(query) ||
        manifest.extensions.any(
          (extension) => extension.name.toLowerCase().contains(query),
        );
  }

  bool _matchesYuzonoSearch(YuzonoExtensionEntry entry) {
    if (_selectedLanguage != 'All languages') {
      final selected = _selectedLanguage.toLowerCase();
      final matchesLanguage =
          entry.language.toLowerCase() == selected ||
          entry.sources.any(
            (source) => source.language.toLowerCase() == selected,
          );
      if (!matchesLanguage) return false;
    }

    final query = _storeSearch.trim().toLowerCase();
    if (query.isEmpty) return true;

    return entry.name.toLowerCase().contains(query) ||
        entry.packageName.toLowerCase().contains(query) ||
        entry.language.toLowerCase().contains(query) ||
        entry.sources.any(
          (source) =>
              source.name.toLowerCase().contains(query) ||
              source.language.toLowerCase().contains(query),
        );
  }

  Future<void> _loadYuzonoIndex() async {
    if (mounted) {
      setState(() {
        _yuzonoLoading = true;
        _yuzonoError = null;
      });
    }

    try {
      final entries = await _yuzonoService.fetchIndex();
      if (!mounted) return;
      setState(() {
        _yuzonoEntries = entries.where((entry) => !entry.isNsfw).toList();
        _yuzonoLoading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _yuzonoError = error.toString();
        _yuzonoLoading = false;
      });
    }
  }

  Future<void> _loadMihonIndex() async {
    if (mounted) {
      setState(() {
        _mihonLoading = true;
        _mihonError = null;
      });
    }
    try {
      final entries = await _mihonService.loadAll();
      if (!mounted) return;
      setState(() {
        _mihonEntries = entries;
        _mihonLoading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _mihonError = error.toString();
        _mihonLoading = false;
      });
    }
  }

  Future<void> _downloadMihonEntry(MihonExtensionEntry entry) async {
    if (_downloadingPackages.contains(entry.packageName)) return;
    setState(() => _downloadingPackages.add(entry.packageName));
    try {
      await _downloadService.downloadPackage(
        packageName: entry.packageName,
        name: entry.name,
        version: entry.version,
        language: 'Multiple',
        apkUrl: entry.apkUrl,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${entry.name} downloaded successfully.')),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Download failed: $error')),
      );
    } finally {
      if (mounted) {
        setState(() => _downloadingPackages.remove(entry.packageName));
      }
    }
  }

  Widget _buildMihonSection() {
    final query = _storeSearch.trim().toLowerCase();
    final entries = _mihonEntries.where((entry) {
      if (query.isEmpty) return true;
      return entry.name.toLowerCase().contains(query) ||
          entry.packageName.toLowerCase().contains(query) ||
          entry.sources.any((source) => source.toLowerCase().contains(query));
    }).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 24),
        Text(
          'MIHON MANGA EXTENSIONS',
          style: AppTypography.label.copyWith(
            color: AppColors.textSecondary,
          ),
        ),
        const SizedBox(height: 10),
        if (_mihonLoading)
          const Center(
            child: Padding(
              padding: EdgeInsets.all(20),
              child: CircularProgressIndicator(),
            ),
          )
        else if (_mihonError != null && _mihonEntries.isEmpty)
          AFCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Could not load Mihon catalogues: $_mihonError',
                  style: AppTypography.bodySmall.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
                TextButton.icon(
                  onPressed: _loadMihonIndex,
                  icon: const Icon(Icons.refresh_rounded),
                  label: const Text('Retry'),
                ),
              ],
            ),
          )
        else if (entries.isEmpty)
          AFCard(
            child: Text(
              _mihonEntries.isEmpty
                  ? 'No Mihon extensions are currently available.'
                  : 'No Mihon extensions match this search.',
              style: AppTypography.bodySmall.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
          )
        else
          ...entries.map((entry) {
            final downloading =
                _downloadingPackages.contains(entry.packageName);
            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: AFCard(
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        entry.name,
                        style: AppTypography.bodyMedium.copyWith(
                          color: AppColors.textPrimary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    FilledButton(
                      onPressed: downloading
                          ? null
                          : () => _downloadMihonEntry(entry),
                      child: downloading
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                              ),
                            )
                          : const Text('Download'),
                    ),
                  ],
                ),
              ),
            );
          }),
      ],
    );
  }

  Future<void> _refreshStore() async {
    await Future.wait([
      _loadRepositories(),
      _loadYuzonoIndex(),
      _loadMihonIndex(),
    ]);
  }

  Widget _buildYuzonoSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 24),
        Text(
          'YUZONO CATALOGUE',
          style: AppTypography.label.copyWith(
            color: AppColors.textSecondary,
          ),
        ),
        const SizedBox(height: 10),
        if (_yuzonoLoading)
          const Center(
            child: Padding(
              padding: EdgeInsets.all(20),
              child: CircularProgressIndicator(),
            ),
          )
        else if (_yuzonoError != null)
          AFCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Could not load Yuzono catalogue',
                  style: AppTypography.bodyMedium.copyWith(
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  _yuzonoError!,
                  style: AppTypography.bodySmall.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
                TextButton.icon(
                  onPressed: _loadYuzonoIndex,
                  icon: const Icon(Icons.refresh_rounded),
                  label: const Text('Retry'),
                ),
              ],
            ),
          )
        else if (_yuzonoEntries.isEmpty)
          AFCard(
            child: Text(
              'No Yuzono entries are currently available.',
              style: AppTypography.bodySmall.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
          )
        else if (_yuzonoEntries.where(_matchesYuzonoSearch).isEmpty)
          AFCard(
            child: Text(
              'No Yuzono entries match this search.',
              style: AppTypography.bodySmall.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
          )
        else
          ..._yuzonoEntries.where(_matchesYuzonoSearch).map(_buildYuzonoEntryCard),
      ],
    );
  }

  Widget _buildYuzonoEntryCard(YuzonoExtensionEntry entry) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: AFCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              entry.name,
              style: AppTypography.bodyMedium.copyWith(
                color: AppColors.textPrimary,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 5),
            Text(
              'v${entry.version} • ${entry.language}',
              style: AppTypography.bodySmall.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: 5),
            Text(
              '${entry.sources.length} source(s) • Catalogue metadata only',
              style: AppTypography.bodySmall.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRepositoryCard(String url) {
    final manifest = _catalogues[url];
    final matchingExtensions =
        manifest?.extensions.where(_matchesCapability).toList() ?? [];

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
                '${matchingExtensions.length} extensions match the filter',
                style: AppTypography.bodySmall.copyWith(
                  color: AppColors.primary,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const Divider(height: 20),
              if (matchingExtensions.isEmpty)
                Text(
                  'No extensions match the selected capability.',
                  style: AppTypography.bodySmall.copyWith(
                    color: AppColors.textSecondary,
                  ),
                )
              else
                ...matchingExtensions.map(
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
