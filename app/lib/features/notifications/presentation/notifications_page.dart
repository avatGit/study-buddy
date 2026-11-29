import 'package:bloc_concurrency/bloc_concurrency.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../shared/widgets/app_states.dart';
import '../../sessions/data/api_interactions_repository.dart';
import '../../sessions/domain/interaction_models.dart';

class NotificationCenterPage extends StatefulWidget {
  const NotificationCenterPage({required this.repository, super.key});
  final ApiInteractionsRepository repository;

  @override
  State<NotificationCenterPage> createState() => _NotificationsPageState();
}

class _NotificationsPageState extends State<NotificationCenterPage> {
  late final _bloc = NotificationsBloc(widget.repository)..add(const _Load());
  bool? _filter;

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
      body: Column(
        children: [
          SegmentedButton<bool?>(
            segments: const [
              ButtonSegment(value: null, label: Text('Toutes')),
              ButtonSegment(value: false, label: Text('Non lues')),
              ButtonSegment(value: true, label: Text('Lues')),
            ],
            selected: {_filter},
            onSelectionChanged: (value) =>
                setState(() => _filter = value.first),
          ),
          Expanded(
            child: BlocBuilder<NotificationsBloc, NotificationState>(
              builder: (context, state) {
                if (state.loading) return const LoadingView();
                if (state.error) {
                  return ErrorView(
                    message: 'Impossible de charger les notifications.',
                    onRetry: () => _bloc.add(const _Load()),
                  );
                }
                final items = state.items
                    .where(
                      (item) =>
                          _filter == null || (item.readAt != null) == _filter,
                    )
                    .toList();
                if (items.isEmpty) {
                  return const EmptyView(message: 'Aucune notification.');
                }
                return ListView(
                  children: items
                      .map(
                        (item) => ListTile(
                          leading: Icon(
                            item.readAt == null
                                ? Icons.notifications_active_outlined
                                : Icons.notifications_none,
                          ),
                          title: Text(_title(item.type)),
                          subtitle: Text(item.createdAt.toLocal().toString()),
                          onTap: () {
                            _bloc.add(_Read(item.id));
                            // The V1 participant API exposes sessions and requests as the relevant resource queue.
                            context.go(
                              '/sessions?resourceType=${item.resourceType}&resourceId=${item.resourceId}',
                            );
                          },
                        ),
                      )
                      .toList(),
                );
              },
            ),
          ),
        ],
      ),
    ),
  );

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

class NotificationState {
  const NotificationState({
    this.loading = false,
    this.items = const [],
    this.error = false,
  });
  final bool loading;
  final List<NotificationRecord> items;
  final bool error;
  NotificationState copyWith({
    bool? loading,
    List<NotificationRecord>? items,
    bool? error,
  }) => NotificationState(
    loading: loading ?? this.loading,
    items: items ?? this.items,
    error: error ?? this.error,
  );
}

sealed class _NotificationEvent {
  const _NotificationEvent();
}

class _Load extends _NotificationEvent {
  const _Load();
}

class _Read extends _NotificationEvent {
  const _Read(this.id);
  final String id;
}

class NotificationsBloc extends Bloc<_NotificationEvent, NotificationState> {
  NotificationsBloc(this._repository) : super(const NotificationState()) {
    on<_Load>(_load, transformer: droppable());
    // Serialize writes to keep optimistic reads and rollbacks ordered.
    on<_Read>(_read, transformer: sequential());
  }

  final ApiInteractionsRepository _repository;

  Future<void> _load(_Load event, Emitter<NotificationState> emit) async {
    emit(state.copyWith(loading: true, error: false));
    try {
      emit(
        state.copyWith(
          loading: false,
          items: await _repository.notifications(),
        ),
      );
    } catch (_) {
      emit(state.copyWith(loading: false, error: true));
    }
  }

  Future<void> _read(_Read event, Emitter<NotificationState> emit) async {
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
