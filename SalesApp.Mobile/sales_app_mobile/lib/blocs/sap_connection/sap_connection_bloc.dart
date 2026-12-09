import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../data/models/sap_connection.dart';
import '../../data/network/api_error.dart';
import '../../data/repositories/sap_connection_repository.dart';

part 'sap_connection_event.dart';
part 'sap_connection_state.dart';

/// Admin "Conexión SAP" screen: loads the current Service Layer connection,
/// tests new values (real SAP login, nothing saved) and saves them.
class SapConnectionBloc extends Bloc<SapConnectionEvent, SapConnectionState> {
  final SapConnectionRepository _repository;

  SapConnectionBloc(this._repository) : super(const SapConnectionState()) {
    on<SapConnectionStarted>(_onStarted);
    on<SapConnectionTestRequested>(_onTest);
    on<SapConnectionSaveRequested>(_onSave);
  }

  Future<void> _onStarted(
    SapConnectionStarted event,
    Emitter<SapConnectionState> emit,
  ) async {
    emit(state.copyWith(loadStatus: SapConnectionLoadStatus.loading));
    try {
      final connection = await _repository.get();
      emit(state.copyWith(
        loadStatus: SapConnectionLoadStatus.loaded,
        connection: connection,
      ));
    } on ApiException catch (e) {
      emit(state.copyWith(
        loadStatus: SapConnectionLoadStatus.failure,
        message: e.message,
      ));
    }
  }

  Future<void> _onTest(
    SapConnectionTestRequested event,
    Emitter<SapConnectionState> emit,
  ) async {
    if (state.isBusy) return;
    emit(state.copyWith(actionStatus: SapConnectionActionStatus.testing));
    try {
      final v = event.values;
      await _repository.test(
        baseUrl: v.baseUrl,
        companyDb: v.companyDb,
        username: v.username,
        password: v.password,
      );
      emit(state.copyWith(actionStatus: SapConnectionActionStatus.tested));
    } on ApiException catch (e) {
      emit(state.copyWith(
        actionStatus: SapConnectionActionStatus.failure,
        message: e.message,
      ));
    }
  }

  Future<void> _onSave(
    SapConnectionSaveRequested event,
    Emitter<SapConnectionState> emit,
  ) async {
    if (state.isBusy) return;
    emit(state.copyWith(actionStatus: SapConnectionActionStatus.saving));
    try {
      final v = event.values;
      final saved = await _repository.update(
        baseUrl: v.baseUrl,
        companyDb: v.companyDb,
        username: v.username,
        password: v.password,
        documentType: v.documentType,
      );
      emit(state.copyWith(
        actionStatus: SapConnectionActionStatus.saved,
        connection: saved,
      ));
    } on ApiException catch (e) {
      emit(state.copyWith(
        actionStatus: SapConnectionActionStatus.failure,
        message: e.message,
      ));
    }
  }
}
