part of 'sap_connection_bloc.dart';

enum SapConnectionLoadStatus { loading, loaded, failure }

enum SapConnectionActionStatus { idle, testing, tested, saving, saved, failure }

class SapConnectionState extends Equatable {
  final SapConnectionLoadStatus loadStatus;
  final SapConnectionActionStatus actionStatus;
  final SapConnection? connection;

  /// Error from the last load/test/save (SAP's own message when it's a login
  /// failure).
  final String? message;

  const SapConnectionState({
    this.loadStatus = SapConnectionLoadStatus.loading,
    this.actionStatus = SapConnectionActionStatus.idle,
    this.connection,
    this.message,
  });

  bool get isBusy =>
      actionStatus == SapConnectionActionStatus.testing ||
      actionStatus == SapConnectionActionStatus.saving;

  SapConnectionState copyWith({
    SapConnectionLoadStatus? loadStatus,
    SapConnectionActionStatus? actionStatus,
    SapConnection? connection,
    String? message,
  }) {
    return SapConnectionState(
      loadStatus: loadStatus ?? this.loadStatus,
      actionStatus: actionStatus ?? this.actionStatus,
      connection: connection ?? this.connection,
      message: message,
    );
  }

  @override
  List<Object?> get props => [loadStatus, actionStatus, connection, message];
}
