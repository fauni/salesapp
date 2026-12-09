import 'package:dio/dio.dart';

import '../models/sap_connection.dart';
import '../network/api_error.dart';

/// Admin-only view/edit of the SAP Service Layer connection
/// (`/api/sap-connection`). All calls 403 for non-Administrator callers — the
/// backend enforces this, the UI just hides the entry point (app_drawer.dart).
/// Test and save make the backend do a real SAP login with the given values;
/// a failure comes back as SAP's own error.
class SapConnectionRepository {
  final Dio _dio;

  SapConnectionRepository({required Dio dio}) : _dio = dio;

  /// GET /api/sap-connection
  Future<SapConnection> get() async {
    try {
      final resp = await _dio.get('/api/sap-connection');
      return SapConnection.fromJson(
          Map<String, dynamic>.from(resp.data as Map));
    } on DioException catch (e) {
      throw mapDioError(e);
    }
  }

  /// POST /api/sap-connection/test — tries the values without saving.
  /// [password] null keeps (tests with) the current one.
  Future<void> test({
    required String baseUrl,
    required String companyDb,
    required String username,
    String? password,
  }) async {
    try {
      await _dio.post('/api/sap-connection/test',
          data: _body(baseUrl, companyDb, username, password));
    } on DioException catch (e) {
      throw mapDioError(e);
    }
  }

  /// PUT /api/sap-connection — tests, then saves. [password] null keeps the
  /// current one; so does [documentType] (see [SapDocumentType]).
  Future<SapConnection> update({
    required String baseUrl,
    required String companyDb,
    required String username,
    String? password,
    String? documentType,
  }) async {
    try {
      final resp = await _dio.put('/api/sap-connection', data: {
        ..._body(baseUrl, companyDb, username, password),
        'documentType': ?documentType,
      });
      return SapConnection.fromJson(
          Map<String, dynamic>.from(resp.data as Map));
    } on DioException catch (e) {
      throw mapDioError(e);
    }
  }

  Map<String, dynamic> _body(
          String baseUrl, String companyDb, String username, String? password) =>
      {
        'baseUrl': baseUrl,
        'companyDb': companyDb,
        'username': username,
        'password': ?password,
      };
}
