import 'dart:convert';

import 'package:clock/clock.dart';

/// Serialized OAuth credentials stored inside `StorageMount.secrets[MountKeys.secretOAuthGrant]`
/// and synced end-to-end encrypted via `MemberLibrarySync`.
class OAuthDriveGrant {
  const OAuthDriveGrant({
    required this.provider,
    required this.subject,
    required this.label,
    required this.accessToken,
    required this.refreshToken,
    this.expiresAt = 0,
    this.issuedAt = 0,
    this.space = '',
    this.fnClientId = '',
    this.fnSignKey = '',
    this.fnApp = '',
    this.tokenSource = '',
    this.oplistDriver = '',
    this.oplistOrigin = '',
  });

  static const String defaultFnApp = 'com.trim.cloudstorage';
  static const String tokenSourceOplist = 'oplist';
  static const String defaultOplistOrigin = 'https://api.oplist.org';
  static const int defaultRefreshLeewaySeconds = 45;
  static const int proactiveRefreshWindowSeconds = 24 * 3600;
  static const int _shortTokenMaxLeewaySeconds = 10 * 60;
  static const int _freshIssueCooldownSeconds = 5 * 60;
  static const int _legacyMultiDayMinRemainingSeconds = 3 * 3600;

  final String provider;
  final String subject;
  final String label;
  final String accessToken;
  final String refreshToken;
  final int expiresAt;
  final int issuedAt;
  final String space;
  final String fnClientId;
  final String fnSignKey;
  final String fnApp;
  final String tokenSource;
  final String oplistDriver;
  final String oplistOrigin;

  String get effectiveFnApp => fnApp.trim().isNotEmpty ? fnApp.trim() : defaultFnApp;

  bool get usesOplistRefresh => tokenSource == tokenSourceOplist;

  String get effectiveOplistOrigin {
    final trimmed = oplistOrigin.trim().replaceFirst(RegExp(r'/+$'), '');
    return trimmed.isNotEmpty ? trimmed : defaultOplistOrigin;
  }

  bool isExpiringSoon({int? leewaySeconds, DateTime? now}) {
    if (expiresAt <= 0) return false;
    final unixNow = (now ?? clock.now()).millisecondsSinceEpoch ~/ 1000;
    if (leewaySeconds != null) {
      return expiresAt <= unixNow + leewaySeconds;
    }
    if (issuedAt > 0 &&
        unixNow >= issuedAt &&
        unixNow - issuedAt < _freshIssueCooldownSeconds &&
        expiresAt > unixNow + defaultRefreshLeewaySeconds) {
      return false;
    }
    if (issuedAt > 0 && expiresAt > issuedAt) {
      final lifetime = expiresAt - issuedAt;
      final int effectiveLeeway;
      if (lifetime >= 48 * 3600) {
        effectiveLeeway = proactiveRefreshWindowSeconds;
      } else if (lifetime > 6 * 3600) {
        effectiveLeeway = lifetime ~/ 3;
      } else {
        effectiveLeeway = (lifetime ~/ 4).clamp(defaultRefreshLeewaySeconds, _shortTokenMaxLeewaySeconds);
      }
      return expiresAt <= unixNow + effectiveLeeway;
    }
    final remaining = expiresAt - unixNow;
    if (remaining <= _shortTokenMaxLeewaySeconds) return true;
    if (remaining > _legacyMultiDayMinRemainingSeconds && remaining <= proactiveRefreshWindowSeconds) {
      return true;
    }
    return false;
  }

  bool isExpired({DateTime? now}) {
    if (expiresAt <= 0) return false;
    final unixNow = (now ?? clock.now()).millisecondsSinceEpoch ~/ 1000;
    return expiresAt <= unixNow;
  }

  static int _parseInt(Object? raw) => switch (raw) {
    final int v => v,
    final num v => v.toInt(),
    final String v => int.tryParse(v) ?? 0,
    _ => 0,
  };

  static OAuthDriveGrant fromJson(Map<String, dynamic> json) {
    return OAuthDriveGrant(
      provider: (json['provider'] as String? ?? '').trim(),
      subject: (json['subject'] as String? ?? json['account'] as String? ?? '').trim(),
      label: (json['label'] as String? ?? '').trim(),
      accessToken: (json['access_token'] as String? ?? '').trim(),
      refreshToken: (json['refresh_token'] as String? ?? '').trim(),
      expiresAt: _parseInt(json['expires_at']),
      issuedAt: _parseInt(json['issued_at']),
      space: (json['space'] as String? ?? '').trim(),
      fnClientId: (json['fn_client_id'] as String? ?? '').trim(),
      fnSignKey: (json['fn_sign_key'] as String? ?? '').trim(),
      fnApp: (json['fn_app'] as String? ?? '').trim(),
      tokenSource: (json['token_source'] as String? ?? '').trim(),
      oplistDriver: (json['oplist_driver'] as String? ?? '').trim(),
      oplistOrigin: (json['oplist_origin'] as String? ?? '').trim(),
    );
  }

  static OAuthDriveGrant? tryParseJson(String? raw) {
    final trimmed = raw?.trim();
    if (trimmed == null || trimmed.isEmpty) return null;
    try {
      final decoded = jsonDecode(trimmed);
      if (decoded is! Map) return null;
      final grant = fromJson(decoded.cast<String, dynamic>());
      if (grant.provider.isEmpty || grant.accessToken.isEmpty) return null;
      return grant;
    } catch (_) {
      return null;
    }
  }

  Map<String, dynamic> toJson() => {
    'provider': provider,
    'subject': subject,
    'label': label,
    'access_token': accessToken,
    'refresh_token': refreshToken,
    'expires_at': expiresAt,
    if (issuedAt > 0) 'issued_at': issuedAt,
    if (space.isNotEmpty) 'space': space,
    if (fnClientId.isNotEmpty) 'fn_client_id': fnClientId,
    if (fnSignKey.isNotEmpty) 'fn_sign_key': fnSignKey,
    if (fnApp.isNotEmpty) 'fn_app': fnApp,
    if (tokenSource.isNotEmpty) 'token_source': tokenSource,
    if (oplistDriver.isNotEmpty) 'oplist_driver': oplistDriver,
    if (oplistOrigin.isNotEmpty) 'oplist_origin': oplistOrigin,
  };

  String toJsonString() => jsonEncode(toJson());

  OAuthDriveGrant copyWith({
    String? provider,
    String? subject,
    String? label,
    String? accessToken,
    String? refreshToken,
    int? expiresAt,
    int? issuedAt,
    String? space,
    String? fnClientId,
    String? fnSignKey,
    String? fnApp,
    String? tokenSource,
    String? oplistDriver,
    String? oplistOrigin,
  }) => OAuthDriveGrant(
    provider: provider ?? this.provider,
    subject: subject ?? this.subject,
    label: label ?? this.label,
    accessToken: accessToken ?? this.accessToken,
    refreshToken: refreshToken ?? this.refreshToken,
    expiresAt: expiresAt ?? this.expiresAt,
    issuedAt: issuedAt ?? this.issuedAt,
    space: space ?? this.space,
    fnClientId: fnClientId ?? this.fnClientId,
    fnSignKey: fnSignKey ?? this.fnSignKey,
    fnApp: fnApp ?? this.fnApp,
    tokenSource: tokenSource ?? this.tokenSource,
    oplistDriver: oplistDriver ?? this.oplistDriver,
    oplistOrigin: oplistOrigin ?? this.oplistOrigin,
  );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is OAuthDriveGrant &&
          provider == other.provider &&
          subject == other.subject &&
          label == other.label &&
          accessToken == other.accessToken &&
          refreshToken == other.refreshToken &&
          expiresAt == other.expiresAt &&
          issuedAt == other.issuedAt &&
          space == other.space &&
          fnClientId == other.fnClientId &&
          fnSignKey == other.fnSignKey &&
          fnApp == other.fnApp &&
          tokenSource == other.tokenSource &&
          oplistDriver == other.oplistDriver &&
          oplistOrigin == other.oplistOrigin;

  @override
  int get hashCode => Object.hash(
    provider,
    subject,
    label,
    accessToken,
    refreshToken,
    expiresAt,
    issuedAt,
    space,
    fnClientId,
    fnSignKey,
    fnApp,
    tokenSource,
    oplistDriver,
    oplistOrigin,
  );
}
