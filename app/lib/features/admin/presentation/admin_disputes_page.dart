import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../domain/admin_models.dart';
import 'admin_components.dart';
import 'admin_disputes_cubit.dart';

const _adminBorder = Color(0xFF334155);
const _adminMuted = Color(0xFF94A3B8);
const _adminText = Color(0xFFF1F5F9);

class AdminDisputesPage extends StatelessWidget {
  const AdminDisputesPage({super.key});

  @override
  Widget build(BuildContext context) =>
      BlocListener<AdminDisputesCubit, AdminDisputesState>(
        listenWhen: (previous, current) =>
            previous.actionSuccess != current.actionSuccess &&
            current.actionSuccess != null,
        listener: (context, state) => ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(state.actionSuccess!))),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: LayoutBuilder(
            builder: (context, constraints) => constraints.maxWidth >= 900
                ? Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SizedBox(width: 350, child: _DisputeQueue()),
                      const SizedBox(width: 16),
                      Expanded(child: _DisputeDetail()),
                    ],
                  )
                : Column(
                    children: [
                      SizedBox(height: 340, child: _DisputeQueue()),
                      const SizedBox(height: 14),
                      Expanded(child: _DisputeDetail()),
                    ],
                  ),
          ),
        ),
      );
}

class _DisputeQueue extends StatelessWidget {
  @override
  Widget build(BuildContext context) =>
      BlocBuilder<AdminDisputesCubit, AdminDisputesState>(
        builder: (context, state) {
          final cubit = context.read<AdminDisputesCubit>();
          return AdminPanel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Dispute queue',
                        style: TextStyle(
                          color: _adminText,
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    DropdownButton<String>(
                      value: state.status ?? 'ALL',
                      underline: const SizedBox.shrink(),
                      items: const [
                        DropdownMenuItem(value: 'OPEN', child: Text('Open')),
                        DropdownMenuItem(
                          value: 'RESOLVED',
                          child: Text('Resolved'),
                        ),
                        DropdownMenuItem(value: 'ALL', child: Text('All')),
                      ],
                      onChanged: state.isLoading
                          ? null
                          : (value) => cubit.load(
                              page: 1,
                              status: value == 'ALL' ? null : value,
                              clearStatus: value == 'ALL',
                            ),
                    ),
                  ],
                ),
                const Divider(color: _adminBorder, height: 20),
                Expanded(
                  child: switch ((
                    state.isLoading,
                    state.listFailure,
                    state.items.isEmpty,
                  )) {
                    (true, _, _) => const Center(
                      child: CircularProgressIndicator(),
                    ),
                    (false, final failure?, _) => AdminRetryButton(
                      message: failure.message,
                      onRetry: () => cubit.load(page: state.page),
                    ),
                    (false, _, true) => const _EmptyState(
                      title: 'No disputes in this queue',
                      detail: 'Try another status filter or check back later.',
                    ),
                    _ => ListView.separated(
                      itemCount: state.items.length,
                      separatorBuilder: (_, _) =>
                          const Divider(height: 1, color: _adminBorder),
                      itemBuilder: (context, index) {
                        final item = state.items[index];
                        return _DisputeQueueItem(
                          dispute: item,
                          selected: state.selectedId == item.id,
                          onPressed: () => cubit.select(item.id),
                        );
                      },
                    ),
                  },
                ),
                const Divider(color: _adminBorder, height: 20),
                Row(
                  children: [
                    Text(
                      '${state.total} records',
                      style: const TextStyle(color: _adminMuted, fontSize: 12),
                    ),
                    const Spacer(),
                    IconButton(
                      tooltip: 'Previous page',
                      onPressed: !state.hasPreviousPage || state.isLoading
                          ? null
                          : () => cubit.load(page: state.page - 1),
                      icon: const Icon(Icons.chevron_left),
                    ),
                    Text(
                      '${state.page}',
                      style: const TextStyle(color: _adminText),
                    ),
                    IconButton(
                      tooltip: 'Next page',
                      onPressed: !state.hasNextPage || state.isLoading
                          ? null
                          : () => cubit.load(page: state.page + 1),
                      icon: const Icon(Icons.chevron_right),
                    ),
                  ],
                ),
              ],
            ),
          );
        },
      );
}

class _DisputeQueueItem extends StatelessWidget {
  const _DisputeQueueItem({
    required this.dispute,
    required this.selected,
    required this.onPressed,
  });

  final AdminDispute dispute;
  final bool selected;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Material(
    color: selected ? const Color(0xFF22334A) : Colors.transparent,
    child: InkWell(
      onTap: onPressed,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    _disputeType(dispute.type),
                    style: const TextStyle(
                      color: _adminText,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
                AdminStatusLabel(status: dispute.status),
              ],
            ),
            const SizedBox(height: 5),
            Text(
              'Session ${_shortId(dispute.sessionId)} · ${_date(dispute.createdAt)}',
              style: const TextStyle(color: _adminMuted, fontSize: 12),
            ),
          ],
        ),
      ),
    ),
  );
}

class _DisputeDetail extends StatelessWidget {
  @override
  Widget build(
    BuildContext context,
  ) => BlocBuilder<AdminDisputesCubit, AdminDisputesState>(
    builder: (context, state) {
      if (state.selectedId == null) {
        return const AdminPanel(
          child: _EmptyState(
            title: 'Select a dispute',
            detail: 'Investigation details will appear here.',
          ),
        );
      }
      if (state.isDetailLoading) {
        return const AdminPanel(
          child: Center(child: CircularProgressIndicator()),
        );
      }
      if (state.detailFailure case final failure?) {
        return AdminPanel(
          child: AdminRetryButton(
            message: failure.message,
            onRetry: () =>
                context.read<AdminDisputesCubit>().select(state.selectedId!),
          ),
        );
      }
      final detail = state.detail;
      if (detail == null) {
        return const AdminPanel(
          child: _EmptyState(
            title: 'No dispute selected',
            detail: 'Choose a dispute from the queue.',
          ),
        );
      }
      final dispute = detail.dispute;
      return AdminPanel(
        child: ListView(
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Investigation',
                    style: TextStyle(
                      color: _adminText,
                      fontSize: 18,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                AdminStatusLabel(status: dispute.status),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'Dispute ${dispute.id}',
              style: const TextStyle(color: _adminMuted, fontSize: 12),
            ),
            const Divider(color: _adminBorder, height: 24),
            _InfoLine(label: 'Report type', value: _disputeType(dispute.type)),
            _InfoLine(label: 'Filed', value: _dateTime(dispute.createdAt)),
            _InfoLine(
              label: 'Previous session status',
              value: dispute.priorSessionStatus,
            ),
            _InfoLine(
              label: 'Session status',
              value: _string(detail.session, 'status'),
            ),
            _InfoLine(
              label: 'Schedule',
              value:
                  '${_dateValue(detail.session['startAt'])} – ${_dateValue(detail.session['endAt'])} (${_string(detail.session, 'timeZone')})',
            ),
            const SizedBox(height: 14),
            const Text(
              'Submitted reason',
              style: TextStyle(
                color: _adminMuted,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 5),
            _DetailText(dispute.reason),
            const Divider(color: _adminBorder, height: 24),
            const Text(
              'Participants and subject',
              style: TextStyle(color: _adminText, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 10),
            _IdentityBlock(label: 'Learner', fields: detail.learner),
            const SizedBox(height: 8),
            _IdentityBlock(label: 'Tutor', fields: detail.tutor),
            const SizedBox(height: 8),
            _IdentityBlock(label: 'Subject', fields: detail.subject),
            if (dispute.resolution case final resolution?) ...[
              const Divider(color: _adminBorder, height: 24),
              _InfoLine(label: 'Outcome', value: resolution.outcome),
              _InfoLine(
                label: 'Resolved',
                value: _dateTime(resolution.resolvedAt),
              ),
              const SizedBox(height: 8),
              const Text(
                'Administrator rationale',
                style: TextStyle(color: _adminMuted, fontSize: 12),
              ),
              const SizedBox(height: 5),
              _DetailText(resolution.rationale),
            ],
            if (state.actionFailure case final actionFailure?) ...[
              const SizedBox(height: 14),
              AdminActionError(actionFailure.message),
            ],
            if (dispute.status == 'OPEN') ...[
              const SizedBox(height: 18),
              FilledButton.icon(
                onPressed: state.isResolving
                    ? null
                    : () => _confirmResolution(context, dispute.id),
                icon: state.isResolving
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.fact_check_outlined),
                label: const Text('Resolve dispute'),
              ),
            ],
          ],
        ),
      );
    },
  );
}

Future<void> _confirmResolution(BuildContext context, String disputeId) async {
  final result = await showDialog<({String outcome, String rationale})>(
    context: context,
    builder: (_) => const _ResolutionDialog(),
  );
  if (result == null || !context.mounted) return;
  await context.read<AdminDisputesCubit>().resolve(
    disputeId: disputeId,
    outcome: result.outcome,
    rationale: result.rationale,
  );
}

class _ResolutionDialog extends StatefulWidget {
  const _ResolutionDialog();

  @override
  State<_ResolutionDialog> createState() => _ResolutionDialogState();
}

class _ResolutionDialogState extends State<_ResolutionDialog> {
  final _rationale = TextEditingController();
  String _outcome = 'HELD';
  String? _error;

  @override
  void dispose() {
    _rationale.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Resolve this dispute?'),
    content: SizedBox(
      width: 460,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'This decision updates the session outcome and is recorded in the audit history.',
          ),
          const SizedBox(height: 18),
          DropdownButtonFormField<String>(
            initialValue: _outcome,
            decoration: const InputDecoration(labelText: 'Final outcome'),
            items: const [
              DropdownMenuItem(value: 'HELD', child: Text('Session held')),
              DropdownMenuItem(
                value: 'NO_SHOW_LEARNER',
                child: Text('Learner did not attend'),
              ),
              DropdownMenuItem(
                value: 'NO_SHOW_TUTOR',
                child: Text('Tutor did not attend'),
              ),
              DropdownMenuItem(
                value: 'RESOLVED_NO_FAULT',
                child: Text('Resolved — no fault assigned'),
              ),
            ],
            onChanged: (value) => setState(() => _outcome = value ?? _outcome),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _rationale,
            maxLength: 2000,
            minLines: 3,
            maxLines: 5,
            decoration: InputDecoration(
              labelText: 'Decision rationale',
              errorText: _error,
              alignLabelWithHint: true,
            ),
          ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: () {
          final rationale = _rationale.text.trim();
          if (rationale.isEmpty || rationale.length > 2000) {
            setState(
              () => _error = 'Enter a rationale (up to 2,000 characters).',
            );
            return;
          }
          Navigator.pop(context, (outcome: _outcome, rationale: rationale));
        },
        child: const Text('Confirm resolution'),
      ),
    ],
  );
}

class _InfoLine extends StatelessWidget {
  const _InfoLine({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 5),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 150,
          child: Text(label, style: const TextStyle(color: _adminMuted)),
        ),
        Expanded(
          child: Text(
            value,
            style: const TextStyle(color: _adminText),
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    ),
  );
}

class _IdentityBlock extends StatelessWidget {
  const _IdentityBlock({required this.label, required this.fields});

  final String label;
  final Map<String, Object?>? fields;

  @override
  Widget build(BuildContext context) {
    final name = fields?['fullName'] ?? fields?['displayName'] ?? 'Unavailable';
    final email = fields?['email'];
    final reference = fields?['profileId'] ?? fields?['id'];
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: const Color(0xFF111827),
        border: Border.all(color: _adminBorder),
        borderRadius: BorderRadius.circular(5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(
              color: _adminMuted,
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 3),
          Text('$name', style: const TextStyle(color: _adminText)),
          if (email is String)
            Text(email, style: const TextStyle(color: _adminMuted)),
          if (reference is String)
            Text(
              'Reference $reference',
              style: const TextStyle(color: _adminMuted, fontSize: 11),
            ),
        ],
      ),
    );
  }
}

class _DetailText extends StatelessWidget {
  const _DetailText(this.value);

  final String value;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: const Color(0xFF111827),
      border: Border.all(color: _adminBorder),
      borderRadius: BorderRadius.circular(5),
    ),
    child: SelectableText(value, style: const TextStyle(color: _adminText)),
  );
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.title, required this.detail});

  final String title;
  final String detail;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.inbox_outlined, color: _adminMuted, size: 28),
          const SizedBox(height: 10),
          Text(
            title,
            textAlign: TextAlign.center,
            style: const TextStyle(color: _adminText),
          ),
          const SizedBox(height: 5),
          Text(
            detail,
            textAlign: TextAlign.center,
            style: const TextStyle(color: _adminMuted, fontSize: 12),
          ),
        ],
      ),
    ),
  );
}

String _shortId(String id) => id.length > 10 ? id.substring(0, 10) : id;

String _date(DateTime value) =>
    '${value.toLocal().year}-${value.toLocal().month.toString().padLeft(2, '0')}-${value.toLocal().day.toString().padLeft(2, '0')}';

String _dateTime(DateTime value) =>
    '${_date(value)} ${value.toLocal().hour.toString().padLeft(2, '0')}:${value.toLocal().minute.toString().padLeft(2, '0')}';

String _dateValue(Object? value) {
  if (value is! String) return 'Unavailable';
  return _dateTime(DateTime.parse(value));
}

String _string(Map<String, Object?> map, String key) {
  final value = map[key];
  return value is String ? value : 'Unavailable';
}

String _disputeType(String value) => switch (value) {
  'NO_SHOW_TUTOR' => 'Tutor absence',
  'CONTEST_HELD' => 'Held session contested',
  'CONTEST_NO_SHOW_LEARNER' => 'Learner attendance contested',
  _ => value,
};
