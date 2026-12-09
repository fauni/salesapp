import 'package:equatable/equatable.dart';
import 'package:json_annotation/json_annotation.dart';

part 'sap_connection.g.dart';

/// The global SAP Service Layer connection (backend `SapConnectionDto`,
/// admin-only): URL, company database and technical account. The password
/// is never returned — only whether one is set.
@JsonSerializable()
class SapConnection extends Equatable {
  final String baseUrl;
  final String companyDb;
  final String username;
  final bool hasPassword;

  /// SAP document the app creates and lists — [SapDocumentType.orders]
  /// ("Orders", Orden de venta) or [SapDocumentType.quotations] ("Quotations",
  /// Oferta de venta). Global for every user.
  @JsonKey(defaultValue: SapDocumentType.orders)
  final String documentType;

  final DateTime? updatedAt;

  /// Set by the backend when the stored credentials can't be decrypted — the
  /// admin must type user and password again.
  final String? warning;

  const SapConnection({
    required this.baseUrl,
    required this.companyDb,
    required this.username,
    required this.hasPassword,
    this.documentType = SapDocumentType.orders,
    this.updatedAt,
    this.warning,
  });

  factory SapConnection.fromJson(Map<String, dynamic> json) =>
      _$SapConnectionFromJson(json);
  Map<String, dynamic> toJson() => _$SapConnectionToJson(this);

  @override
  List<Object?> get props => [
        baseUrl,
        companyDb,
        username,
        hasPassword,
        documentType,
        updatedAt,
        warning,
      ];
}

/// Values of the backend's `Sales:DocumentType` parameter.
abstract final class SapDocumentType {
  static const orders = 'Orders';
  static const quotations = 'Quotations';

  static String label(String type) =>
      type == quotations ? 'Oferta de venta' : 'Orden de venta';
}
