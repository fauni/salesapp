import 'package:dio/dio.dart';

import '../models/managed_warehouse.dart';
import '../models/warehouse.dart';
import '../network/api_error.dart';

/// The global allowed-warehouses list (`/api/warehouses`). [listAllowed] is
/// open to every user (new-order flow); [list] and [saveAllowed] are
/// admin-only management — they 403 for non-Administrator callers (the
/// backend enforces this, the UI just hides the entry point, see app_drawer.dart).
class WarehouseRepository {
  final Dio _dio;

  WarehouseRepository({required Dio dio}) : _dio = dio;

  /// GET /api/warehouses/allowed — allowed AND active warehouses, the
  /// choices for a new order.
  Future<List<Warehouse>> listAllowed() async {
    try {
      final resp = await _dio.get('/api/warehouses/allowed');
      return (resp.data as List<dynamic>)
          .map((e) => Warehouse.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
    } on DioException catch (e) {
      throw mapDioError(e);
    }
  }

  /// GET /api/warehouses — every SAP warehouse with its `allowed` flag.
  Future<List<ManagedWarehouse>> list() async {
    try {
      final resp = await _dio.get('/api/warehouses');
      return _parse(resp.data);
    } on DioException catch (e) {
      throw mapDioError(e);
    }
  }

  /// PUT /api/warehouses/allowed — replaces the whole allowed list.
  Future<List<ManagedWarehouse>> saveAllowed(Iterable<String> codes) async {
    try {
      final resp = await _dio.put('/api/warehouses/allowed',
          data: {'codes': codes.toList()});
      return _parse(resp.data);
    } on DioException catch (e) {
      throw mapDioError(e);
    }
  }

  List<ManagedWarehouse> _parse(dynamic data) => (data as List<dynamic>)
      .map((e) => ManagedWarehouse.fromJson(Map<String, dynamic>.from(e as Map)))
      .toList();
}
