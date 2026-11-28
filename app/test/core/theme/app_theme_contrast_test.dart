import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:studybuddy_app/core/theme/app_colors.dart';
import 'package:studybuddy_app/core/theme/app_theme.dart';
import 'package:studybuddy_app/features/auth/data/auth_repository_provider.dart';
import 'package:studybuddy_app/features/auth/data/mock_auth_repository.dart';
import 'package:studybuddy_app/features/auth/presentation/auth_page.dart';
import 'package:studybuddy_app/features/tutor_search/data/mock_tutor_search_repository.dart';
import 'package:studybuddy_app/features/tutor_search/presentation/tutor_search_cubit.dart';
import 'package:studybuddy_app/features/tutor_search/presentation/tutor_profile_page.dart';
import 'package:studybuddy_app/features/tutor_search/presentation/tutor_search_page.dart';
import 'package:studybuddy_app/study_buddy_app.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

void main() {
  for (final systemBrightness in [Brightness.light, Brightness.dark]) {
    testWidgets(
      'keeps component contrast accessible when system is $systemBrightness',
      (tester) async {
        tester.platformDispatcher.platformBrightnessTestValue =
            systemBrightness;
        addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light,
            darkTheme: ThemeData.dark(),
            themeMode: ThemeMode.light,
            home: const Scaffold(body: SizedBox.expand()),
          ),
        );
        final theme = Theme.of(tester.element(find.byType(Scaffold)));

        expect(theme.brightness, Brightness.light);
        _expectContrast(
          theme.textTheme.bodyLarge?.color,
          theme.inputDecorationTheme.fillColor,
          'field text',
        );
        _expectContrast(
          theme.inputDecorationTheme.labelStyle?.color,
          theme.inputDecorationTheme.fillColor,
          'field label',
        );
        _expectContrast(
          theme.inputDecorationTheme.hintStyle?.color,
          theme.inputDecorationTheme.fillColor,
          'field hint',
        );
        expect(
          theme.inputDecorationTheme.enabledBorder?.borderSide.color,
          AppColors.outline,
        );
        expect(theme.textSelectionTheme.cursorColor, AppColors.primary);
        _expectContrast(
          theme.textTheme.bodyMedium?.color,
          theme.cardTheme.color,
          'card text',
        );

        final buttonStyle = theme.filledButtonTheme.style!;
        _expectContrast(
          buttonStyle.foregroundColor?.resolve(const {}),
          buttonStyle.backgroundColor?.resolve(const {}),
          'filled button text',
        );
        _expectContrast(
          buttonStyle.foregroundColor?.resolve(const {WidgetState.disabled}),
          buttonStyle.backgroundColor?.resolve(const {WidgetState.disabled}),
          'disabled button text',
        );
        final chipTheme = theme.chipTheme;
        _expectContrast(
          chipTheme.labelStyle?.color,
          chipTheme.backgroundColor,
          'chip text',
        );
        _expectContrast(
          chipTheme.secondaryLabelStyle?.color,
          chipTheme.selectedColor,
          'selected chip text',
        );
        _expectContrast(
          theme.snackBarTheme.contentTextStyle?.color,
          theme.snackBarTheme.backgroundColor,
          'message text',
        );
        _expectContrast(
          theme.appBarTheme.foregroundColor,
          theme.appBarTheme.backgroundColor,
          'app bar text',
        );
        final navigationTheme = theme.navigationBarTheme;
        _expectContrast(
          navigationTheme.labelTextStyle?.resolve(const {
            WidgetState.selected,
          })?.color,
          navigationTheme.indicatorColor,
          'selected navigation label',
        );
        _expectContrast(
          navigationTheme.labelTextStyle?.resolve(const {})?.color,
          navigationTheme.backgroundColor,
          'navigation label',
        );
      },
    );

    testWidgets(
      'StudyBuddy authentication stays legible when system is $systemBrightness',
      (tester) async {
        tester.platformDispatcher.platformBrightnessTestValue =
            systemBrightness;
        addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);

        await tester.pumpWidget(
          StudyBuddyApp(
            dependencies: AuthDependencies.withRepository(
              MockAuthRepository(delay: Duration.zero),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final app = tester.widget<MaterialApp>(find.byType(MaterialApp));
        expect(app.themeMode, ThemeMode.light);
        expect(
          Theme.of(tester.element(find.byType(AuthPage))).brightness,
          Brightness.light,
        );
        final editable = tester.widget<EditableText>(
          find.byType(EditableText).first,
        );
        expect(
          _contrast(editable.style.color!, AppColors.surfaceContainerLowest),
          greaterThanOrEqualTo(4.5),
        );
      },
    );
  }

  testWidgets('dark system mode keeps tutor search cards legible', (
    tester,
  ) async {
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    final repository = MockTutorSearchRepository();
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        darkTheme: ThemeData.dark(),
        themeMode: ThemeMode.light,
        home: Scaffold(
          body: BlocProvider(
            create: (_) => TutorSearchCubit(repository),
            child: const TutorSearchPage(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Maya Lin'), findsOneWidget);
    expect(
      Theme.of(tester.element(find.byType(TutorSearchPage))).brightness,
      Brightness.light,
    );
    final theme = Theme.of(tester.element(find.byType(TutorSearchPage)));
    _expectContrast(
      theme.textTheme.titleMedium?.color,
      theme.cardTheme.color,
      'tutor card text',
    );
  });

  testWidgets('dark system mode keeps the public tutor profile legible', (
    tester,
  ) async {
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    final repository = MockTutorSearchRepository();
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        darkTheme: ThemeData.dark(),
        themeMode: ThemeMode.light,
        home: Scaffold(
          body: BlocProvider(
            create: (_) => TutorProfileCubit(repository),
            child: const TutorProfilePage(tutorId: '670000000000000000000021'),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Maya Lin'), findsOneWidget);
    expect(
      Theme.of(tester.element(find.byType(TutorProfilePage))).brightness,
      Brightness.light,
    );
    _expectContrast(
      Theme.of(
        tester.element(find.byType(TutorProfilePage)),
      ).textTheme.bodyMedium?.color,
      Theme.of(tester.element(find.byType(TutorProfilePage))).cardTheme.color,
      'public tutor profile text',
    );
  });

  testWidgets('navigation remains legible in dark system mode', (tester) async {
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        darkTheme: ThemeData.dark(),
        themeMode: ThemeMode.light,
        home: Scaffold(
          appBar: AppBar(title: const Text('StudyBuddy')),
          bottomNavigationBar: NavigationBar(
            destinations: const [
              NavigationDestination(icon: Icon(Icons.home), label: 'Accueil'),
              NavigationDestination(
                icon: Icon(Icons.search),
                label: 'Rechercher',
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('StudyBuddy'), findsOneWidget);
    expect(find.text('Accueil'), findsOneWidget);
    expect(find.text('Rechercher'), findsOneWidget);
    expect(
      Theme.of(tester.element(find.byType(NavigationBar))).brightness,
      Brightness.light,
    );
  });
}

void _expectContrast(Color? foreground, Color? background, String target) {
  expect(foreground, isNotNull, reason: '$target foreground must be explicit');
  expect(background, isNotNull, reason: '$target background must be explicit');
  final ratio = _contrast(foreground!, background!);
  expect(ratio, greaterThanOrEqualTo(4.5), reason: '$target contrast');
}

double _contrast(Color foreground, Color background) {
  final first = foreground.computeLuminance();
  final second = background.computeLuminance();
  return (math.max(first, second) + 0.05) / (math.min(first, second) + 0.05);
}
