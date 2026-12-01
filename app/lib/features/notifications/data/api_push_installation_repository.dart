import 'package:dio/dio.dart';

import '../../../core/errors/failure_mapper.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/api_paths.dart';
import '../domain/push_installation_repository.dart';

class ApiPushInstallationRepository implements PushInstallationRepository {
  ApiPushInstallationRepository({required ApiClient client}) : _client = client;

  final ApiClient _client;

  @override
  Future<void> register(String fid) async {
    try {
      await _client.dio.post<Object?>(
        ApiPaths.pushInstallations,
        data: {'fid': fid},
      );
    } on DioException catch (error) {
      throw mapDioFailure(error);
    }
  }

  @override
  Future<void> remove(String fid) async {
    try {
      await _client.dio.delete<Object?>(
        ApiPaths.pushInstallations,
        data: {'fid': fid},
      );
    } on DioException catch (error) {
      throw mapDioFailure(error);
    }
  }
}
