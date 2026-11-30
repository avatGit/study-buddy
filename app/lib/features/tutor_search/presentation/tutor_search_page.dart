import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_spacing.dart';
import '../../../shared/widgets/app_button.dart';
import '../../../shared/widgets/app_states.dart';
import '../domain/tutor.dart';
import 'tutor_card_tile.dart';
import 'tutor_search_cubit.dart';

class TutorSearchPage extends StatefulWidget {
  const TutorSearchPage({this.initialSubjectId, super.key});

  final String? initialSubjectId;

  @override
  State<TutorSearchPage> createState() => _TutorSearchPageState();
}

class _TutorSearchPageState extends State<TutorSearchPage> {
  late final TextEditingController _searchController = TextEditingController(
    text: context.read<TutorSearchCubit>().state.searchQuery,
  );
  Timer? _searchDebounce;

  @override
  void initState() {
    super.initState();
    context.read<TutorSearchCubit>().load(
      initialSubjectId: widget.initialSubjectId,
    );
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  void _onSearchChanged(String value) {
    setState(() {});
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 300), () {
      if (mounted) {
        context.read<TutorSearchCubit>().updateSearchQuery(value);
      }
    });
  }

  void _clearSearch() {
    _searchDebounce?.cancel();
    _searchController.clear();
    setState(() {});
    context.read<TutorSearchCubit>().updateSearchQuery('');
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
    final visibleTutors = state.visibleTutors;
    final queryIsActive = state.searchQuery.trim().isNotEmpty;
    final selectedSubject = state.subjects
        .where((subject) => subject.id == state.filters.subjectId)
        .firstOrNull;
    return RefreshIndicator(
      onRefresh: cubit.load,
      child: ListView(
        padding: const EdgeInsets.all(AppSpacing.pageMargin),
        children: [
          if (state.loading) const LinearProgressIndicator(),
          TextField(
            controller: _searchController,
            onChanged: _onSearchChanged,
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              prefixIcon: const Icon(Icons.search),
              hintText: 'Rechercher un tuteur ou une matière',
              suffixIcon: _searchController.text.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'Effacer la recherche',
                      onPressed: _clearSearch,
                      icon: const Icon(Icons.clear),
                    ),
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          InkWell(
            onTap: () => _chooseSubject(context, state),
            borderRadius: BorderRadius.circular(AppRadii.full),
            child: InputDecorator(
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.menu_book_outlined),
                labelText: 'Matière',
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
              if (state.filters.hasActiveFilters)
                OutlinedButton.icon(
                  onPressed: () =>
                      cubit.updateFilters(const TutorSearchFilters()),
                  icon: const Icon(Icons.filter_alt_off_outlined),
                  label: const Text('Réinitialiser les filtres'),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          Text(
            queryIsActive
                ? '${visibleTutors.length} ${visibleTutors.length == 1 ? 'tuteur trouvé' : 'tuteurs trouvés'} parmi les profils chargés'
                : '${state.total} ${state.total == 1 ? 'tuteur trouvé' : 'tuteurs trouvés'}',
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          if (queryIsActive) ...[
            const SizedBox(height: AppSpacing.xs),
            Text(
              state.tutors.length >= state.total
                  ? 'Recherche locale dans les ${state.tutors.length} profils compatibles.'
                  : 'Recherche locale dans les ${state.tutors.length} premiers profils sur ${state.total} compatibles.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
          if (state.failure != null) ...[
            const SizedBox(height: AppSpacing.sm),
            Text(
              state.failure!.message,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
            TextButton(onPressed: cubit.load, child: const Text('Réessayer')),
          ],
          if (visibleTutors.isEmpty && state.loadingMore)
            const Padding(
              padding: EdgeInsets.only(top: AppSpacing.section),
              child: Center(
                child: Column(
                  children: [
                    CircularProgressIndicator(),
                    SizedBox(height: AppSpacing.sm),
                    Text('Recherche dans les profils suivants…'),
                  ],
                ),
              ),
            )
          else if (visibleTutors.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.section),
              child: EmptyView(
                message: queryIsActive
                    ? 'Aucun tuteur pour cette recherche parmi les profils chargés.'
                    : 'Aucun tuteur ne correspond à ces critères.',
              ),
            )
          else
            ...visibleTutors.map(
              (tutor) => Padding(
                padding: const EdgeInsets.only(top: AppSpacing.md),
                child: TutorCardTile(
                  tutor: tutor,
                  universities: state.universities,
                  onTap: () => context.push(
                    tutor.isOwnProfile
                        ? '/profile/tutor'
                        : '/search/tutors/${tutor.id}',
                  ),
                ),
              ),
            ),
          if (state.hasMore &&
              (!queryIsActive || state.page < TutorSearchCubit.maxSearchPages))
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.lg),
              child: AppButton(
                label: queryIsActive ? 'Charger plus de profils' : 'Voir plus',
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
          child: SingleChildScrollView(
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.pageMargin),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Filtres',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  DropdownButtonFormField<double?>(
                    initialValue: rating,
                    decoration: const InputDecoration(
                      labelText: 'Note minimale',
                    ),
                    items: const [
                      DropdownMenuItem(value: null, child: Text('Aucune')),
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
                    selectedItemBuilder: (context) => [
                      const Text('Tous'),
                      for (var weekday = 0; weekday < 7; weekday++)
                        Text(_dayName(weekday)),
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
                    child: const Center(
                      child: Text('Réinitialiser les filtres'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    if (!context.mounted || result == null) return;
    await context.read<TutorSearchCubit>().updateFilters(result);
  }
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
