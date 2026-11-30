import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import '../../../core/time/zoned_datetime.dart';

import '../../../core/theme/app_spacing.dart';
import '../../../shared/widgets/app_states.dart';
import '../../auth/domain/study_user.dart';
import '../data/api_interactions_repository.dart';
import '../domain/interaction_models.dart';

class SessionsPage extends StatefulWidget {
  const SessionsPage({
    required this.repository,
    required this.user,
    this.upcomingOnly = false,
    this.resourceType,
    this.resourceId,
    super.key,
  });
  final ApiInteractionsRepository repository;
  final StudyUser user;
  final bool upcomingOnly;
  final String? resourceType;
  final String? resourceId;

  @override
  State<SessionsPage> createState() => _SessionsPageState();
}

class _SessionsPageState extends State<SessionsPage> {
  late Future<_SessionData> _load;
  int _filter = 0;
  bool _openedResource = false;
  bool _working = false;
  GoRouter? _router;
  bool _wasOnSessions = false;

  @override
  void initState() {
    super.initState();
    if (widget.upcomingOnly) _filter = 2;
    _load = _fetch();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final router = GoRouter.maybeOf(context);
    if (identical(router, _router)) return;
    _router?.routeInformationProvider.removeListener(_onLocationChanged);
    _router = router;
    _wasOnSessions = _isSessionsLocation(
      router?.routeInformationProvider.value.uri.path ?? '',
    );
    router?.routeInformationProvider.addListener(_onLocationChanged);
  }

  @override
  void dispose() {
    _router?.routeInformationProvider.removeListener(_onLocationChanged);
    super.dispose();
  }

  bool _isSessionsLocation(String path) =>
      path == '/sessions' || path.startsWith('/sessions/');

  void _onLocationChanged() {
    final path = _router?.routeInformationProvider.value.uri.path ?? '';
    final onSessions = _isSessionsLocation(path);
    if (onSessions && !_wasOnSessions) _refresh();
    _wasOnSessions = onSessions;
  }

  String _emptyMessage() => switch (_filter) {
    0 => 'Aucune demande envoyée.',
    1 => 'Aucune demande reçue.',
    _ => 'Aucune séance.',
  };

  Future<_SessionData> _fetch({bool refresh = false}) async {
    final requests = await Future.wait([
      widget.repository.requests(role: 'learner'),
      widget.repository.requests(role: 'tutor'),
    ]);
    final sessions = await widget.repository.sessions(refresh: refresh);
    return _SessionData(requests[0], requests[1], sessions);
  }

  Future<void> _refresh() async {
    final next = _fetch(refresh: true);
    setState(() {
      _load = next;
    });
    try {
      await next;
    } on Object {
      // FutureBuilder renders the failure state and its retry action.
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<_SessionData>(
    future: _load,
    builder: (context, snapshot) {
      if (snapshot.connectionState == ConnectionState.waiting &&
          !snapshot.hasData) {
        return const LoadingView(label: 'Chargement des demandes et séances…');
      }
      if (snapshot.hasError) {
        return ErrorView(
          message: 'Impossible de charger tes séances.',
          onRetry: _refresh,
        );
      }
      if (!snapshot.hasData) {
        return const LoadingView(label: 'Chargement des demandes et séances…');
      }
      final data = snapshot.data!;
      if (!_openedResource && widget.resourceId != null) {
        _openedResource = true;
        WidgetsBinding.instance.addPostFrameCallback((_) async {
          if (!mounted) return;
          var session = data.sessions
              .where((item) => item.id == widget.resourceId)
              .firstOrNull;
          if (session == null && widget.resourceType == 'SESSION') {
            try {
              session = await widget.repository.session(widget.resourceId!);
            } catch (_) {}
          }
          final sessionToOpen =
              session ??
              (widget.resourceType == 'DISPUTE'
                  ? data.sessions
                        .where((item) => item.status == 'DISPUTED')
                        .firstOrNull
                  : null);
          if (sessionToOpen != null) {
            setState(() => _filter = 2);
            _sessionActions(sessionToOpen);
            return;
          }
          var request = [
            ...data.asLearner,
            ...data.asTutor,
          ].where((item) => item.id == widget.resourceId).firstOrNull;
          if (request == null && widget.resourceType == 'SESSION_REQUEST') {
            try {
              request = await widget.repository.request(widget.resourceId!);
            } catch (_) {}
          }
          if (request != null) {
            final tutorView =
                data.asTutor.any((item) => item.id == request!.id) ||
                (!data.asLearner.any((item) => item.id == request!.id) &&
                    await widget.repository.ownsTutorProfile(
                      request.tutorProfileId,
                    ));
            if (!mounted) return;
            setState(() => _filter = tutorView ? 1 : 0);
            _showRequestDetail(request, tutorView);
          } else {
            if (!context.mounted) return;
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('Cette ressource n’est plus disponible.'),
              ),
            );
          }
        });
      }
      final requests = _filter == 0
          ? data.asLearner
          : _filter == 1
          ? data.asTutor
          : <SessionRequestRecord>[];
      final sessions = _filter == 2
          ? data.sessions
                .where(
                  (session) =>
                      !widget.upcomingOnly || session.status == 'UPCOMING',
                )
                .toList(growable: false)
          : <SessionRecord>[];
      if (requests.isEmpty && sessions.isEmpty) {
        return RefreshIndicator(
          onRefresh: _refresh,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(AppSpacing.md),
            children: [
              _filterSelector(),
              const SizedBox(height: AppSpacing.section),
              EmptyView(message: _emptyMessage()),
            ],
          ),
        );
      }
      return RefreshIndicator(
        onRefresh: _refresh,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(AppSpacing.md),
          children: [
            _filterSelector(),
            if (snapshot.connectionState == ConnectionState.waiting)
              const LinearProgressIndicator(),
            const SizedBox(height: AppSpacing.sm),
            if (_filter < 2)
              ...requests.map((item) => _requestCard(item, _filter == 1)),
            if (_filter == 2) ...sessions.map(_sessionCard),
          ],
        ),
      );
    },
  );

  Widget _filterSelector() => Wrap(
    spacing: AppSpacing.sm,
    runSpacing: AppSpacing.xs,
    children: [
      for (final (index, label) in const [
        (0, 'Envoyées'),
        (1, 'Reçues'),
        (2, 'Séances'),
      ])
        ChoiceChip(
          label: Text(label),
          selected: _filter == index,
          onSelected: (_) => setState(() => _filter = index),
        ),
    ],
  );

  Widget _requestCard(SessionRequestRecord request, bool tutorView) => Card(
    child: Padding(
      padding: const EdgeInsets.all(AppSpacing.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Demande · ${sessionRequestStatusLabel(request.status)}',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          Text(
            '${_requestDateTime(request.startAt, request.timeZone)} – ${_requestDateTime(request.endAt, request.timeZone)} · ${request.timeZone}',
          ),
          if (request.counterStartAt != null)
            Text(
              'Contre-proposition · ${_requestDateTime(request.counterStartAt!, request.timeZone)} – ${_requestDateTime(request.counterEndAt!, request.timeZone)} · ${request.timeZone}',
            ),
          Wrap(
            spacing: 8,
            children: [
              if (tutorView && request.status == 'PENDING') ...[
                TextButton(
                  onPressed: _working
                      ? null
                      : () => _act(
                          () => widget.repository.acceptRequest(request.id),
                        ),
                  child: const Text('Accepter'),
                ),
                TextButton(
                  onPressed: _working
                      ? null
                      : () => _act(
                          () => widget.repository.rejectRequest(request.id),
                        ),
                  child: const Text('Refuser'),
                ),
                TextButton(
                  onPressed: _working ? null : () => _counter(request),
                  child: const Text('Proposer un autre horaire'),
                ),
              ],
              if (!tutorView && request.status == 'COUNTER_PROPOSED')
                TextButton(
                  onPressed: _working
                      ? null
                      : () => _act(
                          () => widget.repository.acceptCounterProposal(
                            request.id,
                          ),
                        ),
                  child: const Text('Accepter la proposition'),
                ),
              if (!tutorView &&
                  (request.status == 'PENDING' ||
                      request.status == 'COUNTER_PROPOSED'))
                TextButton(
                  onPressed: _working
                      ? null
                      : () => _act(
                          () => widget.repository.cancelRequest(request.id),
                        ),
                  child: const Text('Annuler'),
                ),
            ],
          ),
        ],
      ),
    ),
  );

  Future<void> _showRequestDetail(
    SessionRequestRecord request,
    bool tutorView,
  ) => showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text('Demande · ${sessionRequestStatusLabel(request.status)}'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${_requestDateTime(request.startAt, request.timeZone)} – ${_requestDateTime(request.endAt, request.timeZone)} · ${request.timeZone}',
          ),
          if (request.counterStartAt != null)
            Text(
              'Contre-proposition · ${_requestDateTime(request.counterStartAt!, request.timeZone)} – ${_requestDateTime(request.counterEndAt!, request.timeZone)} · ${request.timeZone}',
            ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('Fermer'),
        ),
        if (tutorView && request.status == 'PENDING') ...[
          TextButton(
            onPressed: _working
                ? null
                : () {
                    Navigator.pop(ctx);
                    _act(() => widget.repository.acceptRequest(request.id));
                  },
            child: const Text('Accepter'),
          ),
          TextButton(
            onPressed: _working
                ? null
                : () {
                    Navigator.pop(ctx);
                    _act(() => widget.repository.rejectRequest(request.id));
                  },
            child: const Text('Refuser'),
          ),
        ],
        if (!tutorView && request.status == 'COUNTER_PROPOSED')
          TextButton(
            onPressed: _working
                ? null
                : () {
                    Navigator.pop(ctx);
                    _act(
                      () => widget.repository.acceptCounterProposal(request.id),
                    );
                  },
            child: const Text('Accepter la proposition'),
          ),
        if (!tutorView &&
            (request.status == 'PENDING' ||
                request.status == 'COUNTER_PROPOSED'))
          TextButton(
            onPressed: _working
                ? null
                : () {
                    Navigator.pop(ctx);
                    _act(() => widget.repository.cancelRequest(request.id));
                  },
            child: const Text('Annuler'),
          ),
      ],
    ),
  );

  Widget _sessionCard(SessionRecord session) => Card(
    child: InkWell(
      borderRadius: BorderRadius.circular(AppRadii.lg),
      onTap: () => _sessionActions(session),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${_sessionDate(session)} · ${_sessionTime(session)}',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text('Tuteur · ${session.tutorFullName ?? 'Non renseigné'}'),
                  Text('Matière · ${session.subjectName ?? 'Non renseignée'}'),
                  Text('Statut · ${sessionStatusLabel(session.status)}'),
                ],
              ),
            ),
            const Icon(Icons.chevron_right),
          ],
        ),
      ),
    ),
  );

  String _sessionDate(SessionRecord session) {
    final date = dateTimeInZone(session.startAt, session.timeZone);
    return '${(date.year % 100).toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.day.toString().padLeft(2, '0')}';
  }

  String _requestDateTime(DateTime instant, String timeZone) {
    final local = dateTimeInZone(instant, timeZone);
    final date =
        '${(local.year % 100).toString().padLeft(2, '0')}/'
        '${local.month.toString().padLeft(2, '0')}/'
        '${local.day.toString().padLeft(2, '0')}';
    final time =
        '${local.hour.toString().padLeft(2, '0')}:'
        '${local.minute.toString().padLeft(2, '0')}';
    return '$date · $time';
  }

  String _sessionTime(SessionRecord session) {
    final time = dateTimeInZone(session.startAt, session.timeZone);
    return '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}';
  }

  Future<void> _act(Future<Object?> Function() action) async {
    if (_working) return;
    setState(() => _working = true);
    try {
      await action();
      _refresh();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Action impossible. Réessaie.')),
        );
      }
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  Future<void> _counter(SessionRequestRecord request) async {
    final initial = dateTimeInZone(request.startAt, request.timeZone);
    final minimumStart = minimumSessionStart();
    final firstDate = sessionDateInZone(minimumStart, request.timeZone);
    final initialDate = initial.isAfter(minimumStart)
        ? DateTime(initial.year, initial.month, initial.day)
        : firstDate;
    final date = await showDatePicker(
      context: context,
      initialDate: initialDate,
      firstDate: firstDate,
      lastDate: firstDate.add(const Duration(days: 90)),
    );
    if (date == null || !mounted) return;
    final currentMinimumStart = minimumSessionStart();
    final earliestDate = sessionDateInZone(
      currentMinimumStart,
      request.timeZone,
    );
    final earliestTime = sessionTimeInZone(
      currentMinimumStart,
      request.timeZone,
    );
    final sameDayAsMinimum =
        date.year == earliestDate.year &&
        date.month == earliestDate.month &&
        date.day == earliestDate.day;
    final initialTime =
        sameDayAsMinimum &&
            (initial.hour * 60 + initial.minute) <
                earliestTime.hour * 60 + earliestTime.minute
        ? earliestTime
        : TimeOfDay.fromDateTime(initial);
    final time = await showTimePicker(
      context: context,
      initialTime: initialTime,
    );
    if (time == null || !mounted) return;
    final startAt = utcDateTimeForZone(date, time, request.timeZone);
    if (startAt.isBefore(minimumSessionStart())) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('La séance doit commencer dans au moins 5 minutes.'),
        ),
      );
      return;
    }
    final duration = request.endAt.difference(request.startAt);
    await _act(
      () => widget.repository.counterPropose(
        request.id,
        startAt: startAt,
        endAt: startAt.add(duration),
        timeZone: request.timeZone,
      ),
    );
  }

  Future<void> _sessionActions(SessionRecord session) async {
    final isTutor = await widget.repository.ownsTutorProfile(
      session.tutorProfileId,
    );
    if (!mounted) return;
    final held = session.status == 'HELD';
    final result = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Wrap(
          children: [
            ListTile(
              title: Text('Séance · ${sessionStatusLabel(session.status)}'),
            ),
            if (session.status == 'UPCOMING' &&
                DateTime.now().isBefore(session.endAt))
              ListTile(
                title: const Text('Annuler'),
                onTap: () => Navigator.pop(ctx, 'cancel'),
              ),
            if (isTutor &&
                session.status == 'UPCOMING' &&
                DateTime.now().isAfter(session.endAt)) ...[
              ListTile(
                title: const Text('Confirmer comme effectuée'),
                onTap: () => Navigator.pop(ctx, 'held'),
              ),
              ListTile(
                title: const Text('Signaler l’absence de l’apprenant'),
                onTap: () => Navigator.pop(ctx, 'no_show'),
              ),
            ],
            if (!isTutor && held)
              ListTile(
                title: const Text('Laisser un avis'),
                onTap: () => Navigator.pop(ctx, 'review'),
              ),
            if (!isTutor &&
                (session.status == 'HELD' ||
                    session.status == 'NO_SHOW_LEARNER' ||
                    (session.status == 'UPCOMING' &&
                        DateTime.now().isAfter(session.endAt))))
              ListTile(
                title: const Text('Ouvrir un litige'),
                onTap: () => Navigator.pop(ctx, 'dispute'),
              ),
          ],
        ),
      ),
    );
    if (!mounted || result == null) {
      return;
    }
    if (result == 'cancel') {
      await _cancelSession(session);
    }
    if (result == 'held' && isTutor) {
      await _act(() => widget.repository.completeSession(session.id, 'HELD'));
    }
    if (result == 'no_show' && isTutor) {
      await _act(
        () => widget.repository.completeSession(session.id, 'NO_SHOW_LEARNER'),
      );
    }
    if (result == 'dispute') {
      await _dispute(session);
    }
    if (result == 'review' && canReviewSession(session, widget.user)) {
      await _review(session);
    }
  }

  Future<void> _cancelSession(SessionRecord session) async {
    final reason = TextEditingController();
    final value = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Annuler la séance'),
        content: TextField(
          controller: reason,
          maxLength: 500,
          decoration: const InputDecoration(labelText: 'Motif obligatoire'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Retour'),
          ),
          FilledButton(
            onPressed: () {
              if (reason.text.trim().isNotEmpty) {
                Navigator.pop(ctx, reason.text.trim());
              }
            },
            child: const Text('Annuler la séance'),
          ),
        ],
      ),
    );
    reason.dispose();
    if (value != null) {
      await _act(() => widget.repository.cancelSession(session.id, value));
    }
  }

  Future<void> _dispute(SessionRecord session) async {
    final reason = TextEditingController();
    final value = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Ouvrir un litige'),
        content: TextField(
          controller: reason,
          minLines: 2,
          maxLines: 4,
          decoration: const InputDecoration(labelText: 'Motif'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Retour'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, reason.text.trim()),
            child: const Text('Envoyer'),
          ),
        ],
      ),
    );
    reason.dispose();
    if (value == null || value.isEmpty) return;
    final type = session.status == 'UPCOMING'
        ? 'NO_SHOW_TUTOR'
        : session.status == 'NO_SHOW_LEARNER'
        ? 'CONTEST_NO_SHOW_LEARNER'
        : 'CONTEST_HELD';
    await _act(() => widget.repository.openDispute(session.id, type, value));
  }

  Future<void> _review(SessionRecord session) async {
    var rating = 5;
    final value = await showDialog<int>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Évaluer cette séance'),
        content: StatefulBuilder(
          builder: (ctx, set) => DropdownButton<int>(
            value: rating,
            items: List.generate(
              5,
              (i) =>
                  DropdownMenuItem(value: i + 1, child: Text('${i + 1} / 5')),
            ),
            onChanged: (v) => set(() => rating = v ?? 5),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, rating),
            child: const Text('Publier'),
          ),
        ],
      ),
    );
    if (value != null && canReviewSession(session, widget.user)) {
      await _act(() => widget.repository.createReview(session.id, value));
    }
  }
}

class _SessionData {
  const _SessionData(this.asLearner, this.asTutor, this.sessions);
  final List<SessionRequestRecord> asLearner;
  final List<SessionRequestRecord> asTutor;
  final List<SessionRecord> sessions;
}
