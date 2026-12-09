/// Official account, media library and public metadata service.
const String dsplayOfficialBaseUrl = 'https://play.ttai.net';

/// Base URL of the optional relay server: the tracker OAuth proxy (`/auth`), log
/// uploads (`/logs`) and Discord posters (`/posters`). Configured at build time
/// via `--dart-define=DSPLAY_RELAY_BASE_URL=...`.
const String dsplayServerBaseUrl = String.fromEnvironment('DSPLAY_RELAY_BASE_URL');
