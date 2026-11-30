import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_spacing.dart';
import '../domain/study_user.dart';
import 'auth_cubit.dart';
import 'auth_state.dart';

class AccountPage extends StatefulWidget {
  const AccountPage({super.key});

  @override
  State<AccountPage> createState() => _AccountPageState();
}

class _AccountPageState extends State<AccountPage> {
  late Future<List<UniversityOption>> _universities;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _universities = context.read<AuthCubit>().universities();
  }

  Future<void> _logout() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Se déconnecter ?'),
        content: const Text(
          'Tu devras te reconnecter pour accéder à ton compte.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Se déconnecter'),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) await context.read<AuthCubit>().logout();
  }

  @override
  Widget build(BuildContext context) => BlocBuilder<AuthCubit, AuthState>(
    builder: (context, state) {
      final user = state.user;
      if (user == null) return const SizedBox.shrink();
      return ListView(
        padding: const EdgeInsets.all(AppSpacing.pageMargin),
        children: [
          Text('Mon compte', style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: AppSpacing.md),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _accountField(
                    context,
                    'Nom',
                    user.fullName ?? 'Non renseigné',
                  ),
                  _accountField(context, 'Adresse e-mail', user.email),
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
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          OutlinedButton.icon(
            onPressed: state.isLoggingOut
                ? null
                : () => context.go('/profile/tutor'),
            icon: const Icon(Icons.school_outlined),
            label: const Text('Accéder à mon espace tuteur'),
          ),
          const SizedBox(height: AppSpacing.sm),
          OutlinedButton.icon(
            onPressed: null,
            icon: const Icon(Icons.lock_outline),
            label: const Text('Mot de passe · Bientôt disponible'),
          ),
          const SizedBox(height: AppSpacing.lg),
          FilledButton.icon(
            onPressed: state.isLoggingOut ? null : _logout,
            icon: state.isLoggingOut
                ? const SizedBox.square(
                    dimension: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.logout),
            label: Text(state.isLoggingOut ? 'Déconnexion…' : 'Se déconnecter'),
          ),
        ],
      );
    },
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
