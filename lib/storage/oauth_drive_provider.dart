/// IDs are persisted in mount configuration and used by the backend OAuth routes.
enum OAuthDriveProvider {
  pan115('115', '115 网盘'),
  pan123('123', '123 云盘'),
  oneDrivePersonal('onedrive-personal', 'OneDrive（个人）'),
  aliyun('aliyun', '阿里云盘'),
  baidu('baidu', '百度网盘'),
  pan189('189', '天翼云盘'),
  guangyapan('guangyapan', '光鸭云盘'),
  pan139('139', '中国移动云盘'),
  quarkFn('quark-fn', '夸克 · 飞牛 FN');

  const OAuthDriveProvider(this.id, this.label);
  final String id;
  final String label;

  bool get isDesktopOnlyMount => this == OAuthDriveProvider.pan189;

  bool get usesDirectWebViewAuth => this == OAuthDriveProvider.guangyapan || this == OAuthDriveProvider.pan139;

  bool get usesQrLoginAuth => this == OAuthDriveProvider.pan189;

  static OAuthDriveProvider? fromId(String? id) {
    for (final provider in values) {
      if (provider.id == id) return provider;
    }
    return null;
  }
}
