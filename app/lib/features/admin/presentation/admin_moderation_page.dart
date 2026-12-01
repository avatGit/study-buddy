import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../domain/admin_models.dart';
import 'admin_components.dart';
import 'admin_moderation_cubit.dart';

class AdminTutorModerationPage extends StatelessWidget {
  const AdminTutorModerationPage({super.key});

  @override
  Widget build(
    BuildContext context,
  ) => BlocListener<AdminModerationCubit, AdminModerationState>(
    listenWhen: (previous, current) =>
        previous.actionSuccess != current.actionSuccess &&
        current.actionSuccess != null,
    listener: (context, state) => ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(state.actionSuccess!))),
    child: Padding(
      padding: const EdgeInsets.all(20),
      child: LayoutBuilder(
        builder: (context, constraints) => SingleChildScrollView(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1050),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const _SectionIntro(
                    title: 'Tutor profiles',
                    description:
                        'Browse active profiles returned by the existing tutor catalogue. Suspension requires a reason and is recorded by the API.',
                  ),
                  const SizedBox(height: 16),
                  _SuspendedTutorRestore(),
                  if (constraints.maxWidth > 700) ...[
                    const SizedBox(height: 16),
                    const _ModerationResultBanner(),
                  ],
                  const SizedBox(height: 16),
                  const _ActiveTutorList(),
                  if (constraints.maxWidth <= 700) ...[
                    const SizedBox(height: 16),
                    const _ModerationResultBanner(),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class AdminReviewModerationPage extends StatelessWidget {
  const AdminReviewModerationPage({super.key});

  @override
  Widget build(
    BuildContext context,
  ) => BlocListener<AdminModerationCubit, AdminModerationState>(
    listenWhen: (previous, current) =>
        previous.actionSuccess != current.actionSuccess &&
        current.actionSuccess != null,
    listener: (context, state) => ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(state.actionSuccess!))),
    child: Padding(
      padding: const EdgeInsets.all(20),
      child: LayoutBuilder(
        builder: (context, constraints) => SingleChildScrollView(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1050),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const _SectionIntro(
                    title: 'Review moderation',
                    description:
                        'Only visible reviews for active tutors in your API-authorized scope can be browsed here. Hidden reviews can be restored by their review ID.',
                  ),
                  const SizedBox(height: 16),
                  _TutorReviewBrowser(),
                  const SizedBox(height: 16),
                  _HiddenReviewRestore(),
                  const SizedBox(height: 16),
                  const _ModerationResultBanner(),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class _SectionIntro extends StatelessWidget {
  const _SectionIntro({required this.title, required this.description});

  final String title;
  final String description;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        title,
        style: Theme.of(context).textTheme.headlineSmall?.copyWith(
          color: const Color(0xFFF1F5F9),
          fontWeight: FontWeight.w600,
        ),
      ),
      const SizedBox(height: 7),
      Text(
        description,
        style: const TextStyle(color: Color(0xFF94A3B8), height: 1.5),
      ),
    ],
  );
}

class _ActiveTutorList extends StatelessWidget {
  const _ActiveTutorList();

  @override
  Widget build(
    BuildContext context,
  ) => BlocBuilder<AdminModerationCubit, AdminModerationState>(
    builder: (context, state) {
      final cubit = context.read<AdminModerationCubit>();
      return AdminPanel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Active tutor profiles',
                    style: TextStyle(
                      color: Color(0xFFF1F5F9),
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Refresh profiles',
                  onPressed: state.isTutorsLoading
                      ? null
                      : () => cubit.loadTutors(page: state.tutorPage),
                  icon: const Icon(Icons.refresh),
                ),
              ],
            ),
            const Divider(color: Color(0xFF334155)),
            if (state.isTutorsLoading)
              const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (state.tutorsFailure case final failure?)
              AdminRetryButton(
                message: failure.message,
                onRetry: () => cubit.loadTutors(page: state.tutorPage),
              )
            else if (state.tutors.isEmpty)
              const Padding(
                padding: EdgeInsets.all(22),
                child: Text(
                  'No active profiles are visible in this administrator account’s university scope.',
                  style: TextStyle(color: Color(0xFF94A3B8)),
                ),
              )
            else
              ...state.tutors.map(
                (tutor) => _TutorRow(
                  tutor: tutor,
                  isActing: state.isActing,
                  onReviews: () => context
                      .read<AdminModerationCubit>()
                      .loadReviews(tutor.id),
                  onSuspend: () => _confirmSuspend(context, tutor),
                ),
              ),
            const Divider(color: Color(0xFF334155)),
            Row(
              children: [
                Text(
                  '${state.tutorTotal} visible profiles',
                  style: const TextStyle(
                    color: Color(0xFF94A3B8),
                    fontSize: 12,
                  ),
                ),
                const Spacer(),
                IconButton(
                  tooltip: 'Previous page',
                  onPressed:
                      !state.hasPreviousTutorPage || state.isTutorsLoading
                      ? null
                      : () => cubit.loadTutors(page: state.tutorPage - 1),
                  icon: const Icon(Icons.chevron_left),
                ),
                Text(
                  '${state.tutorPage}',
                  style: const TextStyle(color: Color(0xFFF1F5F9)),
                ),
                IconButton(
                  tooltip: 'Next page',
                  onPressed: !state.hasNextTutorPage || state.isTutorsLoading
                      ? null
                      : () => cubit.loadTutors(page: state.tutorPage + 1),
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

class _TutorRow extends StatelessWidget {
  const _TutorRow({
    required this.tutor,
    required this.isActing,
    required this.onReviews,
    required this.onSuspend,
  });

  final AdminTutor tutor;
  final bool isActing;
  final VoidCallback onReviews;
  final VoidCallback onSuspend;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 11),
    child: LayoutBuilder(
      builder: (context, constraints) {
        final actions = Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            TextButton.icon(
              onPressed: onReviews,
              icon: const Icon(Icons.rate_review_outlined, size: 17),
              label: const Text('Reviews'),
            ),
            TextButton.icon(
              onPressed: isActing ? null : onSuspend,
              icon: const Icon(Icons.block_outlined, size: 17),
              label: const Text('Suspend'),
              style: TextButton.styleFrom(
                foregroundColor: const Color(0xFFFB7185),
              ),
            ),
          ],
        );
        final identity = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              tutor.displayName,
              style: const TextStyle(
                color: Color(0xFFF1F5F9),
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              '${tutor.reviewCount} reviews · ${tutor.averageRating.toStringAsFixed(1)} average · ${tutor.universityId ?? 'Global'}',
              style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 12),
            ),
            const SizedBox(height: 4),
            Text(
              tutor.bio,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Color(0xFFCBD5E1), fontSize: 12),
            ),
            Text(
              'Profile ID ${tutor.id}',
              style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 11),
            ),
          ],
        );
        return Container(
          decoration: const BoxDecoration(
            border: Border(bottom: BorderSide(color: Color(0xFF334155))),
          ),
          child: constraints.maxWidth > 700
              ? Row(
                  children: [
                    Expanded(child: identity),
                    actions,
                  ],
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [identity, actions],
                ),
        );
      },
    ),
  );
}

Future<void> _confirmSuspend(BuildContext context, AdminTutor tutor) async {
  final reason = await showDialog<String>(
    context: context,
    builder: (_) => const _ReasonDialog(
      title: 'Suspend tutor profile?',
      message:
          'This removes the active profile from public discovery and prevents new requests. Existing sessions remain available.',
      confirmLabel: 'Suspend profile',
      fieldLabel: 'Reason',
    ),
  );
  if (reason == null || !context.mounted) return;
  await context.read<AdminModerationCubit>().suspendTutor(tutor.id, reason);
}

class _TutorReviewBrowser extends StatelessWidget {
  @override
  Widget build(BuildContext context) =>
      BlocBuilder<AdminModerationCubit, AdminModerationState>(
        builder: (context, state) {
          final cubit = context.read<AdminModerationCubit>();
          final selectedTutor = state.tutors
              .where((tutor) => tutor.id == state.reviewTutorId)
              .firstOrNull;
          return AdminPanel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Visible reviews',
                  style: TextStyle(
                    color: Color(0xFFF1F5F9),
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 12),
                if (state.tutors.isEmpty &&
                    !state.isTutorsLoading &&
                    state.tutorsFailure == null)
                  OutlinedButton.icon(
                    onPressed: () => cubit.loadTutors(),
                    icon: const Icon(Icons.search),
                    label: const Text('Load in-scope active tutors'),
                  )
                else if (state.tutorsFailure case final failure?)
                  AdminRetryButton(
                    message: failure.message,
                    onRetry: () => cubit.loadTutors(),
                  )
                else
                  DropdownButtonFormField<String>(
                    initialValue: selectedTutor?.id,
                    decoration: const InputDecoration(
                      labelText: 'Active tutor profile',
                    ),
                    hint: const Text('Choose a visible profile'),
                    items: state.tutors
                        .map(
                          (tutor) => DropdownMenuItem(
                            value: tutor.id,
                            child: Text(
                              tutor.displayName,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        )
                        .toList(growable: false),
                    onChanged: state.isTutorsLoading
                        ? null
                        : (id) {
                            if (id != null) cubit.loadReviews(id);
                          },
                  ),
                if (state.reviewTutorId != null) ...[
                  const SizedBox(height: 14),
                  if (state.isReviewsLoading)
                    const Padding(
                      padding: EdgeInsets.all(20),
                      child: Center(child: CircularProgressIndicator()),
                    )
                  else if (state.reviewsFailure case final failure?)
                    AdminRetryButton(
                      message: failure.message,
                      onRetry: () => cubit.loadReviews(
                        state.reviewTutorId!,
                        page: state.reviewPage,
                      ),
                    )
                  else if (state.reviews.isEmpty)
                    const Padding(
                      padding: EdgeInsets.all(12),
                      child: Text(
                        'No visible reviews for this profile.',
                        style: TextStyle(color: Color(0xFF94A3B8)),
                      ),
                    )
                  else
                    ...state.reviews.map(
                      (review) => _ReviewRow(
                        review: review,
                        isActing: state.isActing,
                        onHide: () => _confirmHide(context, review),
                      ),
                    ),
                  if (state.reviewTotal > state.reviewLimit)
                    Row(
                      children: [
                        Text(
                          '${state.reviewTotal} visible reviews',
                          style: const TextStyle(
                            color: Color(0xFF94A3B8),
                            fontSize: 12,
                          ),
                        ),
                        const Spacer(),
                        IconButton(
                          tooltip: 'Previous page',
                          onPressed:
                              !state.hasPreviousReviewPage ||
                                  state.isReviewsLoading
                              ? null
                              : () => cubit.loadReviews(
                                  state.reviewTutorId!,
                                  page: state.reviewPage - 1,
                                ),
                          icon: const Icon(Icons.chevron_left),
                        ),
                        Text(
                          '${state.reviewPage}',
                          style: const TextStyle(color: Color(0xFFF1F5F9)),
                        ),
                        IconButton(
                          tooltip: 'Next page',
                          onPressed:
                              !state.hasNextReviewPage || state.isReviewsLoading
                              ? null
                              : () => cubit.loadReviews(
                                  state.reviewTutorId!,
                                  page: state.reviewPage + 1,
                                ),
                          icon: const Icon(Icons.chevron_right),
                        ),
                      ],
                    ),
                ],
              ],
            ),
          );
        },
      );
}

class _ReviewRow extends StatelessWidget {
  const _ReviewRow({
    required this.review,
    required this.isActing,
    required this.onHide,
  });

  final AdminReview review;
  final bool isActing;
  final VoidCallback onHide;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(vertical: 10),
    decoration: const BoxDecoration(
      border: Border(bottom: BorderSide(color: Color(0xFF334155))),
    ),
    child: LayoutBuilder(
      builder: (context, constraints) {
        final details = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${review.rating} / 5 · ${review.createdAt.toLocal()}',
              style: const TextStyle(color: Color(0xFFF1F5F9)),
            ),
            Text(
              'Anonymous review ID ${review.id}',
              style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 11),
            ),
          ],
        );
        final hide = TextButton.icon(
          onPressed: isActing ? null : onHide,
          icon: const Icon(Icons.visibility_off_outlined, size: 17),
          label: const Text('Hide'),
          style: TextButton.styleFrom(foregroundColor: const Color(0xFFFB7185)),
        );
        return constraints.maxWidth > 620
            ? Row(
                children: [
                  Expanded(child: details),
                  hide,
                ],
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [details, hide],
              );
      },
    ),
  );
}

Future<void> _confirmHide(BuildContext context, AdminReview review) async {
  final reason = await showDialog<String>(
    context: context,
    builder: (_) => const _ReasonDialog(
      title: 'Hide this review?',
      message:
          'The review will no longer be public or contribute to the tutor rating aggregate. The reason is retained in the audit history.',
      confirmLabel: 'Hide review',
      fieldLabel: 'Moderation reason',
    ),
  );
  if (reason == null || !context.mounted) return;
  await context.read<AdminModerationCubit>().hideReview(review.id, reason);
}

class _SuspendedTutorRestore extends StatefulWidget {
  @override
  State<_SuspendedTutorRestore> createState() => _SuspendedTutorRestoreState();
}

class _SuspendedTutorRestoreState extends State<_SuspendedTutorRestore> {
  final _id = TextEditingController();

  @override
  void dispose() {
    _id.dispose();
    super.dispose();
  }

  @override
  Widget build(
    BuildContext context,
  ) => BlocBuilder<AdminModerationCubit, AdminModerationState>(
    builder: (context, state) => AdminPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Restore a suspended profile',
            style: TextStyle(
              color: Color(0xFFF1F5F9),
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 5),
          const Text(
            'The API has no suspended-profile list. Enter a known profile ID; restoration rechecks publication requirements.',
            style: TextStyle(color: Color(0xFF94A3B8), fontSize: 12),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _id,
                  decoration: const InputDecoration(
                    labelText: 'Tutor profile ID',
                    hintText: '24-character ObjectId',
                  ),
                ),
              ),
              const SizedBox(width: 10),
              FilledButton(
                onPressed: state.isActing
                    ? null
                    : () => _confirmRestoreTutor(context, _id.text),
                child: const Text('Restore'),
              ),
            ],
          ),
        ],
      ),
    ),
  );
}

Future<void> _confirmRestoreTutor(BuildContext context, String value) async {
  final id = value.trim();
  if (!_isObjectId(id)) {
    _showLocalError(context, 'Enter a valid 24-character profile ID.');
    return;
  }
  final confirmed = await _confirmById(
    context,
    title: 'Restore tutor profile?',
    message:
        'The API will restore profile $id only if its current publication requirements are satisfied.',
    label: 'Restore profile',
  );
  if (!confirmed || !context.mounted) return;
  await context.read<AdminModerationCubit>().restoreTutor(id);
}

class _HiddenReviewRestore extends StatefulWidget {
  @override
  State<_HiddenReviewRestore> createState() => _HiddenReviewRestoreState();
}

class _HiddenReviewRestoreState extends State<_HiddenReviewRestore> {
  final _id = TextEditingController();

  @override
  void dispose() {
    _id.dispose();
    super.dispose();
  }

  @override
  Widget build(
    BuildContext context,
  ) => BlocBuilder<AdminModerationCubit, AdminModerationState>(
    builder: (context, state) => AdminPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Restore a hidden review',
            style: TextStyle(
              color: Color(0xFFF1F5F9),
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 5),
          const Text(
            'Hidden reviews are omitted from public listing. Enter a known review ID from an audit record.',
            style: TextStyle(color: Color(0xFF94A3B8), fontSize: 12),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _id,
                  decoration: const InputDecoration(
                    labelText: 'Review ID',
                    hintText: '24-character ObjectId',
                  ),
                ),
              ),
              const SizedBox(width: 10),
              FilledButton(
                onPressed: state.isActing
                    ? null
                    : () => _confirmRestoreReview(context, _id.text),
                child: const Text('Restore'),
              ),
            ],
          ),
        ],
      ),
    ),
  );
}

Future<void> _confirmRestoreReview(BuildContext context, String value) async {
  final id = value.trim();
  if (!_isObjectId(id)) {
    _showLocalError(context, 'Enter a valid 24-character review ID.');
    return;
  }
  final confirmed = await _confirmById(
    context,
    title: 'Restore hidden review?',
    message:
        'The API will make review $id public and include its rating in tutor aggregates.',
    label: 'Restore review',
  );
  if (!confirmed || !context.mounted) return;
  await context.read<AdminModerationCubit>().restoreReview(id);
}

class _ModerationResultBanner extends StatelessWidget {
  const _ModerationResultBanner();

  @override
  Widget build(BuildContext context) =>
      BlocBuilder<AdminModerationCubit, AdminModerationState>(
        builder: (context, state) {
          if (state.actionFailure case final failure?) {
            return AdminActionError(failure.message);
          }
          if (state.actionSuccess case final success?) {
            return AdminPanel(
              child: Row(
                children: [
                  const Icon(
                    Icons.check_circle_outline,
                    color: Color(0xFF34D399),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      success,
                      style: const TextStyle(color: Color(0xFFF1F5F9)),
                    ),
                  ),
                  if (state.isActing)
                    const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                ],
              ),
            );
          }
          return const SizedBox.shrink();
        },
      );
}

class _ReasonDialog extends StatefulWidget {
  const _ReasonDialog({
    required this.title,
    required this.message,
    required this.confirmLabel,
    required this.fieldLabel,
  });

  final String title;
  final String message;
  final String confirmLabel;
  final String fieldLabel;

  @override
  State<_ReasonDialog> createState() => _ReasonDialogState();
}

class _ReasonDialogState extends State<_ReasonDialog> {
  final _reason = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.title),
    content: SizedBox(
      width: 440,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(widget.message),
          const SizedBox(height: 14),
          TextField(
            controller: _reason,
            minLines: 2,
            maxLines: 4,
            maxLength: 2000,
            decoration: InputDecoration(
              labelText: widget.fieldLabel,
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
          final reason = _reason.text.trim();
          if (reason.isEmpty || reason.length > 2000) {
            setState(() => _error = 'Enter a reason (up to 2,000 characters).');
            return;
          }
          Navigator.pop(context, reason);
        },
        child: Text(widget.confirmLabel),
      ),
    ],
  );
}

Future<bool> _confirmById(
  BuildContext context, {
  required String title,
  required String message,
  required String label,
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: SelectableText(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(label),
          ),
        ],
      ),
    ) ??
    false;

void _showLocalError(BuildContext context, String message) {
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
}

bool _isObjectId(String value) => RegExp(r'^[a-fA-F0-9]{24}$').hasMatch(value);
