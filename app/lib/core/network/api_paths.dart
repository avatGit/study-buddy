abstract final class ApiPaths {
  static const register = '/api/auth/register';
  static const login = '/api/auth/login';
  static const refresh = '/api/auth/refresh';
  static const logout = '/api/auth/logout';
  static const currentUser = '/api/users/me';
  static const universities = '/api/universities';
  static const subjects = '/api/subjects';
  static const tutors = '/api/tutors';

  static String tutorProfile(String id) => '$tutors/$id';
}
