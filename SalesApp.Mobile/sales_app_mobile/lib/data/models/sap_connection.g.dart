// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'sap_connection.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

SapConnection _$SapConnectionFromJson(Map<String, dynamic> json) =>
    SapConnection(
      baseUrl: json['baseUrl'] as String,
      companyDb: json['companyDb'] as String,
      username: json['username'] as String,
      hasPassword: json['hasPassword'] as bool,
      documentType: json['documentType'] as String? ?? 'Orders',
      updatedAt: json['updatedAt'] == null
          ? null
          : DateTime.parse(json['updatedAt'] as String),
      warning: json['warning'] as String?,
    );

Map<String, dynamic> _$SapConnectionToJson(SapConnection instance) =>
    <String, dynamic>{
      'baseUrl': instance.baseUrl,
      'companyDb': instance.companyDb,
      'username': instance.username,
      'hasPassword': instance.hasPassword,
      'documentType': instance.documentType,
      'updatedAt': instance.updatedAt?.toIso8601String(),
      'warning': instance.warning,
    };
