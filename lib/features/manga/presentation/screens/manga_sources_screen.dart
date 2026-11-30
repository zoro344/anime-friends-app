import 'package:flutter/material.dart';

import '../../../../app/app_colors.dart';
import '../../data/mangayomi/mangayomi_source_manager.dart';

class MangaSourcesScreen extends StatefulWidget {
  const MangaSourcesScreen({super.key});

  @override
  State<MangaSourcesScreen> createState() => _MangaSourcesScreenState();
}

class _MangaSourcesScreenState extends State<MangaSourcesScreen> {
  final MangaYomiSourceManager _manager = MangaYomiSourceManager();
  final List<InstalledMangaYomiSource> _sources = [];
  bool _loading = true;
  bool _adding = false;
  String _error = '';

  @override
  void initState() {
    super.initState();
    _loadSources();
  }

  @override
  void dispose() {
    _manager.dispose();
    super.dispose();
  }

  Future<void> _loadSources() async {
    try {
      final sources = await _manager.getSources();
      if (!mounted) return;
      setState(() {
        _sources
          ..clear()
          ..addAll(sources);
        _loading = false;
        _error = '';
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = error.toString();
      });
    }
  }

  Future<void> _showAddDialog() async {
    final name = TextEditingController();
    final version = TextEditingController(text: 'Unknown');
    final scriptUrl = TextEditingController();
    final baseUrl = TextEditingController();
    final formKey = GlobalKey<FormState>();

    final values = await showDialog<List<String>>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: const Text(
          'Add MangaYomi source',
          style: TextStyle(color: Colors.white),
        ),
        content: Form(
          key: formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _field(name, 'Source name'),
                const SizedBox(height: 10),
                _field(version, 'Version'),
                const SizedBox(height: 10),
                _field(scriptUrl, 'HTTPS JavaScript URL'),
                const SizedBox(height: 10),
                _field(baseUrl, 'HTTPS source base URL'),
                const SizedBox(height: 12),
                const Text(
                  'Only add scripts from sources you trust. Extension code runs inside the app.',
                  style: TextStyle(color: Colors.white60, fontSize: 12),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              if (formKey.currentState!.validate()) {
                Navigator.pop(dialogContext, [
                  name.text.trim(),
                  version.text.trim(),
                  scriptUrl.text.trim(),
                  baseUrl.text.trim(),
                ]);
              }
            },
            child: const Text('Add source'),
          ),
        ],
      ),
    );

    name.dispose();
    version.dispose();
    scriptUrl.dispose();
    baseUrl.dispose();

    if (values == null || !mounted) return;

    setState(() {
      _adding = true;
      _error = '';
    });

    try {
      await _manager.addSource(
        name: values[0],
        version: values[1],
        scriptUrl: values[2],
        baseUrl: values[3],
      );
      await _loadSources();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Manga source added.')),
      );
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _adding = false);
    }
  }

  Widget _field(TextEditingController controller, String label) {
    return TextFormField(
      controller: controller,
      style: const TextStyle(color: Colors.white),
      decoration: InputDecoration(
        labelText: label,
        labelStyle: const TextStyle(color: Colors.white60),
        filled: true,
        fillColor: AppColors.background,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
      ),
      validator: (value) =>
          value == null || value.trim().isEmpty ? 'Required' : null,
    );
  }

  Future<void> _removeSource(InstalledMangaYomiSource source) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: const Text(
          'Remove source?',
          style: TextStyle(color: Colors.white),
        ),
        content: Text(
          'Remove ${source.name} from your installed sources?',
          style: const TextStyle(color: Colors.white70),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );

    if (confirmed != true) return;
    await _manager.removeSource(source.id);
    await _loadSources();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.background,
        foregroundColor: Colors.white,
        title: const Text('Manga Sources'),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text(
            'MangaYomi-compatible JavaScript sources',
            style: TextStyle(color: Colors.white70),
          ),
          const SizedBox(height: 8),
          const Text(
            'Sources are stored on this device. Add only scripts from repositories you trust.',
            style: TextStyle(color: Colors.white54, fontSize: 12),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: _adding ? null : _showAddDialog,
            icon: const Icon(Icons.add),
            label: Text(_adding ? 'Adding source…' : 'Add source'),
          ),
          if (_error.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(_error, style: const TextStyle(color: Colors.redAccent)),
          ],
          const SizedBox(height: 16),
          if (_loading)
            const Center(child: CircularProgressIndicator())
          else if (_sources.isEmpty)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Text(
                'No manga sources installed yet.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.white54),
              ),
            )
          else
            for (final source in _sources)
              Card(
                color: AppColors.surface,
                child: ListTile(
                  leading: const Icon(
                    Icons.menu_book_outlined,
                    color: AppColors.secondary,
                  ),
                  title: Text(
                    source.name,
                    style: const TextStyle(color: Colors.white),
                  ),
                  subtitle: Text(
                    'Version ${source.version}',
                    style: const TextStyle(color: Colors.white54),
                  ),
                  trailing: IconButton(
                    tooltip: 'Remove source',
                    onPressed: () => _removeSource(source),
                    icon: const Icon(
                      Icons.delete_outline,
                      color: Colors.redAccent,
                    ),
                  ),
                ),
              ),
        ],
      ),
    );
  }
}
