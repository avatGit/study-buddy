import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:studybuddy_app/shared/widgets/brand_splash.dart';

void main() {
  testWidgets('shows StudyBuddy branding while startup is loading', (
    tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: BrandSplash()));

    expect(find.text('StudyBuddy'), findsOneWidget);
    expect(find.text('Apprenons ensemble.'), findsOneWidget);
    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is Image &&
            widget.image ==
                const AssetImage('assets/branding/study-buddy-logo.png'),
      ),
      findsOneWidget,
    );
  });
}
