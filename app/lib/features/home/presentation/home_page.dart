import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_spacing.dart';
import '../../tutor_profile/domain/tutor_profile_repository.dart';
import '../../tutor_search/domain/tutor.dart';
import '../../tutor_search/domain/tutor_search_repository.dart';
import '../../tutor_search/presentation/tutor_card_tile.dart';
import 'home_cubit.dart';

class LearnerHomePage extends StatefulWidget {
  const LearnerHomePage({
    required this.fullName,
    required this.universityId,
    required this.searchRepository,
    required this.profileRepository,
    super.key,
  });

  final String? fullName;
  final String? universityId;
  final TutorSearchRepository searchRepository;
  final TutorProfileRepository profileRepository;

  @override
  State<LearnerHomePage> createState() => _LearnerHomePageState();
}

class _LearnerHomePageState extends State<LearnerHomePage> {
  @override
  Widget build(BuildContext context) => BlocProvider(
    create: (_) => HomeCubit(
      searchRepository: widget.searchRepository,
      profileRepository: widget.profileRepository,
      universityId: widget.universityId,
    )..load(),
    child: _LearnerHomeContent(
      fullName: widget.fullName,
      universityId: widget.universityId,
    ),
  );
}

class _LearnerHomeContent extends StatelessWidget {
  const _LearnerHomeContent({
    required this.fullName,
    required this.universityId,
  });
  final String? fullName;
  final String? universityId;

  @override
  Widget build(BuildContext context) => BlocBuilder<HomeCubit, HomeState>(
    builder: (context, state) {
      final cubit = context.read<HomeCubit>();
      final name = fullName?.trim();
      return RefreshIndicator(
        onRefresh: cubit.load,
        child: ListView(
          padding: const EdgeInsets.all(AppSpacing.pageMargin),
          children: [
            Text(
              name == null || name.isEmpty ? 'Bonjour !' : 'Bonjour, $name',
              style: Theme.of(context).textTheme.headlineMedium,
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              'Trouve un accompagnement pour tes études.',
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            const SizedBox(height: AppSpacing.sm),
            _universityLine(context, state, cubit),
            const SizedBox(height: AppSpacing.lg),
            _searchField(context),
            const SizedBox(height: AppSpacing.md),
            _subjectsSection(context, state, cubit),
            const SizedBox(height: AppSpacing.lg),
            _sectionHeading(context, 'Mes prochaines séances'),
            const SizedBox(height: AppSpacing.sm),
            const _UpcomingSessionsBlock(),
            const SizedBox(height: AppSpacing.lg),
            _sectionHeading(
              context,
              'Tuteurs à découvrir',
              action: TextButton(
                onPressed: () => context.go('/search'),
                child: const Text('Voir tout'),
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            _tutorsSection(context, state, cubit),
            const SizedBox(height: AppSpacing.lg),
            _tutorProfileCard(context, state, cubit),
          ],
        ),
      );
    },
  );

  Widget _universityLine(
    BuildContext context,
    HomeState state,
    HomeCubit cubit,
  ) {
    if (universityId == null) {
      return _metadataLine(Icons.school_outlined, 'Affiliation non renseignée');
    }
    final resource = state.universities;
    if (resource.loading && !resource.loaded) {
      return _metadataLine(
        Icons.school_outlined,
        'Chargement de ton université…',
      );
    }
    if (resource.failure != null) {
      return Row(
        children: [
          Expanded(child: Text(resource.failure!.message)),
          TextButton(
            onPressed: cubit.loadUniversity,
            child: const Text('Réessayer'),
          ),
        ],
      );
    }
    final university = (resource.data ?? const <UniversityOption>[])
        .where((item) => item.id == universityId)
        .firstOrNull;
    return _metadataLine(
      Icons.school_outlined,
      university == null
          ? 'Université associée · nom indisponible'
          : '${university.name} · affiliation déclarée, non vérifiée',
    );
  }

  Widget _metadataLine(IconData icon, String label) => Row(
    children: [
      Icon(icon, size: 18),
      const SizedBox(width: AppSpacing.xs),
      Expanded(child: Text(label)),
    ],
  );

  Widget _searchField(BuildContext context) => TextField(
    readOnly: true,
    onTap: () => context.go('/search'),
    decoration: const InputDecoration(
      prefixIcon: Icon(Icons.search),
      hintText: 'Rechercher une matière ou un tuteur',
    ),
  );

  Widget _subjectsSection(
    BuildContext context,
    HomeState state,
    HomeCubit cubit,
  ) {
    final resource = state.subjects;
    if (resource.failure != null && !resource.loaded) {
      return _retryCard(resource.failure!.message, cubit.loadSubjects);
    }
    if (resource.loading && !resource.loaded) {
      return const LinearProgressIndicator();
    }
    final subjects = resource.data ?? const <SubjectOption>[];
    if (resource.failure != null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(resource.failure!.message),
          TextButton(
            onPressed: cubit.loadSubjects,
            child: const Text('Réessayer'),
          ),
          if (subjects.isNotEmpty) _subjectChips(context, subjects),
        ],
      );
    }
    if (subjects.isEmpty) {
      return const Text('Aucune matière à afficher pour le moment.');
    }
    return _subjectChips(context, subjects);
  }

  Widget _subjectChips(BuildContext context, List<SubjectOption> subjects) =>
      Wrap(
        spacing: AppSpacing.sm,
        runSpacing: AppSpacing.xs,
        children: subjects
            .take(6)
            .map(
              (subject) => ActionChip(
                label: Text(subject.name),
                onPressed: () => context.go(
                  '/search?subjectId=${Uri.encodeComponent(subject.id)}',
                ),
              ),
            )
            .toList(growable: false),
      );

  Widget _tutorsSection(
    BuildContext context,
    HomeState state,
    HomeCubit cubit,
  ) {
    final resource = state.tutors;
    if (resource.failure != null && !resource.loaded) {
      return _retryCard(resource.failure!.message, cubit.loadTutors);
    }
    if (resource.loading && !resource.loaded) {
      return const _SectionLoading(label: 'Chargement des tuteurs…');
    }
    final tutors = resource.data ?? const <TutorCard>[];
    if (resource.failure != null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _retryCard(resource.failure!.message, cubit.loadTutors),
          if (tutors.isNotEmpty) ..._tutorCards(context, state, tutors),
        ],
      );
    }
    if (tutors.isEmpty) {
      return _emptyTutors(context);
    }
    return Column(
      children: _tutorCards(context, state, tutors.take(2).toList()),
    );
  }

  List<Widget> _tutorCards(
    BuildContext context,
    HomeState state,
    List<TutorCard> tutors,
  ) => tutors
      .map(
        (tutor) => Padding(
          padding: const EdgeInsets.only(bottom: AppSpacing.sm),
          child: TutorCardTile(
            tutor: tutor,
            universities: state.universities.data ?? const [],
            onTap: () => context.push('/search/tutors/${tutor.id}'),
          ),
        ),
      )
      .toList(growable: false);

  Widget _emptyTutors(BuildContext context) => Card(
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: () => context.go('/search'),
      child: Ink(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Theme.of(context).colorScheme.primaryContainer,
              Theme.of(context).colorScheme.surfaceContainerHighest,
            ],
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Trouve le bon accompagnement',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ),
                  Image.asset(
                    'assets/branding/study-buddy-icon.png',
                    width: 64,
                    height: 64,
                    semanticLabel: 'StudyBuddy',
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
              const Text(
                'Aucun profil de tuteur actif n’est visible dans ton périmètre pour le moment. '
                'Explore les profils et les matières disponibles.',
              ),
              const SizedBox(height: AppSpacing.md),
              Row(
                children: [
                  Text(
                    'Découvrir les tuteurs',
                    style: Theme.of(context).textTheme.labelLarge?.copyWith(
                      color: Theme.of(context).colorScheme.primary,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  Icon(
                    Icons.arrow_forward,
                    size: 18,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    ),
  );

  Widget _tutorProfileCard(
    BuildContext context,
    HomeState state,
    HomeCubit cubit,
  ) {
    final resource = state.ownedProfile;
    final profile = resource.data;
    final label = profile == null
        ? 'Devenir tuteur'
        : 'Gérer mon profil tuteur';
    Future<void> action() async {
      await context.push('/profile/tutor');
      if (context.mounted) await cubit.loadOwnedProfile();
    }

    return Card(
      color: Theme.of(context).colorScheme.primaryContainer,
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Envie d’accompagner d’autres étudiants ?',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: AppSpacing.xs),
            const Text('Tu peux aussi devenir tuteur sur StudyBuddy.'),
            if (resource.loading && !resource.loaded) ...[
              const SizedBox(height: AppSpacing.sm),
              const LinearProgressIndicator(),
            ],
            if (resource.failure != null) ...[
              const SizedBox(height: AppSpacing.sm),
              Text(resource.failure!.message),
              TextButton(
                onPressed: cubit.loadOwnedProfile,
                child: const Text('Réessayer'),
              ),
            ],
            const SizedBox(height: AppSpacing.md),
            FilledButton(onPressed: action, child: Text(label)),
          ],
        ),
      ),
    );
  }

  Widget _sectionHeading(
    BuildContext context,
    String title, {
    Widget? action,
  }) => Wrap(
    alignment: WrapAlignment.spaceBetween,
    crossAxisAlignment: WrapCrossAlignment.center,
    runSpacing: AppSpacing.xs,
    children: [
      Text(title, style: Theme.of(context).textTheme.titleLarge),
      ?action,
    ],
  );

  Widget _retryCard(String message, VoidCallback onRetry) => Card(
    child: Padding(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        children: [
          Text(message, textAlign: TextAlign.center),
          TextButton(onPressed: onRetry, child: const Text('Réessayer')),
        ],
      ),
    ),
  );
}

class _UpcomingSessionsBlock extends StatelessWidget {
  const _UpcomingSessionsBlock();

  @override
  Widget build(BuildContext context) => Card(
    child: InkWell(
      borderRadius: BorderRadius.circular(AppRadii.lg),
      onTap: () => context.go('/sessions?view=upcoming'),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Row(
          children: [
            Icon(
              Icons.event_note_outlined,
              color: Theme.of(context).colorScheme.primary,
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Voir mes rendez-vous',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  const Text(
                    'Consulte tes prochaines séances et retrouve les détails de tes rendez-vous.',
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right),
          ],
        ),
      ),
    ),
  );
}

class _SectionLoading extends StatelessWidget {
  const _SectionLoading({required this.label});
  final String label;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Row(
        children: [
          const SizedBox.square(
            dimension: 20,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
          const SizedBox(width: AppSpacing.md),
          Text(label),
        ],
      ),
    ),
  );
}
