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

/// The account service was first reachable at `sync.cfanok.com`. Sync scopes
/// and record identity keys were derived from that URL, so official sessions
/// must keep using it as their namespace even after the service moved to
/// [dsplayOfficialBaseUrl]; otherwise every existing record would be filed
/// under a new key and fail to decrypt.
const String legacyOfficialScopeServer = 'https://sync.cfanok.com';

/// Hosts that have served the project's own account service. Scope pinning
/// applies only to these; a build-time `DSPLAY_SERVER_BASE_URL` override keeps
/// its own namespace.
const Set<String> officialServerHosts = {'play.cfanok.com', 'sync.cfanok.com'};

/// Whether [url] points at the project's own account service. Self-hosted
/// servers (including override builds) always return false.
bool isOfficialServerUrl(String url) {
  final uri = Uri.tryParse(url.trim());
  if (uri == null || !uri.hasScheme) return false;
  return officialServerHosts.contains(uri.host.toLowerCase());
}
