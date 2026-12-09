import 'package:dart_smb2/dart_smb2.dart';

/// Lists the folder shares a server publishes, so a mount can point at a real
/// share instead of a typed guess. A wrong name fails the tree connect with
/// `STATUS_BAD_NETWORK_NAME`, which is indistinguishable from a permission
/// problem in the driver's error text.
class SmbShareBrowser {
  const SmbShareBrowser._();

  /// Lists the shares of [host] using the mount's credentials.
  ///
  /// Returns disk-tree shares only (no printers, devices or `IPC$`), hidden
  /// shares last, sorted by name.
  static Future<List<String>> list({
    required String host,
    String? user,
    String? password,
    String? domain,
    Duration timeout = const Duration(seconds: 8),
  }) async {
    final shares = await Smb2Pool.listSharesOn(
      host: host,
      user: user,
      password: password,
      domain: domain,
      timeout: timeout,
    );
    return mountableNames(shares);
  }

  /// The names a mount can be pointed at, for tests and for callers that
  /// already hold the server's reply.
  static List<String> mountableNames(List<Smb2ShareInfo> shares) {
    final disk = shares.where((share) => share.isDisk).toList()
      ..sort((a, b) {
        final byHidden = (a.isHidden ? 1 : 0).compareTo(b.isHidden ? 1 : 0);
        return byHidden != 0 ? byHidden : a.name.toLowerCase().compareTo(b.name.toLowerCase());
      });
    return [for (final share in disk) share.name];
  }
}
