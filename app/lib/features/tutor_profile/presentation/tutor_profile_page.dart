import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_spacing.dart';
import '../../../shared/widgets/app_states.dart';
import '../../tutor_search/domain/tutor.dart';
import '../domain/tutor_profile_repository.dart';
import 'tutor_profile_cubit.dart';
import 'tutor_profile_preview_page.dart';

class TutorProfileEditorPage extends StatefulWidget {
  const TutorProfileEditorPage({required this.displayName, super.key});
  final String displayName;
  @override
  State<TutorProfileEditorPage> createState() => _TutorProfileEditorPageState();
}

class _TutorProfileEditorPageState extends State<TutorProfileEditorPage> {
  final _name = TextEditingController();
  final _bio = TextEditingController();
  final _start = TextEditingController(text: '09:00');
  final _end = TextEditingController(text: '11:00');
  final _date = TextEditingController();
  final _customSubject = TextEditingController();
  final _exceptionStart = TextEditingController(text: '09:00');
  final _exceptionEnd = TextEditingController(text: '10:00');
  final _timeZone = TextEditingController(text: 'Africa/Ouagadougou');
  int _day = 1;
  TutorStudyLevel _studyLevel = TutorStudyLevel.licence;
  bool _blockDay = true;
  bool _initialized = false;
  bool _showCustomSubject = false;

  @override
  void initState() {
    super.initState();
    context.read<TutorProfileCubit>().load(displayName: widget.displayName);
  }

  @override
  void dispose() {
    _name.dispose();
    _bio.dispose();
    _start.dispose();
    _end.dispose();
    _date.dispose();
    _customSubject.dispose();
    _exceptionStart.dispose();
    _exceptionEnd.dispose();
    _timeZone.dispose();
    super.dispose();
  }

  @override
  Widget build(
    BuildContext context,
  ) => BlocConsumer<TutorProfileCubit, TutorEditorState>(
    listenWhen: (previous, current) =>
        (current.success != null && current.success != previous.success) ||
        (current.failure != null && current.failure != previous.failure),
    listener: (context, state) {
      final profile = state.profile;
      if (profile != null && !_initialized) {
        _initialized = true;
        _name.text = profile.displayName;
        _bio.text = profile.bio;
        _studyLevel = profile.studyLevel ?? TutorStudyLevel.licence;
        if (state.slots.isNotEmpty) _timeZone.text = state.slots.first.timeZone;
      }
      if (state.success != null) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(state.success!)));
      }
      if (state.failure != null && state.profile != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(state.failure!.message)),
        );
      }
    },
    builder: (context, state) {
      if (state.loading) {
        return const LoadingView(label: 'Chargement de ton espace tuteur…');
      }
      if (state.failure != null && state.profile == null) {
        return ErrorView(
          message: state.failure!.message,
          onRetry: () => context.read<TutorProfileCubit>().load(
            displayName: widget.displayName,
          ),
        );
      }
      final profile = state.profile;
      if (profile == null) {
        return const EmptyView(message: 'Ton profil tuteur est indisponible.');
      }
      final cubit = context.read<TutorProfileCubit>();
      final isSuspended = profile.status == TutorProfileStatus.suspended;
      final missing = [
        if (profile.bio.trim().isEmpty) 'Une biographie',
        if (profile.subjectIds.isEmpty) 'Au moins une matière',
        if (state.slots.isEmpty) 'Au moins une disponibilité hebdomadaire',
      ];
      final selectedCatalogSubjects = state.subjects
          .where((subject) => profile.subjectIds.contains(subject.id))
          .toList(growable: false);
      final availableCatalogSubjects = state.subjects
          .where((subject) => !profile.subjectIds.contains(subject.id))
          .toList(growable: false);
      final pageTheme = Theme.of(context).copyWith(
        textTheme: Theme.of(context).textTheme.apply(fontSizeFactor: 0.94),
      );
      final content = ListView(
        padding: const EdgeInsets.all(AppSpacing.pageMargin),
        children: [
          Text(
            'Mon espace tuteur',
            style: pageTheme.textTheme.titleLarge,
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            'Tu restes aussi apprenant sur StudyBuddy.',
            style: pageTheme.textTheme.bodyMedium,
          ),
          const SizedBox(height: AppSpacing.md),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Row(
                children: [
                  Icon(
                    isSuspended
                        ? Icons.pause_circle_outline
                        : profile.status == TutorProfileStatus.active
                        ? Icons.public
                        : Icons.edit_note,
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Text(
                      isSuspended
                          ? 'Profil suspendu par l’administration'
                          : profile.status == TutorProfileStatus.active
                          ? 'Profil publié'
                          : 'Profil en brouillon',
                      style: pageTheme.textTheme.titleMedium,
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (profile.status == TutorProfileStatus.active)
            const Padding(
              padding: EdgeInsets.only(top: AppSpacing.sm),
              child: Text(
                'Une modification du profil ou des disponibilités le masque en brouillon. Tu pourras le prévisualiser puis le republier.',
              ),
            ),
          if (isSuspended)
            const Padding(
              padding: EdgeInsets.only(top: AppSpacing.sm),
              child: Text(
                'Ton profil est masqué. Tu ne peux pas le publier pendant sa suspension.',
              ),
            ),
          if (!isSuspended) ...[
            const SizedBox(height: AppSpacing.lg),
            Text('Ton profil', style: pageTheme.textTheme.titleMedium),
            const SizedBox(height: AppSpacing.sm),
            TextFormField(
              controller: _name,
              maxLength: 120,
              decoration: const InputDecoration(
                labelText: 'Nom affiché',
                helperText: '1 à 120 caractères',
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            TextFormField(
              controller: _bio,
              minLines: 4,
              maxLines: 8,
              maxLength: 5000,
              decoration: const InputDecoration(
                labelText: 'Biographie',
                hintText:
                    'Présente ton approche et les matières que tu peux enseigner.',
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            DropdownButtonFormField<TutorStudyLevel>(
              initialValue: _studyLevel,
              decoration: const InputDecoration(labelText: 'Niveau d’étude'),
              items: const [
                DropdownMenuItem(
                  value: TutorStudyLevel.licence,
                  child: Text('Licence'),
                ),
                DropdownMenuItem(
                  value: TutorStudyLevel.master,
                  child: Text('Master'),
                ),
                DropdownMenuItem(
                  value: TutorStudyLevel.doctorat,
                  child: Text('Doctorat'),
                ),
              ],
              onChanged: state.saving
                  ? null
                  : (value) {
                      if (value != null) setState(() => _studyLevel = value);
                    },
            ),
            const SizedBox(height: AppSpacing.sm),
            Align(
              alignment: Alignment.centerRight,
              child: FilledButton.icon(
                onPressed: state.saving
                    ? null
                    : () => cubit.saveProfile(
                        displayName: _name.text,
                        bio: _bio.text,
                        studyLevel: _studyLevel,
                      ),
                icon: const Icon(Icons.save_outlined),
                label: const Text('Enregistrer mon profil'),
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            Text('Matières', style: pageTheme.textTheme.titleMedium),
            Text(
              '${profile.subjectIds.length + profile.customSubjects.length}/5 matières sélectionnées',
            ),
            if (state.subjects.isEmpty)
              const EmptyView(
                message: 'Aucune matière disponible pour le moment.',
              )
            else if (profile.subjectIds.length +
                    profile.customSubjects.length >=
                5)
              const InputDecorator(
                decoration: InputDecoration(
                  labelText: 'Catalogue des matières',
                ),
                child: Text('Limite de cinq matières atteinte'),
              )
            else
              DropdownButtonFormField<String>(
                key: ValueKey(
                  'subject-selector-${profile.subjectIds.join('-')}',
                ),
                initialValue: null,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Catalogue des matières',
                  hintText: 'Choisir une matière',
                ),
                items: availableCatalogSubjects
                    .map(
                      (subject) => DropdownMenuItem(
                        value: subject.id,
                        child: Text(
                          subject.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    )
                    .toList(growable: false),
                onChanged: state.saving || availableCatalogSubjects.isEmpty
                    ? null
                    : (subjectId) {
                        if (subjectId == null) return;
                        cubit.saveSubjects([
                          ...profile.subjectIds,
                          subjectId,
                        ], customSubjects: profile.customSubjects);
                      },
              ),
            if (selectedCatalogSubjects.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: AppSpacing.xs),
                child: Wrap(
                  spacing: AppSpacing.xs,
                  runSpacing: AppSpacing.xs,
                  children: selectedCatalogSubjects
                      .map(
                        (subject) => InputChip(
                          key: ValueKey('selected-subject-${subject.id}'),
                          label: Text(subject.name),
                          onDeleted: state.saving
                              ? null
                              : () => cubit.saveSubjects(
                                  profile.subjectIds
                                      .where((id) => id != subject.id)
                                      .toList(),
                                  customSubjects: profile.customSubjects,
                                ),
                        ),
                      )
                      .toList(growable: false),
                ),
              ),
            Wrap(
              spacing: AppSpacing.xs,
              runSpacing: AppSpacing.xs,
              children: [
                ...profile.customSubjects.map(
                  (subject) => InputChip(
                    label: Text(subject),
                    onDeleted: state.saving
                        ? null
                        : () => cubit.saveSubjects(
                            profile.subjectIds,
                            customSubjects: profile.customSubjects
                                .where((item) => item != subject)
                                .toList(),
                          ),
                  ),
                ),
                FilterChip(
                  label: const Text('Autres'),
                  selected: _showCustomSubject,
                  onSelected: (selected) =>
                      setState(() => _showCustomSubject = selected),
                ),
              ],
            ),
            if (_showCustomSubject) ...[
              const SizedBox(height: AppSpacing.sm),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _customSubject,
                      maxLength: 120,
                      textInputAction: TextInputAction.done,
                      decoration: const InputDecoration(
                        labelText: 'Autre matière',
                        hintText: 'Saisis le nom de la matière',
                      ),
                      onSubmitted: (_) => _addCustomSubject(profile, cubit),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  IconButton.filledTonal(
                    tooltip: 'Ajouter la matière',
                    onPressed: state.saving
                        ? null
                        : () => _addCustomSubject(profile, cubit),
                    icon: const Icon(Icons.add),
                  ),
                ],
              ),
            ],
            const SizedBox(height: AppSpacing.lg),
            Text(
              'Disponibilités hebdomadaires',
              style: pageTheme.textTheme.titleMedium,
            ),
            TextField(
              controller: _timeZone,
              decoration: const InputDecoration(
                labelText: 'Fuseau horaire IANA',
                hintText: 'Africa/Ouagadougou',
              ),
            ),
            ...state.slots.map(
              (slot) => Card(
                child: ListTile(
                  title: Text(
                    '${_dayName(slot.dayOfWeek)} · ${slot.startTime}–${slot.endTime}',
                  ),
                  subtitle: Text(slot.timeZone),
                  trailing: Wrap(
                    children: [
                      IconButton(
                        tooltip: 'Modifier',
                        onPressed: state.saving ? null : () => _editSlot(slot),
                        icon: const Icon(Icons.edit_outlined),
                      ),
                      IconButton(
                        tooltip: 'Supprimer',
                        onPressed: state.saving
                            ? null
                            : () => cubit.deleteAvailability(slot.id),
                        icon: const Icon(Icons.delete_outline),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            if (state.slots.isEmpty)
              const EmptyView(
                message: 'Ajoute au moins un créneau hebdomadaire.',
              ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                DropdownButtonFormField<int>(
                  initialValue: _day,
                  decoration: const InputDecoration(labelText: 'Jour'),
                  items: List.generate(
                    7,
                    (index) => DropdownMenuItem(
                      value: index,
                      child: Text(_dayName(index)),
                    ),
                  ).toList(),
                  onChanged: (value) {
                    if (value != null) setState(() => _day = value);
                  },
                ),
                const SizedBox(height: AppSpacing.sm),
                TextField(
                  controller: _start,
                  decoration: const InputDecoration(
                    labelText: 'Début',
                    hintText: '09:00',
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                TextField(
                  controller: _end,
                  decoration: const InputDecoration(
                    labelText: 'Fin',
                    hintText: '11:00',
                  ),
                ),
              ],
            ),
            OutlinedButton.icon(
              onPressed: state.saving
                  ? null
                  : () => cubit.addAvailability(
                      dayOfWeek: _day,
                      startTime: _start.text,
                      endTime: _end.text,
                      timeZone: _timeZone.text.trim(),
                    ),
              icon: const Icon(Icons.add),
              label: const Text('Ajouter un créneau'),
            ),
            const SizedBox(height: AppSpacing.lg),
            Text(
              'Exceptions de date',
              style: pageTheme.textTheme.titleMedium,
            ),
            const Text(
              'Une exception bloque une partie de tes disponibilités. Elle ne crée jamais de créneau.',
            ),
            ...state.exceptions.map(
              (item) => Card(
                child: ListTile(
                  title: Text(
                    '${item.date} · ${item.kind == 'BLOCK_DAY' ? 'Journée entière' : '${item.startTime}–${item.endTime}'}',
                  ),
                  trailing: Wrap(
                    children: [
                      IconButton(
                        tooltip: 'Modifier',
                        onPressed: state.saving
                            ? null
                            : () => _editException(item),
                        icon: const Icon(Icons.edit_outlined),
                      ),
                      IconButton(
                        onPressed: state.saving
                            ? null
                            : () => cubit.deleteException(item.id),
                        icon: const Icon(Icons.delete_outline),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            TextField(
              controller: _date,
              keyboardType: TextInputType.datetime,
              decoration: const InputDecoration(
                labelText: 'Date',
                hintText: 'AAAA-MM-JJ',
              ),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Bloquer toute la journée'),
              value: _blockDay,
              onChanged: (value) => setState(() => _blockDay = value),
            ),
            if (!_blockDay)
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextField(
                    controller: _exceptionStart,
                    decoration: const InputDecoration(labelText: 'Début'),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  TextField(
                    controller: _exceptionEnd,
                    decoration: const InputDecoration(labelText: 'Fin'),
                  ),
                ],
              ),
            OutlinedButton.icon(
              onPressed: state.saving
                  ? null
                  : () => cubit.addException(
                      date: _date.text,
                      kind: _blockDay ? 'BLOCK_DAY' : 'BLOCK_TIME',
                      timeZone: _timeZone.text.trim(),
                      startTime: _blockDay ? null : _exceptionStart.text,
                      endTime: _blockDay ? null : _exceptionEnd.text,
                    ),
              icon: const Icon(Icons.event_busy),
              label: const Text('Ajouter une exception'),
            ),
            const SizedBox(height: AppSpacing.lg),
            Align(
              alignment: Alignment.centerRight,
              child: OutlinedButton.icon(
                onPressed: state.saving
                    ? null
                    : () => _showPreview(profile, state),
                icon: const Icon(Icons.visibility_outlined),
                label: const Text('Prévisualiser mon profil'),
              ),
            ),
            if (missing.isNotEmpty)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Pour publier, il manque :'),
                      ...missing.map((item) => Text('• $item')),
                    ],
                  ),
                ),
              ),
            if (state.failure != null)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
                child: Text(
                  state.failure!.message,
                  style: TextStyle(color: pageTheme.colorScheme.error),
                ),
              ),
            if (state.failure?.fieldErrors.isNotEmpty ?? false)
              ...state.failure!.fieldErrors.entries.map(
                (entry) => Text(
                  '${_fieldLabel(entry.key)} : ${entry.value}',
                  style: TextStyle(color: pageTheme.colorScheme.error),
                ),
              ),
            if (profile.status == TutorProfileStatus.active)
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: state.saving ? null : cubit.unpublish,
                  icon: const Icon(Icons.visibility_off_outlined),
                  label: const Text('Masquer mon profil'),
                ),
              )
            else
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: state.saving || missing.isNotEmpty
                      ? null
                      : () => _confirmPublish(cubit),
                  icon: state.saving
                      ? const SizedBox.square(
                          dimension: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.publish_outlined),
                  label: const Text('Publier mon profil'),
                ),
              ),
          ],
        ],
      );
      return _editorFrame(pageTheme, content);
    },
  );

  TutorProfile _previewProfile(
    OwnedTutorProfile profile,
    TutorEditorState state,
    String displayName,
    String bio,
    TutorStudyLevel studyLevel,
  ) => TutorProfile(
    id: profile.id,
    displayName: displayName,
    bio: bio,
    universityId: profile.universityId,
    studyLevel: studyLevel.wireValue,
    subjects: state.subjects
        .where((item) => profile.subjectIds.contains(item.id))
        .map(
          (item) => TutorSubject(id: item.id, name: item.name, code: item.code),
        )
        .toList(),
    availabilities: state.slots
        .map(
          (item) => TutorAvailability(
            id: item.id,
            dayOfWeek: item.dayOfWeek,
            startTime: item.startTime,
            endTime: item.endTime,
            timeZone: item.timeZone,
          ),
        )
        .toList(),
  );

  Future<void> _showPreview(
    OwnedTutorProfile profile,
    TutorEditorState state,
  ) async {
    final tutor = _previewProfile(
      profile,
      state,
      _name.text.trim(),
      _bio.text.trim(),
      _studyLevel,
    );
    final missingFields = [
      if (tutor.bio.trim().isEmpty) 'Biographie',
      if (tutor.subjects.isEmpty) 'Au moins une matière',
      if (tutor.availabilities.isEmpty)
        'Au moins une disponibilité hebdomadaire',
    ];
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => TutorProfilePreviewPage(
          tutor: tutor,
          status: profile.status,
          missingFields: missingFields,
        ),
      ),
    );
  }

  Future<void> _confirmPublish(TutorProfileCubit cubit) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Publier ton profil ?'),
        content: const Text(
          'Ton profil et tes disponibilités seront visibles par les apprenants.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Publier'),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) await cubit.publish();
  }

  Future<void> _editSlot(WeeklyAvailability slot) async {
    final start = TextEditingController(text: slot.startTime);
    final end = TextEditingController(text: slot.endTime);
    final values = await showDialog<List<String>>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Modifier le créneau'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: start,
              decoration: const InputDecoration(
                labelText: 'Début',
                hintText: 'HH:mm',
              ),
            ),
            TextField(
              controller: end,
              decoration: const InputDecoration(
                labelText: 'Fin',
                hintText: 'HH:mm',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.pop(dialogContext, [start.text, end.text]),
            child: const Text('Enregistrer'),
          ),
        ],
      ),
    );
    start.dispose();
    end.dispose();
    if (values != null && mounted) {
      await context.read<TutorProfileCubit>().updateAvailability(
        slot.id,
        startTime: values[0],
        endTime: values[1],
      );
    }
  }

  Future<void> _editException(AvailabilityException exception) async {
    final date = TextEditingController(text: exception.date);
    final start = TextEditingController(text: exception.startTime ?? '');
    final end = TextEditingController(text: exception.endTime ?? '');
    final values = await showDialog<List<String>>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Modifier l’exception'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: date,
              decoration: const InputDecoration(
                labelText: 'Date',
                hintText: 'AAAA-MM-JJ',
              ),
            ),
            if (exception.kind == 'BLOCK_TIME') ...[
              TextField(
                controller: start,
                decoration: const InputDecoration(
                  labelText: 'Début',
                  hintText: 'HH:mm',
                ),
              ),
              TextField(
                controller: end,
                decoration: const InputDecoration(
                  labelText: 'Fin',
                  hintText: 'HH:mm',
                ),
              ),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.pop(dialogContext, [date.text, start.text, end.text]),
            child: const Text('Enregistrer'),
          ),
        ],
      ),
    );
    date.dispose();
    start.dispose();
    end.dispose();
    if (values != null && mounted) {
      await context.read<TutorProfileCubit>().updateException(
        exception.id,
        date: values[0],
        startTime: exception.kind == 'BLOCK_TIME' ? values[1] : null,
        endTime: exception.kind == 'BLOCK_TIME' ? values[2] : null,
      );
    }
  }

  Future<void> _addCustomSubject(
    OwnedTutorProfile profile,
    TutorProfileCubit cubit,
  ) async {
    final name = _customSubject.text.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (name.isEmpty) {
      _showSubjectMessage('Saisis le nom de la matière.');
      return;
    }
    if (profile.subjectIds.length + profile.customSubjects.length >= 5) {
      _showSubjectMessage('Tu peux sélectionner cinq matières au maximum.');
      return;
    }
    final normalized = name.toLowerCase();
    final duplicate = profile.customSubjects.any(
      (item) =>
          item.trim().replaceAll(RegExp(r'\s+'), ' ').toLowerCase() ==
          normalized,
    );
    final catalogMatch = context.read<TutorProfileCubit>().state.subjects.any(
      (item) =>
          item.name.trim().replaceAll(RegExp(r'\s+'), ' ').toLowerCase() ==
          normalized,
    );
    if (duplicate || catalogMatch) {
      _showSubjectMessage(
        catalogMatch
            ? 'Cette matière existe déjà dans le catalogue. Sélectionne-la dans la liste.'
            : 'Cette matière est déjà sélectionnée.',
      );
      return;
    }
    await cubit.saveSubjects(
      profile.subjectIds,
      customSubjects: [...profile.customSubjects, name],
    );
    if (cubit.state.failure != null) return;
    if (mounted) {
      _customSubject.clear();
      setState(() => _showCustomSubject = false);
    }
  }

  void _showSubjectMessage(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  static String _fieldLabel(String path) => switch (path) {
    'displayName' => 'Nom affiché',
    'bio' => 'Biographie',
    'subjectIds' => 'Matières',
    'availabilities' => 'Disponibilités',
    'universityId' => 'Université',
    _ => path,
  };

  Widget _editorFrame(ThemeData theme, Widget child) => Theme(
    data: theme,
    child: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 760),
        child: child,
      ),
    ),
  );
  static String _dayName(int day) => const [
    'Dimanche',
    'Lundi',
    'Mardi',
    'Mercredi',
    'Jeudi',
    'Vendredi',
    'Samedi',
  ][day];
}
