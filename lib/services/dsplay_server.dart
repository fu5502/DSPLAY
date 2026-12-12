/// Account, media library, metadata and image proxy service.
///
/// Official DSplay builds talk to the project server at play.cfanok.com. A
/// self-hosted `media_library` server can be substituted at build time with
/// `--dart-define=DSPLAY_SERVER_BASE_URL=https://sync.example.com`.
const String dsplayOfficialBaseUrl = String.fromEnvironment(
  'DSPLAY_SERVER_BASE_URL',
  defaultValue: 'https://play.cfanok.com',
);

/// Base URL of the optional relay server: the tracker OAuth proxy (`/auth`), log
/// uploads (`/logs`) and Discord posters (`/posters`). Configured at build time
/// via `--dart-define=DSPLAY_RELAY_BASE_URL=...`.
const String dsplayServerBaseUrl = String.fromEnvironment('DSPLAY_RELAY_BASE_URL');

/// Rewrites persisted URLs that point at the retired `sync.cfanok.com` host to
/// [dsplayOfficialBaseUrl]. Sessions, scraper settings and other stored values
/// from 2.27.10 and earlier still carry the old host, which no longer resolves
/// to the account service after 2.27.11 merged it into the official site.
/// Self-hosted servers are returned unchanged.
String migrateOfficialServerUrl(String url) {
  final trimmed = url.trim();
  if (trimmed.isEmpty) return url;
  final uri = Uri.tryParse(trimmed);
  if (uri == null || !uri.hasScheme || uri.host.toLowerCase() != 'sync.cfanok.com') return url;
  return dsplayOfficialBaseUrl;
}
