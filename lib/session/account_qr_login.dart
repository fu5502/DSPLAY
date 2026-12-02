import 'dart:convert';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

import '../library_cloud/cloud_api_client.dart';
import '../library_cloud/cloud_keyring.dart';
import 'app_session_models.dart';

/// Only the TV keeps the polling secret and its ephemeral private key.
class AccountQrLogin {
  AccountQrLogin._(this.api, this.id, this.pollSecret, this.expiresAt, this._pair, this._public);
  final CloudApiClient api;
  final String id, pollSecret, _public;
  final int expiresAt;
  final SimpleKeyPair _pair;

  String get code => Uri(
    scheme: 'ttplay',
    host: 'account-login',
    path: '/$id',
    fragment: base64UrlEncode(base64Decode(_public)),
  ).toString();

  static Future<AccountQrLogin> start(
    CloudApiClient api, {
    required String deviceName,
    required String platform,
  }) async {
    final pair = await X25519().newKeyPair();
    final pub = base64Encode((await pair.extractPublicKey()).bytes);
    final response = await api.postJson(
      '/api/v1/auth/qr',
      body: {'device_class': 'tv', 'device_name': deviceName, 'platform': platform, 'ephemeral_pubkey': pub},
    );
    return AccountQrLogin._(
      api,
      response['qr_id'] as String,
      response['poll_secret'] as String,
      response['expires_at'] as int,
      pair,
      pub,
    );
  }

  static Future<Uint8List> _wrappingKey(SimpleKeyPair pair, String peer, String id) async {
    final remote = SimplePublicKey(base64Decode(peer), type: KeyPairType.x25519);
    final secret = await X25519().sharedSecretKey(keyPair: pair, remotePublicKey: remote);
    final derived = await Hkdf(
      hmac: Hmac.sha256(),
      outputLength: 32,
    ).deriveKey(secretKey: secret, nonce: utf8.encode(id), info: utf8.encode('ttplay:account-qr:v1'));
    return Uint8List.fromList(await derived.extractBytes());
  }

  /// The phone checks the public key printed on the TV before showing the device prompt.
  static Future<AccountQrTarget> inspect(CloudApiClient api, String code) async {
    final uri = Uri.tryParse(code.trim());
    if (uri == null ||
        uri.scheme != 'ttplay' ||
        uri.host != 'account-login' ||
        uri.pathSegments.length != 1 ||
        !RegExp(r'^[0-9a-fA-F-]{36}$').hasMatch(uri.pathSegments.single) ||
        !uri.hasFragment) {
      throw const FormatException('请扫描电视登录页上的 TTPlay 二维码。');
    }
    final id = uri.pathSegments.single;
    final pub = base64Encode(base64Url.decode(uri.fragment));
    if (base64Decode(pub).length != 32) throw const FormatException('二维码无效。');
    final info = await api.getJson('/api/v1/auth/qr/$id');
    if (info['status'] != 'pending' || info['ephemeral_pubkey'] != pub || info['device_class'] != 'tv') {
      throw const FormatException('二维码已失效，请在电视上重新打开。');
    }
    return AccountQrTarget._(id, pub, info['device_name'] as String? ?? '电视', info['platform'] as String? ?? '');
  }

  Future<SelfHostedSession?> poll() async {
    final res = await api.postJson('/api/v1/auth/qr/$id/poll', body: {'poll_secret': pollSecret});
    if (res['status'] == 'pending') return null;
    if (res['status'] != 'confirmed') throw const FormatException('二维码已过期，请重新扫码。');
    final envelope = jsonDecode(res['encrypted_hk'] as String) as Map;
    final key = await _wrappingKey(_pair, envelope['pub'] as String, id);
    final info = await CloudKeyring.decryptCredentialJson(
      masterKey: key,
      ciphertextB64: envelope['body'] as String,
      aad: 'account-qr:$id',
    );
    if (res['account_id'] is! String ||
        (res['account_id'] as String).isEmpty ||
        info['account_id'] != res['account_id'] ||
        base64Decode(info['key'] as String).length != 32) {
      throw const FormatException('账号授权信息不一致，请重新扫码。');
    }
    return SelfHostedSession(
      serverUrl: api.baseUrl,
      username: info['username'] as String,
      nickname: res['account']?['nickname'] as String?,
      avatar: res['account']?['avatar'] as String?,
      accessToken: res['access_token'] as String,
      tokenId: res['token_id'] as String?,
      expiresAt: res['expires_at'] as int,
      accountId: res['account_id'] as String,
      deviceId: res['device_id'] as String,
      deviceClass: 'tv',
      masterKeyB64: info['key'] as String,
      keyEpoch: info['epoch'] as int,
    );
  }
}

class AccountQrTarget {
  AccountQrTarget._(this.id, this._public, this.deviceName, this.platform);
  final String id, _public, deviceName, platform;
  Future<void> confirm(CloudApiClient api, SelfHostedSession account) async {
    if (account.accountId?.isNotEmpty != true || account.masterKeyB64 == null) throw StateError('请先在手机上重新登录以解锁片库。');
    final pair = await X25519().newKeyPair();
    final key = await AccountQrLogin._wrappingKey(pair, _public, id);
    final body = await CloudKeyring.encryptCredentialJson(
      masterKey: key,
      aad: 'account-qr:$id',
      payload: {
        'account_id': account.accountId,
        'key': account.masterKeyB64,
        'epoch': account.keyEpoch,
        'username': account.username,
      },
    );
    await api.postJson(
      '/api/v1/auth/qr/$id/confirm',
      body: {
        'encrypted_hk': jsonEncode({'pub': base64Encode((await pair.extractPublicKey()).bytes), 'body': body}),
      },
    );
  }
}
