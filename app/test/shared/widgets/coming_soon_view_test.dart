import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:studybuddy_app/core/theme/app_theme.dart';
import 'package:studybuddy_app/shared/widgets/coming_soon_view.dart';

void main() {
  testWidgets('shows a themed message, icon and working back action', (
    tester,
  ) async {
    var returned = false;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: ComingSoonView(
            icon: Icons.notifications_none,
            message: 'Les notifications arrivent en V2.',
            onBack: () => returned = true,
          ),
        ),
      ),
    );

    expect(find.text('Bientôt disponible'), findsOneWidget);
    expect(find.text('Les notifications arrivent en V2.'), findsOneWidget);
    expect(find.byIcon(Icons.notifications_none), findsOneWidget);
    await tester.tap(find.text('Retour'));
    expect(returned, isTrue);
  });
}
