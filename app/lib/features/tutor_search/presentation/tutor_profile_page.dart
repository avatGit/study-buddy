import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import '../../../core/time/zoned_datetime.dart';
import '../../auth/domain/study_user.dart' show StudyUser;
import '../../sessions/data/api_interactions_repository.dart';
import '../../sessions/domain/interaction_models.dart';

import '../../../core/theme/app_spacing.dart';
import '../../../shared/widgets/profile_avatar.dart';
import '../../../shared/widgets/app_states.dart';
import '../domain/tutor.dart';
import 'tutor_search_cubit.dart';

class TutorProfilePage extends StatefulWidget {
  const TutorProfilePage({
    required this.tutorId,
    this.interactions,
    this.user,
    super.key,
  });

  final String tutorId;
  final ApiInteractionsRepository? interactions;
  final StudyUser? user;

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
          return Column(
            children: [
              Expanded(
                child: TutorProfileContent(
                  tutor: state.profile!,
                  universities: state.universities,
                  interactions: widget.interactions,
                ),
              ),
              SafeArea(
                minimum: const EdgeInsets.all(AppSpacing.pageMargin),
                child: SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed:
                        widget.interactions == null ||
                            widget.user == null ||
                            state.profile!.subjects.isEmpty ||
                            state.profile!.availabilities.isEmpty
                        ? null
                        : () => _requestSession(state.profile!),
                    icon: const Icon(Icons.event_available_outlined),
                    label: const Text('Demander une séance'),
                  ),
                ),
              ),
            ],
          );
        },
      );

  Future<void> _requestSession(TutorProfile tutor) async {
    var subjectId = tutor.subjects.first.id;
    final chosen = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Demander une séance'),
        content: StatefulBuilder(
          builder: (context, setDialogState) => DropdownButtonFormField<String>(
            initialValue: subjectId,
            items: tutor.subjects
                .map(
                  (subject) => DropdownMenuItem(
                    value: subject.id,
                    child: Text(subject.name),
                  ),
                )
                .toList(),
            onChanged: (value) =>
                setDialogState(() => subjectId = value ?? subjectId),
            decoration: const InputDecoration(labelText: 'Matière'),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, subjectId),
            child: const Text('Continuer'),
          ),
        ],
      ),
    );
    if (chosen == null || !mounted) {
      return;
    }
    final minimumStart = minimumSessionStart();
    final firstDate = sessionDateInZone(
      minimumStart,
      tutor.availabilities.first.timeZone,
    );
    final date = await showDatePicker(
      context: context,
      initialDate: firstDate,
      firstDate: firstDate,
      lastDate: firstDate.add(const Duration(days: 90)),
    );
    if (date == null || !mounted) return;
    final dayOfWeek = date.weekday % 7;
    final slots = tutor.availabilities
        .where((slot) => slot.dayOfWeek == dayOfWeek)
        .toList();
    if (slots.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Aucune disponibilité hebdomadaire ce jour-là.'),
        ),
      );
      return;
    }
    final slot = slots.length == 1
        ? slots.single
        : await showDialog<TutorAvailability>(
            context: context,
            builder: (ctx) => SimpleDialog(
              title: const Text('Choisis une disponibilité'),
              children: slots
                  .map(
                    (item) => SimpleDialogOption(
                      onPressed: () => Navigator.pop(ctx, item),
                      child: Text(
                        '${item.startTime}–${item.endTime} · ${item.timeZone}',
                      ),
                    ),
                  )
                  .toList(),
            ),
          );
    if (slot == null || !mounted) return;
    final timeParts = slot.startTime.split(':').map(int.parse).toList();
    final currentMinimumStart = minimumSessionStart();
    final earliestTime = sessionTimeInZone(currentMinimumStart, slot.timeZone);
    final earliestDate = sessionDateInZone(currentMinimumStart, slot.timeZone);
    final sameDayAsMinimum =
        date.year == earliestDate.year &&
        date.month == earliestDate.month &&
        date.day == earliestDate.day;
    final slotStartMinutes = _minutes(slot.startTime);
    final earliestMinutes = earliestTime.hour * 60 + earliestTime.minute;
    final initialTime = sameDayAsMinimum && earliestMinutes > slotStartMinutes
        ? earliestTime
        : TimeOfDay(hour: timeParts[0], minute: timeParts[1]);
    final time = await showTimePicker(
      context: context,
      initialTime: initialTime,
    );
    if (time == null || !mounted) return;
    final start = utcDateTimeForZone(date, time, slot.timeZone);
    if (start.isBefore(minimumSessionStart())) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('La séance doit commencer dans au moins 5 minutes.'),
        ),
      );
      return;
    }
    final slotStart = _minutes(slot.startTime);
    final slotEnd = _minutes(slot.endTime);
    final selectedStart = time.hour * 60 + time.minute;
    if (selectedStart < slotStart || selectedStart + 60 > slotEnd) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Choisis une heure qui laisse une heure complète dans la disponibilité.',
          ),
        ),
      );
      return;
    }
    try {
      await widget.interactions!.createRequest(
        tutorProfileId: tutor.id,
        subjectId: chosen,
        startAt: start,
        endAt: start.add(const Duration(hours: 1)),
        timeZone: slot.timeZone,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Demande envoyée au tuteur.')),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Demande non envoyée. Vérifie tes disponibilités et réessaie.',
            ),
          ),
        );
      }
    }
  }

  int _minutes(String value) {
    final parts = value.split(':').map(int.parse).toList();
    return parts[0] * 60 + parts[1];
  }
}

class TutorProfileContent extends StatelessWidget {
  const TutorProfileContent({
    required this.tutor,
    required this.universities,
    this.interactions,
    this.previewMode = false,
    super.key,
  });
  final TutorProfile tutor;
  final List<UniversityOption> universities;
  final ApiInteractionsRepository? interactions;
  final bool previewMode;
  @override
  Widget build(BuildContext context) => ListView(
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
              ProfileAvatar(
                name: tutor.displayName,
                imageUrl: tutor.avatarUrl,
                radius: 40,
              ),
              const SizedBox(height: AppSpacing.md),
              Text(
                tutor.displayName,
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                _universityLabel(tutor.universityId, universities),
                textAlign: TextAlign.center,
              ),
              if (tutor.studyLevel != null)
                Text('Niveau d’étude · ${_studyLevelLabel(tutor.studyLevel!)}'),
              if (tutor.averageRating != null) ...[
                const Divider(height: AppSpacing.xl),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    _Metric(
                      label: 'Note',
                      value: tutor.averageRating!.toStringAsFixed(1),
                    ),
                    _Metric(label: 'Avis', value: '${tutor.reviewCount ?? 0}'),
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
      if (tutor.subjects.isEmpty && tutor.customSubjects.isEmpty)
        const Text('Aucune matière affichée.')
      else
        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.xs,
          children: [
            ...tutor.subjects.map((subject) => Chip(label: Text(subject.name))),
            ...tutor.customSubjects.map(
              (subject) => Chip(label: Text(subject)),
            ),
          ],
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
      if (!previewMode ||
          tutor.averageRating != null ||
          tutor.reviewCount != null) ...[
        const SizedBox(height: AppSpacing.lg),
        Text('Avis récents', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: AppSpacing.sm),
        if (interactions == null ||
            tutor.reviewCount == null ||
            tutor.reviewCount == 0)
          const Text('Aucun avis publié pour le moment.')
        else
          FutureBuilder<List<TutorReviewRecord>>(
            future: interactions!.tutorReviews(tutor.id),
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const LinearProgressIndicator();
              }
              if (snapshot.hasError) {
                return const Text(
                  'Les avis sont temporairement indisponibles.',
                );
              }
              final reviews = snapshot.data ?? const <TutorReviewRecord>[];
              if (reviews.isEmpty) {
                return const Text('Aucun avis publié pour le moment.');
              }
              return Column(
                children: reviews
                    .map(
                      (review) => ListTile(
                        leading: const Icon(Icons.star),
                        title: Text('${review.rating} / 5'),
                        subtitle: Text(review.createdAt.toLocal().toString()),
                      ),
                    )
                    .toList(),
              );
            },
          ),
      ],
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

String _studyLevelLabel(String level) => switch (level) {
  'LICENCE' => 'Licence',
  'MASTER' => 'Master',
  'DOCTORAT' => 'Doctorat',
  _ => level,
};

String _universityLabel(String? id, List<UniversityOption> universities) {
  if (id == null) return 'Profil ouvert à tous les établissements';
  final university = universities.where((item) => item.id == id).firstOrNull;
  return university == null
      ? 'Université associée · nom indisponible'
      : '${university.name} · affiliation déclarée, non vérifiée';
}
