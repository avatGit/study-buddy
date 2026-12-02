import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_spacing.dart';
import '../../tutor_search/domain/tutor.dart';
import '../../tutor_search/presentation/tutor_profile_page.dart'
    show TutorProfileContent;
import '../domain/tutor_profile_repository.dart';

class TutorProfilePreviewPage extends StatelessWidget {
  const TutorProfilePreviewPage({
    required this.tutor,
    required this.status,
    required this.missingFields,
    super.key,
  });

  final TutorProfile tutor;
  final TutorProfileStatus status;
  final List<String> missingFields;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Preview')),
    body: SafeArea(
      top: false,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.pageMargin,
              AppSpacing.sm,
              AppSpacing.pageMargin,
              0,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Aperçu privé · statut : ${_statusLabel(status)}',
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                const SizedBox(height: AppSpacing.xs),
                const Text(
                  'Cet aperçu ne publie pas ton profil et ne modifie pas son statut.',
                ),
                if (missingFields.isNotEmpty) ...[
                  const SizedBox(height: AppSpacing.sm),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(AppSpacing.md),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Brouillon incomplet · informations à compléter',
                          ),
                          const SizedBox(height: AppSpacing.xs),
                          ...missingFields.map((field) => Text('• $field')),
                        ],
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          Expanded(
            child: TutorProfileContent(
              tutor: tutor,
              universities: const [],
              previewMode: true,
            ),
          ),
        ],
      ),
    ),
  );

  static String _statusLabel(TutorProfileStatus status) => switch (status) {
    TutorProfileStatus.draft => 'brouillon',
    TutorProfileStatus.active => 'publié',
    TutorProfileStatus.suspended => 'suspendu',
  };
}
