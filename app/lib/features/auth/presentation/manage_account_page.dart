import 'dart:typed_data';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/theme/app_spacing.dart';
import '../domain/study_user.dart';
import 'auth_cubit.dart';
import 'auth_form_validators.dart';
import 'auth_state.dart';
import '../../../shared/widgets/profile_avatar.dart';

typedef AvatarSelectionHandler = Future<SelectedAvatar?> Function();

class SelectedAvatar {
  const SelectedAvatar({
    required this.bytes,
    required this.filename,
    required this.mimeType,
  });
  final List<int> bytes;
  final String filename;
  final String mimeType;
}

class ManageAccountPage extends StatefulWidget {
  const ManageAccountPage({this.selectAvatar, super.key});
  final AvatarSelectionHandler? selectAvatar;

  @override
  State<ManageAccountPage> createState() => _ManageAccountPageState();
}

class _ManageAccountPageState extends State<ManageAccountPage> {
  final _form = GlobalKey<FormState>();
  final _fullName = TextEditingController();
  late Future<List<UniversityOption>> _universities;
  bool _initialized = false;
  SelectedAvatar? _selectedAvatar;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialized) return;
    final cubit = context.read<AuthCubit>();
    _fullName.text = cubit.state.user?.fullName ?? '';
    _universities = cubit.universities();
    _initialized = true;
  }

  @override
  void dispose() {
    _fullName.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Gérer le compte')),
    body: BlocConsumer<AuthCubit, AuthState>(
      listenWhen: (previous, current) =>
          current.successMessage != null &&
          current.successMessage != previous.successMessage,
      listener: (context, state) {
        if (state.isAuthenticated &&
            state.successMessage?.contains('Photo de profil') == true) {
          setState(() => _selectedAvatar = null);
        }
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(state.successMessage!)));
      },
      builder: (context, state) {
        final user = state.user;
        if (user == null) return const SizedBox.shrink();
        return ListView(
          padding: const EdgeInsets.all(AppSpacing.pageMargin),
          children: [
            _avatarCard(context, state, user),
            const SizedBox(height: AppSpacing.lg),
            Form(
              key: _form,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextFormField(
                    key: const Key('account-full-name'),
                    controller: _fullName,
                    maxLength: 120,
                    textCapitalization: TextCapitalization.words,
                    validator: AuthFormValidators.fullName,
                    decoration: InputDecoration(
                      labelText: 'Nom complet',
                      errorText: state.accountFailure?.fieldErrors['fullName'],
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  TextFormField(
                    key: const Key('account-email-read-only'),
                    initialValue: user.email,
                    readOnly: true,
                    enableInteractiveSelection: true,
                    decoration: const InputDecoration(
                      labelText: 'Adresse e-mail',
                      helperText: 'L’adresse e-mail ne peut pas être modifiée.',
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  _universityField(context, user),
                  if (state.accountFailure != null &&
                      state.accountFailure!.fieldErrors.isEmpty)
                    _failureMessage(context, state.accountFailure!.message),
                  const SizedBox(height: AppSpacing.md),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: state.isBusy ? null : _saveName,
                      child: state.isUpdatingAccount
                          ? const SizedBox.square(
                              dimension: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Text('Enregistrer mon nom'),
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    ),
  );

  void _saveName() {
    if (!_form.currentState!.validate()) return;
    context.read<AuthCubit>().updateFullName(fullName: _fullName.text);
  }

  Widget _avatarCard(
    BuildContext context,
    AuthState state,
    StudyUser user,
  ) => Card(
    child: Padding(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        children: [
          _avatarPreview(user),
          const SizedBox(height: AppSpacing.md),
          Text(
            'Photo de profil',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: AppSpacing.sm),
          if (state.avatarFailure != null)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.sm),
              child: Text(
                state.avatarFailure!.message,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
          if (state.isUploadingAvatar) ...[
            LinearProgressIndicator(value: state.avatarUploadProgress),
            const SizedBox(height: AppSpacing.sm),
            Text(
              state.avatarUploadProgress == null
                  ? 'Envoi de la photo…'
                  : 'Envoi de la photo… ${(state.avatarUploadProgress! * 100).round()} %',
            ),
          ],
          if (state.isRemovingAvatar) const LinearProgressIndicator(),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: [
              OutlinedButton.icon(
                onPressed: state.isBusy ? null : _chooseAvatar,
                icon: const Icon(Icons.photo_library_outlined),
                label: Text(
                  user.avatarUrl == null
                      ? 'Choisir une photo'
                      : 'Changer la photo',
                ),
              ),
              if (_selectedAvatar != null)
                FilledButton.icon(
                  onPressed: state.isBusy ? null : _uploadSelectedAvatar,
                  icon: const Icon(Icons.cloud_upload_outlined),
                  label: Text(
                    state.avatarFailure == null
                        ? 'Envoyer la photo'
                        : 'Réessayer l’envoi',
                  ),
                ),
              if (user.avatarUrl != null && _selectedAvatar == null)
                TextButton.icon(
                  onPressed: state.isBusy
                      ? null
                      : () => _confirmAvatarRemoval(context),
                  icon: const Icon(Icons.delete_outline),
                  label: const Text('Supprimer la photo'),
                ),
            ],
          ),
        ],
      ),
    ),
  );

  Widget _avatarPreview(StudyUser user) {
    final selected = _selectedAvatar;
    if (selected == null) {
      return ProfileAvatar(
        name: user.fullName ?? '',
        imageUrl: user.avatarUrl,
        radius: 44,
      );
    }
    final fallback = ProfileAvatar(name: user.fullName ?? '', radius: 44);
    return ClipOval(
      child: SizedBox.square(
        dimension: 88,
        child: Image.memory(
          Uint8List.fromList(selected.bytes),
          fit: BoxFit.cover,
          errorBuilder: (context, error, stackTrace) => fallback,
        ),
      ),
    );
  }

  Future<void> _chooseAvatar() async {
    try {
      final selected = await (widget.selectAvatar ?? _pickAvatar)();
      if (mounted && selected != null) {
        setState(() => _selectedAvatar = selected);
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Impossible d’ouvrir la galerie. Réessaie.'),
          ),
        );
      }
    }
  }

  Future<SelectedAvatar?> _pickAvatar() async {
    final image = await ImagePicker().pickImage(source: ImageSource.gallery);
    if (image == null) return null;
    final extension = image.name.split('.').last.toLowerCase();
    final mimeType = switch (extension) {
      'jpg' || 'jpeg' => 'image/jpeg',
      'png' => 'image/png',
      'webp' => 'image/webp',
      _ => 'application/octet-stream',
    };
    return SelectedAvatar(
      bytes: await image.readAsBytes(),
      filename: image.name,
      mimeType: mimeType,
    );
  }

  void _uploadSelectedAvatar() {
    final selected = _selectedAvatar;
    if (selected == null) return;
    context.read<AuthCubit>().uploadAvatar(
      bytes: selected.bytes,
      filename: selected.filename,
      mimeType: selected.mimeType,
    );
  }

  Future<void> _confirmAvatarRemoval(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Supprimer la photo ?'),
        content: const Text('Votre photo de profil sera retirée.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Supprimer'),
          ),
        ],
      ),
    );
    if (confirmed == true && context.mounted) {
      await context.read<AuthCubit>().removeAvatar();
    }
  }

  Widget _universityField(BuildContext context, StudyUser user) =>
      FutureBuilder<List<UniversityOption>>(
        future: _universities,
        builder: (context, snapshot) {
          final university = snapshot.data
              ?.where((item) => item.id == user.universityId)
              .firstOrNull;
          return _accountField(
            context,
            'Université',
            user.universityId == null
                ? 'Non renseignée'
                : university?.name ?? 'Chargement ou indisponible',
          );
        },
      );

  Widget _failureMessage(BuildContext context, String message) => Padding(
    padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
    child: Text(
      message,
      style: TextStyle(color: Theme.of(context).colorScheme.error),
    ),
  );

  Widget _accountField(BuildContext context, String label, String value) =>
      Padding(
        padding: const EdgeInsets.only(bottom: AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: Theme.of(context).textTheme.labelMedium),
            const SizedBox(height: AppSpacing.xs),
            SelectableText(value),
          ],
        ),
      );
}
