import 'package:flutter/material.dart';

import '../../../../app/app_colors.dart';
import '../../../../app/app_typography.dart';
import '../../../manga/data/preferences/manga_content_preferences.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final MangaContentPreferences _preferences = MangaContentPreferences();

  bool _includeSuggestive = false;
  bool _isLoading = true;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _loadPreferences();
  }

  Future<void> _loadPreferences() async {
    final enabled = await _preferences.isSuggestiveEnabled();

    if (!mounted) return;

    setState(() {
      _includeSuggestive = enabled;
      _isLoading = false;
    });
  }

  Future<void> _updateSuggestive(bool enabled) async {
    if (_isSaving) return;

    final previousValue = _includeSuggestive;

    setState(() {
      _includeSuggestive = enabled;
      _isSaving = true;
    });

    try {
      await _preferences.setSuggestiveEnabled(enabled);
    } catch (_) {
      if (!mounted) return;

      setState(() {
        _includeSuggestive = previousValue;
      });

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not save this preference. Please try again.'),
        ),
      );
    } finally {
      if (mounted) {
        setState(() {
          _isSaving = false;
        });
      }
    }
  }

  TextStyle get _headingStyle => AppTypography.bodyMedium.copyWith(
        color: AppColors.textPrimary,
        fontWeight: FontWeight.w600,
      );

  TextStyle get _descriptionStyle => AppTypography.bodyMedium.copyWith(
        color: AppColors.textSecondary,
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.background,
        foregroundColor: AppColors.textPrimary,
        title: const Text('Settings'),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            'Manga Content Preferences',
            style: _headingStyle,
          ),
          const SizedBox(height: 8),
          Text(
            'Choose which MangaDex content ratings can appear in manga '
            'search results and chapter listings. English translations only.',
            style: _descriptionStyle,
          ),
          const SizedBox(height: 16),
          Container(
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.border),
            ),
            child: Column(
              children: [
                ListTile(
                  title: Text('Safe', style: _headingStyle),
                  subtitle: Text(
                    'Always enabled.',
                    style: _descriptionStyle,
                  ),
                  trailing: const Icon(
                    Icons.check_circle,
                    color: AppColors.success,
                  ),
                ),
                Divider(height: 1, color: AppColors.divider),
                SwitchListTile(
                  value: _includeSuggestive,
                  onChanged: _isLoading || _isSaving
                      ? null
                      : _updateSuggestive,
                  activeThumbColor: AppColors.primary,
                  title: Text('Suggestive', style: _headingStyle),
                  subtitle: Text(
                    'Optional. Off by default.',
                    style: _descriptionStyle,
                  ),
                ),
                Divider(height: 1, color: AppColors.divider),
                ListTile(
                  title: Text('Erotica', style: _headingStyle),
                  subtitle: Text(
                    'Blocked and never requested.',
                    style: _descriptionStyle,
                  ),
                  trailing: const Icon(
                    Icons.block,
                    color: AppColors.textDisabled,
                  ),
                ),
                Divider(height: 1, color: AppColors.divider),
                ListTile(
                  title: Text('Pornographic', style: _headingStyle),
                  subtitle: Text(
                    'Blocked and never requested.',
                    style: _descriptionStyle,
                  ),
                  trailing: const Icon(
                    Icons.block,
                    color: AppColors.textDisabled,
                  ),
                ),
              ],
            ),
          ),
          if (_isLoading || _isSaving) ...[
            const SizedBox(height: 16),
            const Center(child: CircularProgressIndicator()),
          ],
        ],
      ),
    );
  }
}
