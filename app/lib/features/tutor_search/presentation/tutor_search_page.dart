import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_spacing.dart';
import '../../../shared/widgets/app_button.dart';
import '../../../shared/widgets/app_states.dart';
import '../domain/tutor.dart';
import 'tutor_search_cubit.dart';

class TutorSearchPage extends StatefulWidget {
  const TutorSearchPage({super.key});

  @override
  State<TutorSearchPage> createState() => _TutorSearchPageState();
}

class _TutorSearchPageState extends State<TutorSearchPage> {
  @override
  void initState() {
    super.initState();
    context.read<TutorSearchCubit>().load();
  }

  @override
  Widget build(BuildContext context) =>
      BlocBuilder<TutorSearchCubit, TutorSearchState>(
        builder: (context, state) {
          final cubit = context.read<TutorSearchCubit>();
          if (state.loading && state.tutors.isEmpty) {
            return const LoadingView(label: 'Recherche des tuteurs…');
          }
          if (state.failure != null && state.tutors.isEmpty) {
            return ErrorView(
              message: state.failure!.message,
              onRetry: cubit.load,
            );
          }
          return _results(context, state);
        },
      );

  Widget _results(BuildContext context, TutorSearchState state) {
    final cubit = context.read<TutorSearchCubit>();
    final selectedSubject = state.subjects
        .where((subject) => subject.id == state.filters.subjectId)
        .firstOrNull;
    return RefreshIndicator(
      onRefresh: cubit.load,
      child: ListView(
        padding: const EdgeInsets.all(AppSpacing.pageMargin),
        children: [
          if (state.loading) const LinearProgressIndicator(),
          InkWell(
            onTap: () => _chooseSubject(context, state),
            borderRadius: BorderRadius.circular(AppRadii.full),
            child: InputDecorator(
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search),
                hintText: 'Choisir une matière',
              ),
              child: Text(
                selectedSubject?.name ?? 'Toutes les matières',
                style: Theme.of(context).textTheme.bodyLarge,
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: [
              OutlinedButton.icon(
                onPressed: () => _showFilters(context, state),
                icon: const Icon(Icons.tune),
                label: const Text('Filtres'),
              ),
              if (selectedSubject != null)
                InputChip(
                  label: Text('Matière : ${selectedSubject.name}'),
                  onDeleted: () => cubit.updateFilters(
                    state.filters.copyWith(subjectId: null),
                  ),
                ),
              if (state.filters.minRating case final rating?)
                InputChip(
                  label: Text('Note : ${rating.toStringAsFixed(1)}+'),
                  onDeleted: () => cubit.updateFilters(
                    state.filters.copyWith(minRating: null),
                  ),
                ),
              if (state.filters.dayOfWeek case final day?)
                InputChip(
                  label: Text('Jour : ${_dayName(day)}'),
                  onDeleted: () => cubit.updateFilters(
                    state.filters.copyWith(dayOfWeek: null),
                  ),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          Text(
            '${state.total} ${state.total == 1 ? 'tuteur trouvé' : 'tuteurs trouvés'}',
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          if (state.failure != null) ...[
            const SizedBox(height: AppSpacing.sm),
            Text(
              state.failure!.message,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
            TextButton(onPressed: cubit.load, child: const Text('Réessayer')),
          ],
          if (state.tutors.isEmpty)
            const Padding(
              padding: EdgeInsets.only(top: AppSpacing.section),
              child: EmptyView(
                message: 'Aucun tuteur ne correspond à ces critères.',
              ),
            )
          else
            ...state.tutors.map(
              (tutor) => Padding(
                padding: const EdgeInsets.only(top: AppSpacing.md),
                child: _TutorCard(
                  tutor: tutor,
                  universities: state.universities,
                  onTap: () => context.push('/search/tutors/${tutor.id}'),
                ),
              ),
            ),
          if (state.hasMore)
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.lg),
              child: AppButton(
                label: 'Voir plus',
                loading: state.loadingMore,
                onPressed: state.loadingMore ? null : cubit.loadMore,
                secondary: true,
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _chooseSubject(
    BuildContext context,
    TutorSearchState state,
  ) async {
    final subjectId = await showModalBottomSheet<String>(
      context: context,
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            ListTile(
              title: const Text('Toutes les matières'),
              trailing: state.filters.subjectId == null
                  ? const Icon(Icons.check)
                  : null,
              onTap: () => Navigator.pop(context, ''),
            ),
            ...state.subjects.map(
              (subject) => ListTile(
                title: Text(subject.name),
                trailing: state.filters.subjectId == subject.id
                    ? const Icon(Icons.check)
                    : null,
                onTap: () => Navigator.pop(context, subject.id),
              ),
            ),
          ],
        ),
      ),
    );
    if (!context.mounted) return;
    // The null result also means dismissal; only clear when the current value is set
    // and the user selected the explicit "all subjects" row.
    if (subjectId != null) {
      await context.read<TutorSearchCubit>().updateFilters(
        state.filters.copyWith(subjectId: subjectId.isEmpty ? null : subjectId),
      );
    }
  }

  Future<void> _showFilters(
    BuildContext context,
    TutorSearchState state,
  ) async {
    var rating = state.filters.minRating;
    var day = state.filters.dayOfWeek;
    final result = await showModalBottomSheet<TutorSearchFilters>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, setSheetState) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.pageMargin),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Filtres', style: Theme.of(context).textTheme.titleLarge),
                const SizedBox(height: AppSpacing.lg),
                DropdownButtonFormField<double?>(
                  initialValue: rating,
                  decoration: const InputDecoration(labelText: 'Note minimum'),
                  items: const [
                    DropdownMenuItem(
                      value: null,
                      child: Text('Toutes les notes'),
                    ),
                    DropdownMenuItem(value: 4.0, child: Text('4,0 et plus')),
                    DropdownMenuItem(value: 4.5, child: Text('4,5 et plus')),
                  ],
                  onChanged: (value) => setSheetState(() => rating = value),
                ),
                const SizedBox(height: AppSpacing.md),
                DropdownButtonFormField<int?>(
                  initialValue: day,
                  decoration: const InputDecoration(
                    labelText: 'Disponibilité hebdomadaire',
                  ),
                  items: [
                    const DropdownMenuItem(
                      value: null,
                      child: Text('Tous les jours'),
                    ),
                    for (var weekday = 0; weekday < 7; weekday++)
                      DropdownMenuItem(
                        value: weekday,
                        child: Text(_dayName(weekday)),
                      ),
                  ],
                  onChanged: (value) => setSheetState(() => day = value),
                ),
                const SizedBox(height: AppSpacing.lg),
                AppButton(
                  label: 'Appliquer les filtres',
                  onPressed: () => Navigator.pop(
                    sheetContext,
                    state.filters.copyWith(minRating: rating, dayOfWeek: day),
                  ),
                ),
                TextButton(
                  onPressed: () =>
                      Navigator.pop(sheetContext, const TutorSearchFilters()),
                  child: const Center(child: Text('Effacer les filtres')),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (!context.mounted || result == null) return;
    await context.read<TutorSearchCubit>().updateFilters(result);
  }
}

class _TutorCard extends StatelessWidget {
  const _TutorCard({
    required this.tutor,
    required this.universities,
    required this.onTap,
  });

  final TutorCard tutor;
  final List<UniversityOption> universities;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Card(
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppRadii.lg),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    tutor.displayName,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                if (tutor.averageRating != null)
                  Row(
                    children: [
                      Icon(
                        Icons.star,
                        size: 18,
                        color: Theme.of(context).colorScheme.tertiary,
                      ),
                      Text(
                        '${tutor.averageRating!.toStringAsFixed(1)} (${tutor.reviewCount ?? 0})',
                        style: Theme.of(context).textTheme.labelLarge,
                      ),
                    ],
                  ),
              ],
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              _universityLabel(tutor.universityId, universities),
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: AppSpacing.md),
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.xs,
              children: tutor.subjects
                  .map((subject) => Chip(label: Text(subject.name)))
                  .toList(growable: false),
            ),
            const Divider(),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: onTap,
                icon: const Icon(Icons.arrow_forward),
                label: const Text('Voir le profil'),
              ),
            ),
          ],
        ),
      ),
    ),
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
