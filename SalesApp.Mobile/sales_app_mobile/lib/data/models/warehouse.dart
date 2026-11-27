import 'package:equatable/equatable.dart';
import 'package:json_annotation/json_annotation.dart';

part 'warehouse.g.dart';

/// An allowed (and active) SAP warehouse a rep can pick for an order —
/// backend `GET /api/warehouses/allowed`. One warehouse per order, chosen
/// right after the customer; the catalog then lists items with stock in it.
@JsonSerializable()
class Warehouse extends Equatable {
  final String code;
  final String name;

  const Warehouse({required this.code, required this.name});

  /// Name, unless it's just the code repeated (no name in SAP).
  bool get hasName => name.trim().isNotEmpty && name != code;

  String get displayName => hasName ? name : code;

  factory Warehouse.fromJson(Map<String, dynamic> json) =>
      _$WarehouseFromJson(json);
  Map<String, dynamic> toJson() => _$WarehouseToJson(this);

  @override
  List<Object?> get props => [code, name];
}
