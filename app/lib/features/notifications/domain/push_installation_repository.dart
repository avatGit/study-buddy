abstract interface class PushInstallationRepository {
  Future<void> register(String fid);
  Future<void> remove(String fid);
}

abstract interface class PushSessionLifecycle {
  Future<bool> unregisterCurrentInstallation();
}
