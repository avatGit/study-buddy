import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:studybuddy_app/core/errors/app_failure.dart';
import 'package:studybuddy_app/features/admin/domain/admin_models.dart';
import 'package:studybuddy_app/features/admin/domain/admin_repository.dart';
import 'package:studybuddy_app/features/admin/presentation/admin_disputes_cubit.dart';
import 'package:studybuddy_app/features/admin/presentation/admin_disputes_page.dart';

void main() {
  testWidgets('shows an error with retry, then the empty queue', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final repository = _RetryRepository();
    final cubit = AdminDisputesCubit(repository);
    await cubit.load();

    await tester.pumpWidget(
      MaterialApp(
        home: BlocProvider.value(
          value: cubit,
          child: const Scaffold(
            body: Material(
              child: SizedBox(
                width: 1200,
                height: 800,
                child: AdminDisputesPage(),
              ),
            ),
          ),
        ),
      ),
    );

    expect(find.text('The dispute queue is unavailable.'), findsOneWidget);
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.text('No disputes in this queue'), findsOneWidget);

    await cubit.close();
  });
}

class _RetryRepository implements AdminRepository {
  var _requests = 0;

  @override
  Future<AdminDisputePage> disputes({required int page, String? status}) async {
    _requests++;
    if (_requests == 1) {
      throw const AppFailure(
        kind: FailureKind.unknown,
        message: 'The dispute queue is unavailable.',
      );
    }
    return AdminDisputePage(items: const [], page: page, limit: 20, total: 0);
  }

  @override
  Future<AdminDisputeDetail> dispute(String id) => throw UnimplementedError();

  @override
  Future<AdminDispute> resolveDispute({
    required String id,
    required String outcome,
    required String rationale,
  }) => throw UnimplementedError();

  @override
  Future<AdminTutorPage> tutors({required int page}) =>
      throw UnimplementedError();

  @override
  Future<AdminReviewPage> tutorReviews({
    required String tutorId,
    required int page,
  }) => throw UnimplementedError();

  @override
  Future<AdminModerationResult> suspendTutor({
    required String id,
    required String reason,
  }) => throw UnimplementedError();

  @override
  Future<AdminModerationResult> restoreTutor(String id) =>
      throw UnimplementedError();

  @override
  Future<AdminModerationResult> hideReview({
    required String id,
    required String reason,
  }) => throw UnimplementedError();

  @override
  Future<AdminModerationResult> restoreReview(String id) =>
      throw UnimplementedError();
}
