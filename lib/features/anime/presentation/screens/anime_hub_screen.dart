import 'package:flutter/material.dart';

import '../../../../app/app_colors.dart';
import 'anime_screen.dart';
import '../../../manga/presentation/screens/manga_screen.dart';
import 'source_anime_screen.dart';

class AnimeHubScreen extends StatefulWidget {
  const AnimeHubScreen({super.key});

  @override
  State<AnimeHubScreen> createState() => _AnimeHubScreenState();
}

class _AnimeHubScreenState extends State<AnimeHubScreen> {
  int _selectedSection = 0;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: AppColors.background,
      child: Column(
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
                  _sectionButton('Anime', 0),
                  _sectionButton('Manga', 1),
                  _sectionButton('Sources', 2),
                ],
              ),
            ),
          ),
          Expanded(
            child: IndexedStack(
              index: _selectedSection,
              children: const [
                AnimeScreen(),
                MangaScreen(),
                SourceAnimeScreen(),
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
}
