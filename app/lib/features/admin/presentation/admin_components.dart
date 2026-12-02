import 'package:material_ui/material_ui.dart';

class AdminPanel extends StatelessWidget {
  const AdminPanel({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: const Color(0xFF151F2E),
      border: Border.all(color: const Color(0xFF334155)),
      borderRadius: BorderRadius.circular(7),
    ),
    child: child,
  );
}

class AdminStatusLabel extends StatelessWidget {
  const AdminStatusLabel({required this.status, super.key});

  final String status;

  @override
  Widget build(BuildContext context) {
    final color = status == 'OPEN'
        ? const Color(0xFFFBBF24)
        : const Color(0xFF34D399);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        border: Border.all(color: color.withValues(alpha: 0.6)),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        status == 'OPEN' ? 'Open' : 'Resolved',
        style: TextStyle(
          color: color,
          fontSize: 11,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class AdminRetryButton extends StatelessWidget {
  const AdminRetryButton({
    required this.message,
    required this.onRetry,
    super.key,
  });

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(message, textAlign: TextAlign.center),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: onRetry,
          icon: const Icon(Icons.refresh),
          label: const Text('Retry'),
        ),
      ],
    ),
  );
}

class AdminActionError extends StatelessWidget {
  const AdminActionError(this.message, {super.key});

  final String message;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: const Color(0xFF321C25),
      border: Border.all(color: const Color(0xFFFB7185)),
      borderRadius: BorderRadius.circular(5),
    ),
    child: Text(message, style: const TextStyle(color: Color(0xFFFFB4C0))),
  );
}
