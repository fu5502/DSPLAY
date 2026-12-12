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
