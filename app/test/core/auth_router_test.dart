import 'package:flutter_test/flutter_test.dart';
import 'package:studybuddy_app/core/router/app_router.dart';
import 'package:studybuddy_app/features/auth/presentation/auth_state.dart';
import 'package:studybuddy_app/features/auth/domain/study_user.dart';

const user = StudyUser(
  id: 'user-id',
  email: 'learner@example.test',
  role: 'USER',
);

const admin = StudyUser(
  id: 'admin-id',
  email: 'admin@example.test',
  role: 'ADMIN',
);

void main() {
  test('redirects a signed-out visitor to authentication', () {
    expect(authRedirect(const AuthState.unauthenticated(), '/home'), '/auth');
    expect(
      authRedirect(const AuthState.unauthenticated(), '/admin', isWeb: true),
      '/auth',
    );
    expect(authRedirect(const AuthState.unauthenticated(), '/auth'), isNull);
  });

  test('sends an authenticated user to home and allows guarded routes', () {
    const authenticated = AuthState(
      status: AuthStatus.authenticated,
      user: user,
    );
    expect(authRedirect(authenticated, '/auth'), '/home');
    expect(authRedirect(authenticated, '/sessions'), isNull);
    expect(authRedirect(authenticated, '/admin', isWeb: true), '/home');
    expect(authRedirect(authenticated, '/admin', isWeb: false), '/home');
  });

  test('routes administrators to Web portal only', () {
    const authenticated = AuthState(
      status: AuthStatus.authenticated,
      user: admin,
    );
    expect(authRedirect(authenticated, '/auth', isWeb: true), '/admin');
    expect(authRedirect(authenticated, '/home', isWeb: true), '/admin');
    expect(authRedirect(authenticated, '/admin', isWeb: true), isNull);
    expect(
      authRedirect(authenticated, '/auth', isWeb: false),
      '/admin-web-required',
    );
    expect(
      authRedirect(authenticated, '/admin-web-required', isWeb: false),
      isNull,
    );
  });

  test(
    'keeps startup on the restoration screen until session check completes',
    () {
      expect(authRedirect(const AuthState.restoring(), '/'), isNull);
      expect(authRedirect(const AuthState.restoring(), '/profile'), '/');
    },
  );
}
