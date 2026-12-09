import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sales_app_mobile/blocs/sap_connection/sap_connection_bloc.dart';
import 'package:sales_app_mobile/data/models/sap_connection.dart';
import 'package:sales_app_mobile/data/network/api_error.dart';
import 'package:sales_app_mobile/data/repositories/sap_connection_repository.dart';

const _current = SapConnection(
  baseUrl: 'https://sap:50000/b1s/v1',
  companyDb: 'SBO_TEST',
  username: 'manager',
  hasPassword: true,
);

class _FakeRepo extends SapConnectionRepository {
  final String? testError;
  String? savedPassword = 'not-called';
  String? savedDocumentType = 'not-called';
  _FakeRepo({this.testError}) : super(dio: Dio());

  @override
  Future<SapConnection> get() async => _current;

  @override
  Future<void> test({
    required String baseUrl,
    required String companyDb,
    required String username,
    String? password,
  }) async {
    if (testError != null) throw ApiException(testError!);
  }

  @override
  Future<SapConnection> update({
    required String baseUrl,
    required String companyDb,
    required String username,
    String? password,
    String? documentType,
  }) async {
    savedPassword = password;
    savedDocumentType = documentType;
    return SapConnection(
      baseUrl: baseUrl,
      companyDb: companyDb,
      username: username,
      hasPassword: true,
      documentType: documentType ?? SapDocumentType.orders,
    );
  }
}

const _values = SapConnectionValues(
  baseUrl: 'https://other:50000/b1s/v1',
  companyDb: 'SBO_PROD',
  username: 'manager',
);

void main() {
  test('loads the current connection', () async {
    final bloc = SapConnectionBloc(_FakeRepo())
      ..add(const SapConnectionStarted());
    await bloc.stream
        .firstWhere((s) => s.loadStatus == SapConnectionLoadStatus.loaded);
    expect(bloc.state.connection, _current);
    await bloc.close();
  });

  test('a failed test surfaces SAP\'s message', () async {
    final bloc = SapConnectionBloc(_FakeRepo(testError: 'Login failed (206)'))
      ..add(const SapConnectionTestRequested(_values));
    await bloc.stream.firstWhere(
        (s) => s.actionStatus == SapConnectionActionStatus.failure);
    expect(bloc.state.message, 'Login failed (206)');
    await bloc.close();
  });

  test('save keeps the password when left blank and updates the state',
      () async {
    final repo = _FakeRepo();
    final bloc = SapConnectionBloc(repo)
      ..add(const SapConnectionSaveRequested(_values));
    await bloc.stream
        .firstWhere((s) => s.actionStatus == SapConnectionActionStatus.saved);
    expect(repo.savedPassword, isNull);
    expect(bloc.state.connection?.companyDb, 'SBO_PROD');
    await bloc.close();
  });

  test('save sends the chosen document type', () async {
    final repo = _FakeRepo();
    final bloc = SapConnectionBloc(repo)
      ..add(const SapConnectionSaveRequested(SapConnectionValues(
        baseUrl: 'https://other:50000/b1s/v1',
        companyDb: 'SBO_PROD',
        username: 'manager',
        documentType: SapDocumentType.quotations,
      )));
    await bloc.stream
        .firstWhere((s) => s.actionStatus == SapConnectionActionStatus.saved);
    expect(repo.savedDocumentType, SapDocumentType.quotations);
    expect(bloc.state.connection?.documentType, SapDocumentType.quotations);
    await bloc.close();
  });
}
