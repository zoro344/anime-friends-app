import 'package:flutter/material.dart';

import '../../../../app/app_colors.dart';
import '../../../../app/app_typography.dart';
import '../../../../core/state/app_state_scope.dart';
import '../../../../core/widgets/af_button.dart';
import '../widgets/avatar_picker.dart';

class ProfileSetupScreen extends StatefulWidget {
  const ProfileSetupScreen({super.key});

  @override
  State<ProfileSetupScreen> createState() => _ProfileSetupScreenState();
}

class _ProfileSetupScreenState extends State<ProfileSetupScreen> {
  final _usernameController = TextEditingController();
  final _displayNameController = TextEditingController();
  final _bioController = TextEditingController();
  AvatarSelection? _avatarSelection;
  bool _removeAvatar = false;
  bool _saving = false;
  bool _initialValuesLoaded = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    if (_initialValuesLoaded) return;

    final state = AppStateScope.of(context);
    _displayNameController.text = state.displayName;
    _bioController.text = state.bio;
    _initialValuesLoaded = true;
  }

  @override
  void dispose() {
    _usernameController.dispose();
    _displayNameController.dispose();
    _bioController.dispose();
    super.dispose();
  }

  Future<bool> _saveAvatar(dynamic state) async {
    if (_avatarSelection != null) {
      if (_avatarSelection!.isCharacter) {
        final result = await state.setProfileAvatarUrl(
          _avatarSelection!.imageUrl!,
        );
        return result == true;
      }

      final extension =
          _avatarSelection!.fileName!.split('.').last.toLowerCase();

      const contentTypes = {
        'jpg': 'image/jpeg',
        'jpeg': 'image/jpeg',
        'png': 'image/png',
        'webp': 'image/webp',
      };

      final contentType = contentTypes[extension];
      if (contentType == null) return false;

      final result = await state.uploadProfileAvatar(
        bytes: _avatarSelection!.bytes!,
        fileExtension: extension,
        contentType: contentType,
      );
      return result == true;
    }

    if (_removeAvatar) {
      final result = await state.removeProfileAvatar();
      return result == true;
    }

    return true;
  }

  Future<void> _save() async {
    if (_saving) return;

    final state = AppStateScope.of(context);
    final username = _usernameController.text.trim().toLowerCase();

    if (!RegExp(r'^[a-z0-9_]{3,24}$').hasMatch(username)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Choose a username with 3–24 lowercase letters, numbers or underscores.',
          ),
        ),
      );
      return;
    }

    setState(() => _saving = true);

    // Save the avatar before updating the username. The username update can
    // complete the profile and cause this screen to be removed from the tree.
    final avatarSuccess = await _saveAvatar(state);

    if (!mounted) return;

    if (!avatarSuccess) {
      setState(() => _saving = false);
      final message = state.authError;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            message.isEmpty
                ? 'Could not update your profile picture. Please try again.'
                : 'Could not update your profile picture. $message',
          ),
        ),
      );
      return;
    }

    final success = await state.updateProfile(
      newUsername: username,
      newDisplayName: _displayNameController.text,
      newBio: _bioController.text,
    );

    if (!mounted) return;

    if (!success) {
      setState(() => _saving = false);
      final message = state.authError;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            message.isEmpty ? 'Could not save your profile.' : message,
          ),
        ),
      );
      return;
    }

    // Successful profile completion may navigate away from this screen.
    // Avoid calling setState here because it may already be unmounted.
  }

  @override
  Widget build(BuildContext context) {
    final state = AppStateScope.of(context);

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SizedBox(height: 20),
                  AvatarPicker(
                    initialUrl: state.avatarUrl,
                    onChanged: (selection) {
                      _avatarSelection = selection;
                      _removeAvatar = false;
                    },
                    onRemove: () {
                      _avatarSelection = null;
                      _removeAvatar = true;
                    },
                    size: 84,
                  ),
                  const SizedBox(height: 24),
                  Text(
                    'Make it yours',
                    textAlign: TextAlign.center,
                    style: AppTypography.headingLarge.copyWith(
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Choose your Anime Friends username to finish setting up your account.',
                    textAlign: TextAlign.center,
                    style: AppTypography.bodyMedium.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 28),
                  TextField(
                    controller: _usernameController,
                    maxLength: 24,
                    autocorrect: false,
                    textCapitalization: TextCapitalization.none,
                    style: const TextStyle(color: AppColors.textPrimary),
                    decoration: const InputDecoration(
                      labelText: 'Username',
                      prefixText: '@',
                      helperText: '3–24 letters, numbers or underscores',
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _displayNameController,
                    maxLength: 40,
                    style: const TextStyle(color: AppColors.textPrimary),
                    decoration: const InputDecoration(
                      labelText: 'Display name (optional)',
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _bioController,
                    maxLength: 150,
                    maxLines: 3,
                    style: const TextStyle(color: AppColors.textPrimary),
                    decoration: const InputDecoration(
                      labelText: 'Bio (optional)',
                    ),
                  ),
                  if (state.authError.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Text(
                      state.authError,
                      style: const TextStyle(color: AppColors.error),
                    ),
                  ],
                  const SizedBox(height: 20),
                  AFButton(
                    label: _saving ? 'Saving...' : 'Finish profile',
                    expanded: true,
                    onPressed: _saving ? null : _save,
                  ),
                  const SizedBox(height: 12),
                  TextButton(
                    onPressed: _saving ? null : state.signOut,
                    child: const Text('Sign out'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
