import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../../../app/app_colors.dart';
import '../../../../app/app_typography.dart';
import '../../../../core/services/anilist_character_service.dart';

class AvatarSelection {
  const AvatarSelection.photo({
    required this.bytes,
    required this.fileName,
  })  : imageUrl = null,
        characterName = null;

  const AvatarSelection.character({
    required this.imageUrl,
    required this.characterName,
  })  : bytes = null,
        fileName = null;

  final Uint8List? bytes;
  final String? fileName;
  final String? imageUrl;
  final String? characterName;

  bool get isCharacter => imageUrl != null;
}

class AvatarPicker extends StatefulWidget {
  const AvatarPicker({
    super.key,
    required this.initialUrl,
    required this.onChanged,
    required this.onRemove,
    this.size = 84,
  });

  final String? initialUrl;
  final ValueChanged<AvatarSelection> onChanged;
  final VoidCallback onRemove;
  final double size;

  @override
  State<AvatarPicker> createState() => _AvatarPickerState();
}

class _AvatarPickerState extends State<AvatarPicker> {
  AvatarSelection? _selection;
  bool _removed = false;
  bool _picking = false;

  static final AniListCharacterService _characterService =
      AniListCharacterService();
  static Future<List<AniListCharacter>>? _charactersFuture;

  List<AniListCharacter> _characters = [];
  bool _loadingCharacters = true;
  String? _characterError;

  @override
  void initState() {
    super.initState();
    _loadCharacters();
  }

  Future<void> _loadCharacters() async {
    setState(() {
      _loadingCharacters = true;
      _characterError = null;
    });

    try {
      final future = _charactersFuture ??=
          _characterService.fetchPopularCharacters(perPage: 30);
      final characters = await future;

      if (!mounted) return;
      setState(() {
        _characters = characters;
        _loadingCharacters = false;
      });
    } catch (_) {
      _charactersFuture = null;
      if (!mounted) return;
      setState(() {
        _loadingCharacters = false;
        _characterError = 'Could not load characters. Check your connection.';
      });
    }
  }

  void _selectCharacter(AniListCharacter character) {
    final selection = AvatarSelection.character(
      imageUrl: character.imageUrl,
      characterName: character.name,
    );

    setState(() {
      _selection = selection;
      _removed = false;
    });
    widget.onChanged(selection);
  }

  Future<void> _pickImage() async {
    if (_picking) return;
    setState(() => _picking = true);

    try {
      final picked = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 1024,
        maxHeight: 1024,
        imageQuality: 85,
      );

      if (picked == null || !mounted) return;

      final extension = picked.name.split('.').last.toLowerCase();
      if (!{'jpg', 'jpeg', 'png', 'webp'}.contains(extension)) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Choose a JPG, PNG or WEBP image.'),
          ),
        );
        return;
      }

      final bytes = await picked.readAsBytes();
      if (!mounted) return;

      if (bytes.isEmpty || bytes.length > 5 * 1024 * 1024) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Choose an image smaller than 5 MB.'),
          ),
        );
        return;
      }

      final selection = AvatarSelection.photo(
        bytes: bytes,
        fileName: picked.name,
      );

      setState(() {
        _selection = selection;
        _removed = false;
      });
      widget.onChanged(selection);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not select that image.'),
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _picking = false);
      }
    }
  }

  Widget _buildPreview() {
    ImageProvider? provider;

    if (_selection != null) {
      provider = _selection!.isCharacter
          ? NetworkImage(_selection!.imageUrl!)
          : MemoryImage(_selection!.bytes!);
    } else if (!_removed &&
        widget.initialUrl != null &&
        widget.initialUrl!.isNotEmpty) {
      provider = NetworkImage(widget.initialUrl!);
    }

    return Container(
      width: widget.size,
      height: widget.size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: AppColors.surfaceElevated,
        border: Border.all(
          color: AppColors.primary.withValues(alpha: 0.65),
          width: 2,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: provider == null
          ? Icon(
              Icons.person_outline,
              size: widget.size * 0.52,
              color: AppColors.textSecondary,
            )
          : Image(
              image: provider,
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => Icon(
                Icons.person_outline,
                size: widget.size * 0.52,
                color: AppColors.textSecondary,
              ),
            ),
    );
  }

  Widget _buildCharacterGallery() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(
                Icons.auto_awesome_outlined,
                color: AppColors.primary,
                size: 18,
              ),
              const SizedBox(width: 8),
              Text(
                'Anime Characters',
                style: AppTypography.label.copyWith(
                  color: AppColors.textPrimary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (_loadingCharacters)
            const Padding(
              padding: EdgeInsets.all(22),
              child: Column(
                children: [
                  CircularProgressIndicator(),
                  SizedBox(height: 10),
                  Text('Loading character portraits...'),
                ],
              ),
            )
          else if (_characterError != null)
            Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                children: [
                  Text(
                    _characterError!,
                    textAlign: TextAlign.center,
                    style: AppTypography.bodySmall.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed: _loadCharacters,
                    icon: const Icon(Icons.refresh, size: 17),
                    label: const Text('Retry'),
                  ),
                ],
              ),
            )
          else if (_characters.isEmpty)
            Text(
              'No character portraits are available right now.',
              style: AppTypography.bodySmall.copyWith(
                color: AppColors.textSecondary,
              ),
              textAlign: TextAlign.center,
            )
          else
            SizedBox(
              height: 260,
              child: GridView.builder(
                itemCount: _characters.length,
                gridDelegate:
                    const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 3,
                  crossAxisSpacing: 9,
                  mainAxisSpacing: 10,
                  childAspectRatio: 0.78,
                ),
                itemBuilder: (context, index) {
                  final character = _characters[index];
                  final selected =
                      _selection?.imageUrl == character.imageUrl;

                  return InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: () => _selectCharacter(character),
                    child: Container(
                      decoration: BoxDecoration(
                        color: AppColors.surfaceElevated,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: selected
                              ? AppColors.primary
                              : AppColors.border,
                          width: selected ? 2 : 1,
                        ),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: Column(
                        children: [
                          Expanded(
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                Image.network(
                                  character.imageUrl,
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, __, ___) => const Center(
                                    child: Icon(
                                      Icons.person_outline,
                                      color: AppColors.textSecondary,
                                      size: 30,
                                    ),
                                  ),
                                ),
                                if (selected)
                                  const Positioned(
                                    top: 5,
                                    right: 5,
                                    child: Icon(
                                      Icons.check_circle,
                                      color: AppColors.primary,
                                      size: 20,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 4,
                              vertical: 6,
                            ),
                            child: Text(
                              character.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.center,
                              style: AppTypography.bodySmall.copyWith(
                                color: AppColors.textPrimary,
                                fontSize: 11,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          const SizedBox(height: 5),
          Text(
            'Select a character or upload your own photo.',
            style: AppTypography.bodySmall.copyWith(
              color: AppColors.textSecondary,
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final hasAvatar = _selection != null ||
        (!_removed &&
            widget.initialUrl != null &&
            widget.initialUrl!.isNotEmpty);

    return Column(
      children: [
        _buildPreview(),
        const SizedBox(height: 12),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            OutlinedButton.icon(
              onPressed: _picking ? null : _pickImage,
              icon: _picking
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(
                      Icons.photo_library_outlined,
                      size: 18,
                    ),
              label: Text(_picking ? 'Loading...' : 'Upload photo'),
            ),
            if (hasAvatar) ...[
              const SizedBox(width: 8),
              IconButton(
                tooltip: 'Remove avatar',
                onPressed: _picking
                    ? null
                    : () {
                        setState(() {
                          _selection = null;
                          _removed = true;
                        });
                        widget.onRemove();
                      },
                icon: const Icon(
                  Icons.delete_outline,
                  color: AppColors.error,
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 12),
        _buildCharacterGallery(),
      ],
    );
  }
}
