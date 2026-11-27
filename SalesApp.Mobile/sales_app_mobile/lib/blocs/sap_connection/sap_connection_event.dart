part of 'sap_connection_bloc.dart';

/// Values typed in the form. [password] null keeps the current one.
class SapConnectionValues extends Equatable {
  final String baseUrl;
  final String companyDb;
  final String username;
  final String? password;

  const SapConnectionValues({
    required this.baseUrl,
    required this.companyDb,
    required this.username,
    this.password,
  });

  @override
  List<Object?> get props => [baseUrl, companyDb, username, password];
}

sealed class SapConnectionEvent extends Equatable {
  const SapConnectionEvent();
  @override
  List<Object?> get props => [];
}

class SapConnectionStarted extends SapConnectionEvent {
  const SapConnectionStarted();
}

/// "Probar conexión": real SAP login with [values], nothing saved.
class SapConnectionTestRequested extends SapConnectionEvent {
  final SapConnectionValues values;
  const SapConnectionTestRequested(this.values);
  @override
  List<Object?> get props => [values];
}

/// "Guardar": the backend tests [values] first and only saves if they work.
class SapConnectionSaveRequested extends SapConnectionEvent {
  final SapConnectionValues values;
  const SapConnectionSaveRequested(this.values);
  @override
  List<Object?> get props => [values];
}
