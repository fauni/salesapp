part of 'sap_connection_bloc.dart';

/// Values typed in the form. [password] / [documentType] null keep the
/// current ones.
class SapConnectionValues extends Equatable {
  final String baseUrl;
  final String companyDb;
  final String username;
  final String? password;
  final String? documentType;

  const SapConnectionValues({
    required this.baseUrl,
    required this.companyDb,
    required this.username,
    this.password,
    this.documentType,
  });

  @override
  List<Object?> get props =>
      [baseUrl, companyDb, username, password, documentType];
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
