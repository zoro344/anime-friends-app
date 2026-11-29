import 'package:flutter/material.dart';

import '../../../../app/app_colors.dart';
import '../../../../app/app_typography.dart';
import '../../../../core/widgets/af_card.dart';
import '../../../anime/presentation/screens/extension_center_screen.dart';
import '../../../anime/presentation/screens/yuzono_extension_center_screen.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  void _open(BuildContext context, Widget screen) {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => screen),
    );
  }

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
            'EXTENSIONS',
            style: AppTypography.label.copyWith(
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: 10),
          AFCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(
                    Icons.extension_rounded,
                    color: AppColors.primary,
                  ),
                  title: const Text('Extensions'),
                  subtitle: const Text(
                    'Custom repositories and manifest catalogues',
                  ),
                  trailing: const Icon(
                    Icons.chevron_right_rounded,
                    color: AppColors.iconMuted,
                  ),
                  onTap: () => _open(
                    context,
                    const ExtensionCenterScreen(),
                  ),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(
                    Icons.video_library_rounded,
                    color: AppColors.primary,
                  ),
                  title: const Text('Yuzono Extension Center'),
                  subtitle: const Text(
                    'Browse the independent Yuzono repository',
                  ),
                  trailing: const Icon(
                    Icons.chevron_right_rounded,
                    color: AppColors.iconMuted,
                  ),
                  onTap: () => _open(
                    context,
                    const YuzonoExtensionCenterScreen(),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
