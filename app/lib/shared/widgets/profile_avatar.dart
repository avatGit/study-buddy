import 'package:material_ui/material_ui.dart';

class ProfileAvatar extends StatelessWidget {
  const ProfileAvatar({
    required this.name,
    this.imageUrl,
    this.radius = 24,
    super.key,
  });

  final String name;
  final String? imageUrl;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final initials = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((part) => part.isNotEmpty)
        .take(2)
        .map((part) => part.characters.first.toUpperCase())
        .join();
    final fallback = CircleAvatar(
      radius: radius,
      child: Text(initials.isEmpty ? '?' : initials),
    );
    if (imageUrl == null || imageUrl!.isEmpty) return fallback;
    return CircleAvatar(
      radius: radius,
      child: ClipOval(
        child: SizedBox.square(
          dimension: radius * 2,
          child: Image.network(
            imageUrl!,
            fit: BoxFit.cover,
            errorBuilder: (context, error, stackTrace) => fallback,
          ),
        ),
      ),
    );
  }
}
