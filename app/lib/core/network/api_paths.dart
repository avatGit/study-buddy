abstract final class ApiPaths {
  static const register = '/api/auth/register';
  static const login = '/api/auth/login';
  static const refresh = '/api/auth/refresh';
  static const logout = '/api/auth/logout';
  static const currentUser = '/api/users/me';
  static const updateCurrentUser = '/api/users/me';
  static const changeCurrentPassword = '/api/users/me/password';
  static const currentUserAvatar = '/api/users/me/avatar';
  static const universities = '/api/universities';
  static const subjects = '/api/subjects';
  static const tutors = '/api/tutors';
  static const myTutorProfile = '$tutors/me/profile';
  static const myTutorSubjects = '$tutors/me/subjects';
  static const myTutorAvailabilities = '$tutors/me/availabilities';
  static const myTutorExceptions = '$tutors/me/exceptions';
  static const publishMyTutorProfile = '$tutors/me/publish';
  static const unpublishMyTutorProfile = '$tutors/me/unpublish';

  static String tutorProfile(String id) => '$tutors/$id';
}
