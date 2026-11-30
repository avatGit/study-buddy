import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_spacing.dart';
import '../../../shared/widgets/profile_avatar.dart';
import '../domain/tutor.dart';

class TutorCardTile extends StatelessWidget {
  const TutorCardTile({
    required this.tutor,
    required this.universities,
    required this.onTap,
    super.key,
  });

  final TutorCard tutor;
  final List<UniversityOption> universities;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Card(
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppRadii.lg),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                ProfileAvatar(
                  name: tutor.displayName,
                  imageUrl: tutor.avatarUrl,
                  radius: 24,
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Text(
                    tutor.displayName,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                if (tutor.averageRating != null)
                  Row(
                    children: [
                      Icon(
                        Icons.star,
                        size: 18,
                        color: Theme.of(context).colorScheme.tertiary,
                      ),
                      Text(
                        '${tutor.averageRating!.toStringAsFixed(1)} (${tutor.reviewCount ?? 0})',
                        style: Theme.of(context).textTheme.labelLarge,
                      ),
                    ],
                  ),
              ],
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              universityLabel(tutor.universityId, universities),
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: AppSpacing.md),
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.xs,
              children: [
                ...tutor.subjects.map(
                  (subject) => Chip(label: Text(subject.name)),
                ),
                ...tutor.customSubjects.map(
                  (subject) => Chip(label: Text(subject)),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              'Niveau d’étude : ${_studyLevelLabel(tutor.studyLevel)}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const Divider(),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: onTap,
                icon: const Icon(Icons.arrow_forward),
                label: Text(
                  tutor.isOwnProfile ? 'Gérer mon profil' : 'Voir le profil',
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

String _studyLevelLabel(String? value) => switch (value) {
  'LICENCE' => 'Licence',
  'MASTER' => 'Master',
  'DOCTORAT' => 'Doctorat',
  _ => 'Non renseigné',
};

String universityLabel(String? id, List<UniversityOption> universities) {
  if (id == null) return 'Profil ouvert à tous les établissements';
  final university = universities.where((item) => item.id == id).firstOrNull;
  return university == null
      ? 'Université associée · nom indisponible'
      : '${university.name} · affiliation déclarée, non vérifiée';
}
