import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_spacing.dart';
import '../../../shared/widgets/app_states.dart';
import '../domain/tutor.dart';
import 'tutor_search_cubit.dart';

class TutorProfilePage extends StatefulWidget {
  const TutorProfilePage({required this.tutorId, super.key});

  final String tutorId;

  @override
  State<TutorProfilePage> createState() => _TutorProfilePageState();
}

class _TutorProfilePageState extends State<TutorProfilePage> {
  @override
  void initState() {
    super.initState();
    context.read<TutorProfileCubit>().load(widget.tutorId);
  }

  @override
  Widget build(BuildContext context) =>
      BlocBuilder<TutorProfileCubit, TutorProfileState>(
        builder: (context, state) {
          if (state.loading) {
            return const LoadingView(label: 'Chargement du profil…');
          }
          if (state.failure != null || state.profile == null) {
            return ErrorView(
              message: state.failure?.message ?? 'Ce profil est indisponible.',
              onRetry: () =>
                  context.read<TutorProfileCubit>().load(widget.tutorId),
            );
          }
          return _profile(context, state.profile!, state.universities);
        },
      );

  Widget _profile(
    BuildContext context,
    TutorProfile tutor,
    List<UniversityOption> universities,
  ) => Column(
    children: [
      Expanded(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.pageMargin,
            AppSpacing.md,
            AppSpacing.pageMargin,
            AppSpacing.pageMargin,
          ),
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.lg),
                child: Column(
                  children: [
                    Text(
                      tutor.displayName,
                      style: Theme.of(context).textTheme.headlineSmall,
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      _universityLabel(tutor.universityId, universities),
                      textAlign: TextAlign.center,
                    ),
                    if (tutor.averageRating != null) ...[
                      const Divider(height: AppSpacing.xl),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                        children: [
                          _Metric(
                            label: 'Note',
                            value: tutor.averageRating!.toStringAsFixed(1),
                          ),
                          _Metric(
                            label: 'Avis',
                            value: '${tutor.reviewCount ?? 0}',
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            Text('À propos', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: AppSpacing.sm),
            Text(
              tutor.bio.isEmpty
                  ? 'Cette personne n’a pas encore ajouté de biographie.'
                  : tutor.bio,
            ),
            const SizedBox(height: AppSpacing.lg),
            Text('Matières', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: AppSpacing.sm),
            if (tutor.subjects.isEmpty)
              const Text('Aucune matière affichée.')
            else
              Wrap(
                spacing: AppSpacing.sm,
                children: tutor.subjects
                    .map((subject) => Chip(label: Text(subject.name)))
                    .toList(growable: false),
              ),
            const SizedBox(height: AppSpacing.lg),
            Text(
              'Disponibilités hebdomadaires',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: AppSpacing.sm),
            if (tutor.availabilities.isEmpty)
              const EmptyView(
                message: 'Aucune disponibilité affichée pour le moment.',
              )
            else
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(AppSpacing.lg),
                  child: Column(
                    children: tutor.availabilities
                        .map(
                          (slot) => Padding(
                            padding: const EdgeInsets.symmetric(
                              vertical: AppSpacing.xs,
                            ),
                            child: Row(
                              children: [
                                Expanded(child: Text(_dayName(slot.dayOfWeek))),
                                Text('${slot.startTime} – ${slot.endTime}'),
                              ],
                            ),
                          ),
                        )
                        .toList(growable: false),
                  ),
                ),
              ),
            const SizedBox(height: AppSpacing.lg),
            Text(
              'Avis récents',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: AppSpacing.sm),
            const Text(
              'Les avis détaillés seront disponibles dans une prochaine étape.',
            ),
          ],
        ),
      ),
      SafeArea(
        minimum: const EdgeInsets.all(AppSpacing.pageMargin),
        child: SizedBox(
          width: double.infinity,
          child: FilledButton.icon(
            onPressed: null,
            icon: const Icon(Icons.event_available_outlined),
            label: const Text('Demander une séance'),
          ),
        ),
      ),
    ],
  );
}

class _Metric extends StatelessWidget {
  const _Metric({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Text(value, style: Theme.of(context).textTheme.titleLarge),
      Text(label, style: Theme.of(context).textTheme.bodySmall),
    ],
  );
}

String _dayName(int day) => const [
  'Dimanche',
  'Lundi',
  'Mardi',
  'Mercredi',
  'Jeudi',
  'Vendredi',
  'Samedi',
][day];

String _universityLabel(String? id, List<UniversityOption> universities) {
  if (id == null) return 'Profil ouvert à tous les établissements';
  final university = universities.where((item) => item.id == id).firstOrNull;
  return university == null
      ? 'Université associée · nom indisponible'
      : '${university.name} · affiliation déclarée, non vérifiée';
}
