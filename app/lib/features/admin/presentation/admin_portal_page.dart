import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_spacing.dart';
import '../../../features/auth/presentation/auth_cubit.dart';
import '../domain/admin_repository.dart';
import 'admin_disputes_cubit.dart';
import 'admin_disputes_page.dart';
import 'admin_moderation_cubit.dart';
import 'admin_moderation_page.dart';

enum _AdminSection { overview, disputes, tutors, reviews }

const _canvas = Color(0xFF0B1220);
const _sidebar = Color(0xFF111827);
const _surface = Color(0xFF151F2E);
const _raised = Color(0xFF1E293B);
const _border = Color(0xFF334155);
const _text = Color(0xFFF1F5F9);
const _muted = Color(0xFF94A3B8);
const _accent = Color(0xFF60A5FA);

class AdminPortalPage extends StatelessWidget {
  const AdminPortalPage({
    required this.repository,
    this.initialDisputeId,
    super.key,
  });

  final AdminRepository repository;
  final String? initialDisputeId;

  @override
  Widget build(BuildContext context) => MultiBlocProvider(
    providers: [
      BlocProvider(create: (_) => AdminDisputesCubit(repository)),
      BlocProvider(create: (_) => AdminModerationCubit(repository)),
    ],
    child: _AdminTheme(
      child: _AdminPortalShell(initialDisputeId: initialDisputeId),
    ),
  );
}

class _AdminTheme extends StatelessWidget {
  const _AdminTheme({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final scheme =
        ColorScheme.fromSeed(
          seedColor: _accent,
          brightness: Brightness.dark,
        ).copyWith(
          surface: _surface,
          surfaceContainerLowest: _sidebar,
          surfaceContainerLow: _surface,
          surfaceContainer: _raised,
          surfaceContainerHigh: _raised,
          surfaceContainerHighest: _raised,
          outline: _border,
          outlineVariant: _border,
          onSurface: _text,
          onSurfaceVariant: _muted,
          primary: _accent,
        );
    return Theme(
      data: ThemeData(
        useMaterial3: true,
        colorScheme: scheme,
        scaffoldBackgroundColor: _canvas,
        dividerColor: _border,
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: _raised,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(6),
            borderSide: const BorderSide(color: _border),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(6),
            borderSide: const BorderSide(color: _border),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(6),
            borderSide: const BorderSide(color: _accent, width: 2),
          ),
        ),
      ),
      child: child,
    );
  }
}

class _AdminPortalShell extends StatefulWidget {
  const _AdminPortalShell({this.initialDisputeId});

  final String? initialDisputeId;

  @override
  State<_AdminPortalShell> createState() => _AdminPortalShellState();
}

class _AdminPortalShellState extends State<_AdminPortalShell> {
  _AdminSection _section = _AdminSection.overview;

  @override
  void initState() {
    super.initState();
    final disputeId = widget.initialDisputeId;
    if (disputeId != null) {
      _section = _AdminSection.disputes;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_openInitialDispute(disputeId));
      });
    }
  }

  Future<void> _openInitialDispute(String disputeId) async {
    final disputes = context.read<AdminDisputesCubit>();
    await disputes.load();
    await disputes.select(disputeId);
  }

  String get _title => switch (_section) {
    _AdminSection.overview => 'Administration',
    _AdminSection.disputes => 'Dispute review',
    _AdminSection.tutors => 'Tutor moderation',
    _AdminSection.reviews => 'Review moderation',
  };

  void _select(_AdminSection section) {
    setState(() => _section = section);
    if (section == _AdminSection.disputes &&
        context.read<AdminDisputesCubit>().state.items.isEmpty &&
        !context.read<AdminDisputesCubit>().state.isLoading) {
      context.read<AdminDisputesCubit>().load();
    }
    if ((section == _AdminSection.tutors || section == _AdminSection.reviews) &&
        context.read<AdminModerationCubit>().state.tutors.isEmpty &&
        !context.read<AdminModerationCubit>().state.isTutorsLoading) {
      context.read<AdminModerationCubit>().loadTutors();
    }
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final wide = width >= 980;
    return Scaffold(
      backgroundColor: _canvas,
      appBar: wide
          ? null
          : AppBar(
              backgroundColor: _sidebar,
              title: Text(_title),
              leading: Builder(
                builder: (context) => IconButton(
                  tooltip: 'Open administration navigation',
                  onPressed: () => Scaffold.of(context).openDrawer(),
                  icon: const Icon(Icons.menu),
                ),
              ),
              actions: [_AccountMenu()],
            ),
      drawer: wide
          ? null
          : Drawer(
              backgroundColor: _sidebar,
              child: SafeArea(child: _navigation(context)),
            ),
      body: Row(
        children: [
          if (wide)
            SizedBox(
              width: 232,
              child: _navigation(context, showAccount: true),
            ),
          Expanded(
            child: Column(
              children: [
                if (wide)
                  Container(
                    height: 68,
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.xl,
                    ),
                    decoration: const BoxDecoration(
                      color: _sidebar,
                      border: Border(bottom: BorderSide(color: _border)),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            _title,
                            style: Theme.of(context).textTheme.titleLarge
                                ?.copyWith(fontWeight: FontWeight.w600),
                          ),
                        ),
                        _AccountMenu(),
                      ],
                    ),
                  ),
                Expanded(
                  child: switch (_section) {
                    _AdminSection.overview => _Overview(
                      onOpen: (section) => _select(section),
                    ),
                    _AdminSection.disputes => const AdminDisputesPage(),
                    _AdminSection.tutors => const AdminTutorModerationPage(),
                    _AdminSection.reviews => const AdminReviewModerationPage(),
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _navigation(BuildContext context, {bool showAccount = false}) {
    final user = context.select<AuthCubit, String>(
      (cubit) => cubit.state.user?.email ?? 'Administrator',
    );
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Padding(
          padding: EdgeInsets.fromLTRB(20, 20, 16, 20),
          child: Row(
            children: [
              Icon(Icons.school_outlined, color: _accent),
              SizedBox(width: 12),
              Expanded(
                child: Text(
                  'StudyBuddy',
                  style: TextStyle(
                    color: _text,
                    fontSize: 17,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Text(
                'ADMIN',
                style: TextStyle(
                  color: _muted,
                  fontSize: 10,
                  letterSpacing: 1.2,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
        const Divider(height: 1, color: _border),
        const Padding(
          padding: EdgeInsets.fromLTRB(20, 20, 12, 8),
          child: Text(
            'WORKSPACE',
            style: TextStyle(
              color: _muted,
              fontSize: 10,
              letterSpacing: 1.4,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        _NavItem(
          label: 'Overview',
          icon: Icons.grid_view_outlined,
          selected: _section == _AdminSection.overview,
          onPressed: () => _select(_AdminSection.overview),
        ),
        _NavItem(
          label: 'Disputes',
          icon: Icons.gavel_outlined,
          selected: _section == _AdminSection.disputes,
          onPressed: () => _select(_AdminSection.disputes),
        ),
        _NavItem(
          label: 'Tutor profiles',
          icon: Icons.person_search_outlined,
          selected: _section == _AdminSection.tutors,
          onPressed: () => _select(_AdminSection.tutors),
        ),
        _NavItem(
          label: 'Reviews',
          icon: Icons.rate_review_outlined,
          selected: _section == _AdminSection.reviews,
          onPressed: () => _select(_AdminSection.reviews),
        ),
        const Spacer(),
        if (showAccount)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 12, 0),
            child: Text(
              user,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: _muted, fontSize: 12),
            ),
          ),
        if (showAccount)
          TextButton.icon(
            onPressed: () => context.read<AuthCubit>().logout(),
            icon: const Icon(Icons.logout, size: 18),
            label: const Align(
              alignment: Alignment.centerLeft,
              child: Text('Sign out'),
            ),
          ),
        const SizedBox(height: 12),
      ],
    );
    return Material(
      color: _sidebar,
      child: showAccount ? content : SafeArea(child: content),
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onPressed,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
    child: TextButton(
      onPressed: onPressed,
      style: TextButton.styleFrom(
        alignment: Alignment.centerLeft,
        foregroundColor: selected ? _text : _muted,
        backgroundColor: selected ? _raised : Colors.transparent,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
      ),
      child: Row(
        children: [
          Icon(icon, size: 19, color: selected ? _accent : _muted),
          const SizedBox(width: 12),
          Text(label),
        ],
      ),
    ),
  );
}

class _AccountMenu extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final user = context.select<AuthCubit, String>(
      (cubit) => cubit.state.user?.email ?? 'Administrator',
    );
    return PopupMenuButton<String>(
      tooltip: 'Account options',
      onSelected: (value) {
        if (value == 'signOut') context.read<AuthCubit>().logout();
      },
      itemBuilder: (context) => [
        PopupMenuItem(
          enabled: false,
          child: Text(user, overflow: TextOverflow.ellipsis),
        ),
        const PopupMenuItem(value: 'signOut', child: Text('Sign out')),
      ],
      child: Row(
        children: [
          const CircleAvatar(
            radius: 15,
            backgroundColor: _raised,
            child: Icon(Icons.admin_panel_settings_outlined, size: 17),
          ),
          const SizedBox(width: 10),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 220),
            child: Text(
              user,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: _muted, fontSize: 13),
            ),
          ),
          const Icon(Icons.expand_more, color: _muted),
        ],
      ),
    );
  }
}

class _Overview extends StatelessWidget {
  const _Overview({required this.onOpen});

  final ValueChanged<_AdminSection> onOpen;

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.all(28),
    children: [
      Text(
        'Administration workspace',
        style: Theme.of(context).textTheme.headlineSmall?.copyWith(
          color: _text,
          fontWeight: FontWeight.w600,
        ),
      ),
      const SizedBox(height: 8),
      const Text(
        'Review reported sessions and moderate published content. Queue totals are not shown because no statistics endpoint is available.',
        style: TextStyle(color: _muted, height: 1.5),
      ),
      const SizedBox(height: 24),
      Wrap(
        spacing: 12,
        runSpacing: 12,
        children: [
          _OverviewLink(
            icon: Icons.gavel_outlined,
            title: 'Dispute review',
            description: 'Inspect the queue and record a resolution.',
            onPressed: () => onOpen(_AdminSection.disputes),
          ),
          _OverviewLink(
            icon: Icons.person_search_outlined,
            title: 'Tutor profiles',
            description:
                'Review visible profiles and suspend or restore by ID.',
            onPressed: () => onOpen(_AdminSection.tutors),
          ),
          _OverviewLink(
            icon: Icons.rate_review_outlined,
            title: 'Reviews',
            description: 'Inspect visible ratings and moderate by ID.',
            onPressed: () => onOpen(_AdminSection.reviews),
          ),
        ],
      ),
    ],
  );
}

class _OverviewLink extends StatelessWidget {
  const _OverviewLink({
    required this.icon,
    required this.title,
    required this.description,
    required this.onPressed,
  });

  final IconData icon;
  final String title;
  final String description;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 320,
    child: OutlinedButton(
      onPressed: onPressed,
      style: OutlinedButton.styleFrom(
        alignment: Alignment.centerLeft,
        side: const BorderSide(color: _border),
        padding: const EdgeInsets.all(18),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: _accent),
          const SizedBox(height: 14),
          Text(title, style: const TextStyle(color: _text, fontSize: 15)),
          const SizedBox(height: 6),
          Text(description, style: const TextStyle(color: _muted, height: 1.4)),
        ],
      ),
    ),
  );
}

class AdminWebRequiredPage extends StatelessWidget {
  const AdminWebRequiredPage({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.desktop_windows_outlined, size: 36),
              const SizedBox(height: 16),
              Text(
                'Administrator access is available on the Web portal.',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              const Text(
                'Sign in at StudyBuddy on a desktop browser to manage administrator workflows.',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 20),
              FilledButton(
                onPressed: () => context.read<AuthCubit>().logout(),
                child: const Text('Sign out'),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
