import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_spacing.dart';
import 'auth_cubit.dart';
import 'auth_form_validators.dart';
import 'auth_state.dart';

class PasswordSecurityPage extends StatefulWidget {
  const PasswordSecurityPage({super.key});

  @override
  State<PasswordSecurityPage> createState() => _PasswordSecurityPageState();
}

class _PasswordSecurityPageState extends State<PasswordSecurityPage> {
  final _form = GlobalKey<FormState>();
  final _currentPassword = TextEditingController();
  final _newPassword = TextEditingController();
  final _confirmation = TextEditingController();
  bool _showCurrentPassword = false;
  bool _showNewPassword = false;
  bool _showConfirmation = false;

  @override
  void dispose() {
    _currentPassword.dispose();
    _newPassword.dispose();
    _confirmation.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Mot de passe et sécurité')),
    body: BlocConsumer<AuthCubit, AuthState>(
      listenWhen: (previous, current) =>
          current.successMessage != null &&
          current.successMessage != previous.successMessage,
      listener: (context, state) => ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(state.successMessage!))),
      builder: (context, state) => ListView(
        padding: const EdgeInsets.all(AppSpacing.pageMargin),
        children: [
          Form(
            key: _form,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _passwordField(
                  key: const Key('current-password'),
                  controller: _currentPassword,
                  label: 'Mot de passe actuel',
                  visible: _showCurrentPassword,
                  onToggle: () => setState(
                    () => _showCurrentPassword = !_showCurrentPassword,
                  ),
                  validator: AuthFormValidators.password,
                  serverError:
                      state.passwordFailure?.fieldErrors['currentPassword'],
                ),
                const SizedBox(height: AppSpacing.md),
                _passwordField(
                  key: const Key('new-password'),
                  controller: _newPassword,
                  label: 'Nouveau mot de passe',
                  visible: _showNewPassword,
                  onToggle: () =>
                      setState(() => _showNewPassword = !_showNewPassword),
                  validator: AuthFormValidators.password,
                  serverError:
                      state.passwordFailure?.fieldErrors['newPassword'],
                  helperText: '8 à 128 caractères.',
                ),
                const SizedBox(height: AppSpacing.md),
                _passwordField(
                  key: const Key('password-confirmation'),
                  controller: _confirmation,
                  label: 'Confirmer le nouveau mot de passe',
                  visible: _showConfirmation,
                  onToggle: () =>
                      setState(() => _showConfirmation = !_showConfirmation),
                  validator: (value) {
                    if (value == null || value.isEmpty) {
                      return 'Ce champ est obligatoire.';
                    }
                    return value == _newPassword.text
                        ? null
                        : 'Les mots de passe ne correspondent pas.';
                  },
                ),
                if (state.passwordFailure != null &&
                    state.passwordFailure!.fieldErrors.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      vertical: AppSpacing.sm,
                    ),
                    child: Text(
                      state.passwordFailure!.message,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
                const SizedBox(height: AppSpacing.md),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: state.isBusy ? null : _changePassword,
                    child: state.isChangingPassword
                        ? const SizedBox.square(
                            dimension: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Text('Changer le mot de passe'),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );

  void _changePassword() {
    if (!_form.currentState!.validate()) return;
    context.read<AuthCubit>().changePassword(
      currentPassword: _currentPassword.text,
      newPassword: _newPassword.text,
    );
  }

  Widget _passwordField({
    required Key key,
    required TextEditingController controller,
    required String label,
    required bool visible,
    required VoidCallback onToggle,
    required String? Function(String?) validator,
    String? serverError,
    String? helperText,
  }) => TextFormField(
    key: key,
    controller: controller,
    obscureText: !visible,
    validator: validator,
    decoration: InputDecoration(
      labelText: label,
      helperText: helperText,
      errorText: serverError,
      suffixIcon: IconButton(
        tooltip: visible ? 'Masquer $label' : 'Afficher $label',
        onPressed: onToggle,
        icon: Icon(visible ? Icons.visibility_off : Icons.visibility),
      ),
    ),
  );
}
