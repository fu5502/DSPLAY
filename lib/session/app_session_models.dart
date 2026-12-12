import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../services/dsplay_server.dart';

enum AppLoginMode {
  offline,
  selfHosted;

  static AppLoginMode? fromStorage(String? value) => switch (value) {
    'offline' => AppLoginMode.offline,
    'self_hosted' => AppLoginMode.selfHosted,
    _ => null,
  };

  String get storageValue => switch (this) {
    AppLoginMode.offline => 'offline',
    AppLoginMode.selfHosted => 'self_hosted',
  };
}

class SelfHostedServerBootstrap {
  const SelfHostedServerBootstrap({
    required this.serverUrl,
    required this.initialized,
    required this.serverName,
    required this.accentTheme,
    required this.version,
    this.protocolVersion = 0,
    this.minProtocolVersion = 0,
    this.registrationMode = 'closed',
    this.emailEnabled = false,
  });

  final String serverUrl;
  final bool initialized;
  final String serverName;
  final String accentTheme;
  final String version;
  final int protocolVersion;
  final int minProtocolVersion;
  final String registrationMode; // open | invite | closed
  final bool emailEnabled;

  bool get isMediaLibraryV1 => protocolVersion >= 1;
  bool get allowsRegistration => registrationMode == 'open' || registrationMode == 'invite';
  bool get requiresInviteCode => registrationMode == 'invite';
}

class SelfHostedSession {
  SelfHostedSession({
    required String serverUrl,
    required this.username,
    required this.accessToken,
    this.nickname,
    this.avatar,
    this.tokenId,
    this.serverName,
    this.accentTheme,
    this.expiresAt,
    this.accountId,
    this.deviceId,
    this.deviceClass,
    this.masterKeyB64,
    this.keyEpoch = 1,
  }) : serverUrl = normalizeServerUrl(serverUrl);

  final String serverUrl;
  final String username;
  final String accessToken;
  final String? nickname;
  final String? avatar;
  final String? tokenId;
  final String? serverName;
  final String? accentTheme;
  final int? expiresAt;
  final String? accountId;
  final String? deviceId;
  final String? deviceClass;
  final String? masterKeyB64;
  final int keyEpoch;

  /// Stable namespace for this account's synced data. The official service is
  /// addressed by its original `sync.cfanok.com` name on purpose: scopes were
  /// bound into record identity keys and AAD before the service moved to the
  /// official site, so hashing the current URL would orphan every record.
  String get scopeServerKey => isOfficialServerUrl(serverUrl) ? legacyOfficialScopeServer : serverUrl;

  String get scopeKey => sha256.convert(utf8.encode(jsonEncode([scopeServerKey, accountId ?? username]))).toString();

  static String normalizeServerUrl(String raw) {
    var url = raw.trim();
    if (url.isNotEmpty && !url.startsWith('http://') && !url.startsWith('https://')) {
      url = 'http://$url';
    }
    while (url.endsWith('/')) {
      url = url.substring(0, url.length - 1);
    }
    return migrateOfficialServerUrl(url);
  }

  Map<String, dynamic> toJson() => {
    'server_url': serverUrl,
    'username': username,
    if (nickname != null) 'nickname': nickname,
    if (avatar != null) 'avatar': avatar,
    'access_token': accessToken,
    if (tokenId != null) 'token_id': tokenId,
    if (serverName != null) 'server_name': serverName,
    if (accentTheme != null) 'accent_theme': accentTheme,
    if (expiresAt != null) 'expires_at': expiresAt,
    if (accountId != null) 'account_id': accountId,
    if (deviceId != null) 'device_id': deviceId,
    if (deviceClass != null) 'device_class': deviceClass,
    if (masterKeyB64 != null) 'master_key_b64': masterKeyB64,
    'key_epoch': keyEpoch,
  };

  factory SelfHostedSession.fromJson(Map<String, dynamic> json) => SelfHostedSession(
    serverUrl: json['server_url'] as String? ?? '',
    username: json['username'] as String? ?? '',
    nickname: json['nickname'] as String?,
    avatar: json['avatar'] as String?,
    accessToken: json['access_token'] as String? ?? '',
    tokenId: json['token_id'] as String?,
    serverName: json['server_name'] as String?,
    accentTheme: json['accent_theme'] as String?,
    expiresAt: (json['expires_at'] as num?)?.toInt(),
    accountId: json['account_id'] as String?,
    deviceId: json['device_id'] as String?,
    deviceClass: json['device_class'] as String?,
    masterKeyB64: json['master_key_b64'] as String?,
    keyEpoch: (json['key_epoch'] as num?)?.toInt() ?? 1,
  );
}

enum SelfHostedAuthErrorKind {
  invalidUrl,
  invalidCredentials,
  uninitializedServer,
  network,
  serverError,
  registrationClosed,
  invalidInvite,
  accountExists,
}

class SelfHostedAuthException implements Exception {
  const SelfHostedAuthException(this.kind, this.message, {this.statusCode});

  final SelfHostedAuthErrorKind kind;
  final String message;
  final int? statusCode;

  @override
  String toString() => 'SelfHostedAuthException($kind, $statusCode): $message';
}
