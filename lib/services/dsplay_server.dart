/// Account, media library, metadata and image proxy service.
///
/// Personal builds point it at a self-hosted `media_library` server with
/// `--dart-define=DSPLAY_SERVER_BASE_URL=https://sync.example.com`. Official
/// release builds leave the define empty and keep the default.
const String dsplayOfficialBaseUrl = String.fromEnvironment(
  'DSPLAY_SERVER_BASE_URL',
  defaultValue: 'https://play.ttai.net',
);
/// Base URL of the optional relay server: the tracker OAuth proxy (`/auth`), log
/// uploads (`/logs`) and Discord posters (`/posters`). Configured at build time
/// via `--dart-define=DSPLAY_RELAY_BASE_URL=...`.
const String dsplayServerBaseUrl = String.fromEnvironment('DSPLAY_RELAY_BASE_URL');
