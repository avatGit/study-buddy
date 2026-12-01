import 'package:bloc_concurrency/bloc_concurrency.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../shared/widgets/app_states.dart';
import '../../../core/theme/app_spacing.dart';
import '../../sessions/data/api_interactions_repository.dart';
import '../../sessions/domain/interaction_models.dart';

class NotificationCenterPage extends StatefulWidget {
  const NotificationCenterPage({
    required this.repository,
    this.onEnablePushNotifications,
    super.key,
  });

  final ApiInteractionsRepository repository;
  final Future<bool> Function()? onEnablePushNotifications;

  @override
  State<NotificationCenterPage> createState() => _NotificationsPageState();
}

class _NotificationsPageState extends State<NotificationCenterPage> {
  late final _bloc = NotificationsBloc(widget.repository)
    ..add(const LoadNotifications());
  bool? _filter;
  bool _pushWorking = false;
  bool _pushEnabled = false;

  @override
  void dispose() {
    _bloc.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => BlocProvider.value(
    value: _bloc,
    child: Scaffold(
      appBar: AppBar(title: const Text('Notifications')),
      body: SafeArea(
        top: false,
        child: ResponsiveContent(
          child: Column(
            children: [
              if (widget.onEnablePushNotifications != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.sm,
                    AppSpacing.sm,
                    AppSpacing.sm,
                    0,
                  ),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: OutlinedButton.icon(
                      onPressed: _pushWorking || _pushEnabled
                          ? null
                          : _enablePushNotifications,
                      icon: _pushWorking
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.notifications_active_outlined),
                      label: Text(
                        _pushEnabled
                            ? 'Notifications activées'
                            : 'Activer les notifications push',
                      ),
                    ),
                  ),
                ),
              Padding(
                padding: const EdgeInsets.all(AppSpacing.sm),
                child: Wrap(
                  spacing: AppSpacing.sm,
                  children: [
                    for (final (value, label) in const [
                      (null, 'Toutes'),
                      (false, 'Non lues'),
                      (true, 'Lues'),
                    ])
                      ChoiceChip(
                        label: Text(label),
                        selected: _filter == value,
                        onSelected: (_) {
                          setState(() => _filter = value);
                          _bloc.add(LoadNotifications(read: value));
                        },
                      ),
                  ],
                ),
              ),
              Expanded(
                child: BlocBuilder<NotificationsBloc, NotificationState>(
                  builder: (context, state) {
                    if (state.loading && state.items.isEmpty) {
                      return const LoadingView();
                    }
                    if (state.error && state.items.isEmpty) {
                      return ErrorView(
                        message: 'Impossible de charger les notifications.',
                        onRetry: () =>
                            _bloc.add(LoadNotifications(read: _filter)),
                      );
                    }
                    final items = state.items;
                    if (items.isEmpty) {
                      return const EmptyView(message: 'Aucune notification.');
                    }
                    return ListView(
                      children: [
                        ...items.map(
                          (item) => ListTile(
                            leading: Icon(
                              item.readAt == null
                                  ? Icons.notifications_active_outlined
                                  : Icons.notifications_none,
                            ),
                            title: Text(_title(item.type)),
                            subtitle: Text(item.createdAt.toLocal().toString()),
                            onTap: () {
                              _bloc.add(ReadNotification(item.id));
                              // The V1 participant API exposes sessions and requests as the relevant resource queue.
                              if (item.resourceType == 'DISPUTE') {
                                context.go('/disputes/${item.resourceId}');
                              } else {
                                context.go(
                                  '/sessions?resourceType=${item.resourceType}&resourceId=${item.resourceId}',
                                );
                              }
                            },
                          ),
                        ),
                        if (state.items.length < state.total)
                          ListTile(
                            title: Text(
                              state.loading ? 'Chargement…' : 'Charger plus',
                            ),
                            onTap: state.loading
                                ? null
                                : () => _bloc.add(
                                    LoadNotifications(
                                      read: _filter,
                                      page: state.page + 1,
                                    ),
                                  ),
                          ),
                      ],
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );

  Future<void> _enablePushNotifications() async {
    final enable = widget.onEnablePushNotifications;
    if (enable == null) return;
    setState(() => _pushWorking = true);
    final enabled = await enable();
    if (!mounted) return;
    setState(() {
      _pushWorking = false;
      _pushEnabled = enabled;
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          enabled
              ? 'Les notifications push sont activées.'
              : 'Impossible d’activer les notifications. La boîte de réception reste disponible.',
        ),
      ),
    );
  }

  String _title(String type) => switch (type) {
    'SESSION_REQUEST_CREATED' => 'Nouvelle demande de séance',
    'SESSION_REQUEST_ACCEPTED' => 'Demande acceptée',
    'SESSION_REQUEST_REJECTED' => 'Demande refusée',
    'SESSION_REQUEST_COUNTER_PROPOSED' => 'Nouvelle proposition horaire',
    'SESSION_COUNTER_PROPOSAL_ACCEPTED' => 'Proposition acceptée',
    'SESSION_CANCELLED' => 'Séance annulée',
    'DISPUTE_OPENED' => 'Litige ouvert',
    'DISPUTE_RESOLVED' => 'Litige résolu',
    _ => 'Mise à jour StudyBuddy',
  };
}

class ParticipantDisputePage extends StatefulWidget {
  const ParticipantDisputePage({
    required this.disputeId,
    required this.repository,
    super.key,
  });
  final String disputeId;
  final ApiInteractionsRepository repository;
  @override
  State<ParticipantDisputePage> createState() => _ParticipantDisputePageState();
}

class _ParticipantDisputePageState extends State<ParticipantDisputePage> {
  late Future<ParticipantDisputeRecord> _load = widget.repository.dispute(
    widget.disputeId,
  );
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Litige')),
    body: SafeArea(
      top: false,
      child: ResponsiveContent(
        child: FutureBuilder<ParticipantDisputeRecord>(
          future: _load,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const LoadingView();
            }
            if (snapshot.hasError) {
              return ErrorView(
                message:
                    'Ce litige est indisponible ou ne t’est pas accessible.',
                onRetry: () => setState(
                  () => _load = widget.repository.dispute(widget.disputeId),
                ),
              );
            }
            final dispute = snapshot.data!;
            return ListView(
              padding: const EdgeInsets.all(24),
              children: [
                Text(
                  'Statut · ${dispute.status}',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 12),
                Text('Type · ${_disputeType(dispute.type)}'),
                Text('Ouvert le · ${dispute.createdAt.toLocal()}'),
                if (dispute.outcome != null)
                  Text('Résultat · ${dispute.outcome}'),
                if (dispute.resolvedAt != null)
                  Text('Résolu le · ${dispute.resolvedAt!.toLocal()}'),
                const SizedBox(height: 16),
                const Text(
                  'Les détails privés du signalement et les notes d’administration ne sont pas affichés ici.',
                ),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: () => context.go(
                    '/sessions?resourceType=SESSION&resourceId=${dispute.sessionId}',
                  ),
                  child: const Text('Ouvrir la séance'),
                ),
              ],
            );
          },
        ),
      ),
    ),
  );

  String _disputeType(String type) => switch (type) {
    'NO_SHOW_TUTOR' => 'Absence du tuteur',
    'CONTEST_HELD' => 'Résultat de séance contesté',
    'CONTEST_NO_SHOW_LEARNER' => 'Absence de l’apprenant contestée',
    _ => type,
  };
}

class NotificationState {
  const NotificationState({
    this.loading = false,
    this.items = const [],
    this.error = false,
    this.page = 1,
    this.total = 0,
  });
  final bool loading;
  final List<NotificationRecord> items;
  final bool error;
  final int page;
  final int total;
  NotificationState copyWith({
    bool? loading,
    List<NotificationRecord>? items,
    bool? error,
    int? page,
    int? total,
  }) => NotificationState(
    loading: loading ?? this.loading,
    items: items ?? this.items,
    error: error ?? this.error,
    page: page ?? this.page,
    total: total ?? this.total,
  );
}

sealed class NotificationEvent {
  const NotificationEvent();
}

class LoadNotifications extends NotificationEvent {
  const LoadNotifications({this.read, this.page = 1});
  final bool? read;
  final int page;
}

class ReadNotification extends NotificationEvent {
  const ReadNotification(this.id);
  final String id;
}

class NotificationsBloc extends Bloc<NotificationEvent, NotificationState> {
  NotificationsBloc(this._repository) : super(const NotificationState()) {
    on<LoadNotifications>(_load, transformer: sequential());
    // Serialize writes to keep optimistic reads and rollbacks ordered.
    on<ReadNotification>(_read, transformer: sequential());
  }

  final ApiInteractionsRepository _repository;

  Future<void> _load(
    LoadNotifications event,
    Emitter<NotificationState> emit,
  ) async {
    if (event.page > 1 && event.page <= state.page) return;
    emit(
      state.copyWith(
        loading: true,
        error: false,
        items: event.page == 1 ? const [] : state.items,
        total: event.page == 1 ? 0 : state.total,
      ),
    );
    try {
      final result = await _repository.notifications(
        read: event.read,
        page: event.page,
      );
      emit(
        state.copyWith(
          loading: false,
          items: event.page == 1
              ? result.items
              : [...state.items, ...result.items],
          page: result.page,
          total: result.total,
        ),
      );
    } catch (_) {
      emit(state.copyWith(loading: false, error: true));
    }
  }

  Future<void> _read(
    ReadNotification event,
    Emitter<NotificationState> emit,
  ) async {
    final previous = state.items;
    emit(
      state.copyWith(
        items: previous
            .map(
              (item) => item.id == event.id && item.readAt == null
                  ? NotificationRecord(
                      id: item.id,
                      type: item.type,
                      resourceType: item.resourceType,
                      resourceId: item.resourceId,
                      createdAt: item.createdAt,
                      readAt: DateTime.now(),
                    )
                  : item,
            )
            .toList(),
      ),
    );
    try {
      await _repository.markRead(event.id);
    } catch (_) {
      emit(state.copyWith(items: previous, error: true));
    }
  }
}
