use serde::{Deserialize, Serialize};
use std::cmp::Ordering;
use std::ffi::OsString;
use std::fs::{self, File};
use std::io::Write;
use std::path::{Path, PathBuf};
use std::thread;
use std::time::Duration;

pub const MANIFEST_FILE_NAME: &str = "current.json";
pub const CORE_EXE_NAME: &str = "dsplay.exe";
pub const FIXED_APP_DIR_NAME: &str = "app";
pub const MAX_PENDING_ATTEMPTS: u32 = 2;
pub const WAIT_PID_ARG_PREFIX: &str = "--dsplay-wait-pid=";

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct LauncherManifest {
    #[serde(default = "default_schema_version")]
    pub schema_version: u32,
    #[serde(default)]
    pub active: Option<String>,
    #[serde(default)]
    pub app_version: Option<String>,
    #[serde(default)]
    pub pending: Option<String>,
    #[serde(default)]
    pub previous: Option<String>,
    #[serde(default)]
    pub pending_attempts: u32,
    #[serde(default)]
    pub last_failed_version: Option<String>,
}

fn default_schema_version() -> u32 {
    1
}

impl Default for LauncherManifest {
    fn default() -> Self {
        Self {
            schema_version: 1,
            active: None,
            app_version: None,
            pending: None,
            previous: None,
            pending_attempts: 0,
            last_failed_version: None,
        }
    }
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct LaunchDecision {
    pub target_version: String,
    pub target_dir: PathBuf,
    pub target_exe: PathBuf,
    pub is_pending: bool,
    pub swap_deferred_reason: Option<&'static str>,
    pub updated_manifest: Option<LauncherManifest>,
}

pub fn is_valid_version_token(version: &str) -> bool {
    if version.is_empty() || version.contains("..") {
        return false;
    }
    version
        .bytes()
        .all(|b| b.is_ascii_alphanumeric() || matches!(b, b'.' | b'_' | b'+' | b'-'))
}

pub fn compare_semver(a: &str, b: &str) -> Ordering {
    let parse_parts = |v: &str| -> Vec<u64> {
        let trimmed = v.trim_start_matches('v');
        trimmed
            .split('.')
            .map(|part| {
                let num_part = part.split('+').next().unwrap_or("");
                let num_part = num_part.split('-').next().unwrap_or("");
                num_part.parse::<u64>().unwrap_or(0)
            })
            .collect()
    };

    let a_parts = parse_parts(a);
    let b_parts = parse_parts(b);
    let max_len = a_parts.len().max(b_parts.len());
    for i in 0..max_len {
        let ap = *a_parts.get(i).unwrap_or(&0);
        let bp = *b_parts.get(i).unwrap_or(&0);
        match ap.cmp(&bp) {
            Ordering::Equal => continue,
            non_eq => return non_eq,
        }
    }
    Ordering::Equal
}

pub fn read_manifest(install_root: &Path) -> Result<LauncherManifest, String> {
    let path = install_root.join(MANIFEST_FILE_NAME);
    let raw =
        fs::read_to_string(&path).map_err(|e| format!("Failed to read {}: {e}", path.display()))?;
    serde_json::from_str::<LauncherManifest>(&raw)
        .map_err(|e| format!("Failed to parse {}: {e}", path.display()))
}

pub fn write_manifest_atomic(
    install_root: &Path,
    manifest: &LauncherManifest,
) -> Result<(), String> {
    let target = install_root.join(MANIFEST_FILE_NAME);
    let tmp = install_root.join(format!("{MANIFEST_FILE_NAME}.tmp.{}", std::process::id()));
    let json = serde_json::to_string_pretty(manifest)
        .map_err(|e| format!("Failed to serialize manifest: {e}"))?;

    {
        let mut file =
            File::create(&tmp).map_err(|e| format!("Failed to create {}: {e}", tmp.display()))?;
        file.write_all(json.as_bytes())
            .map_err(|e| format!("Failed to write {}: {e}", tmp.display()))?;
        file.sync_all()
            .map_err(|e| format!("Failed to flush {}: {e}", tmp.display()))?;
    }

    match fs::rename(&tmp, &target) {
        Ok(()) => Ok(()),
        Err(first_err) => {
            // Windows rename may fail if destination exists on older filesystems/locks; remove then rename.
            if target.exists() {
                let _ = fs::remove_file(&target);
                if fs::rename(&tmp, &target).is_ok() {
                    return Ok(());
                }
            }
            let _ = fs::remove_file(&tmp);
            Err(format!(
                "Failed to replace {} with {}: {first_err}",
                target.display(),
                tmp.display()
            ))
        }
    }
}

fn fixed_app_dir(install_root: &Path) -> Option<(PathBuf, PathBuf)> {
    let dir = install_root.join(FIXED_APP_DIR_NAME);
    let exe = dir.join(CORE_EXE_NAME);
    if exe.is_file() {
        Some((dir, exe))
    } else {
        None
    }
}

fn app_dir_for_version(install_root: &Path, version: &str) -> Option<(PathBuf, PathBuf)> {
    if !is_valid_version_token(version) {
        return None;
    }
    let dir = install_root.join(format!("app-{version}"));
    let exe = dir.join(CORE_EXE_NAME);
    if exe.is_file() {
        Some((dir, exe))
    } else {
        None
    }
}

fn is_retryable_rename_error(err: &std::io::Error) -> bool {
    err.kind() == std::io::ErrorKind::PermissionDenied
        || matches!(err.raw_os_error(), Some(5) | Some(32))
}

fn rename_with_retry(from: &Path, to: &Path) -> std::io::Result<()> {
    const MAX_ATTEMPTS: usize = 30;
    for attempt in 0..MAX_ATTEMPTS {
        match fs::rename(from, to) {
            Ok(()) => return Ok(()),
            Err(err) if is_retryable_rename_error(&err) && attempt + 1 < MAX_ATTEMPTS => {
                thread::sleep(Duration::from_millis(100));
            }
            Err(err) => return Err(err),
        }
    }
    unreachable!()
}

enum SwapError {
    FixedDirLocked,
    IncomingMoveFailed,
}

fn pick_backup_dir(install_root: &Path, incoming_ver: &str, backup_ver: Option<&str>) -> PathBuf {
    let primary = match backup_ver {
        Some(bv) if is_valid_version_token(bv) && bv != incoming_ver => {
            install_root.join(format!("app-{bv}"))
        }
        _ => install_root.join(".backup-app"),
    };

    if !primary.exists() || fs::remove_dir_all(&primary).is_ok() {
        return primary;
    }

    let pid = std::process::id();
    let fallback = install_root.join(format!(".backup-app-{pid}"));
    if !fallback.exists() || fs::remove_dir_all(&fallback).is_ok() {
        return fallback;
    }

    for idx in 1..=16u32 {
        let candidate = install_root.join(format!(".backup-app-{pid}-{idx}"));
        if !candidate.exists() || fs::remove_dir_all(&candidate).is_ok() {
            return candidate;
        }
    }
    fallback
}

fn swap_versioned_into_fixed_app(
    install_root: &Path,
    incoming_ver: &str,
    backup_ver: Option<&str>,
) -> Result<(PathBuf, PathBuf), SwapError> {
    let Some((incoming_dir, _)) = app_dir_for_version(install_root, incoming_ver) else {
        return Err(SwapError::IncomingMoveFailed);
    };
    let fixed_dir = install_root.join(FIXED_APP_DIR_NAME);
    let fixed_exe = fixed_dir.join(CORE_EXE_NAME);

    if !fixed_dir.exists() {
        return rename_with_retry(&incoming_dir, &fixed_dir)
            .map(|()| (fixed_dir, fixed_exe))
            .map_err(|_| SwapError::IncomingMoveFailed);
    }

    let backup_dir = pick_backup_dir(install_root, incoming_ver, backup_ver);
    if rename_with_retry(&fixed_dir, &backup_dir).is_err() {
        return Err(SwapError::FixedDirLocked);
    }

    if rename_with_retry(&incoming_dir, &fixed_dir).is_err() {
        let _ = rename_with_retry(&backup_dir, &fixed_dir);
        return Err(SwapError::IncomingMoveFailed);
    }

    Ok((fixed_dir, fixed_exe))
}

fn rollback_fixed_app_to_active(install_root: &Path, active_ver: &str, failed_ver: &str) -> bool {
    let Some((active_dir, _)) = app_dir_for_version(install_root, active_ver) else {
        return false;
    };
    let fixed_dir = install_root.join(FIXED_APP_DIR_NAME);
    let failed_dir = if is_valid_version_token(failed_ver) {
        install_root.join(format!(".failed-{failed_ver}"))
    } else {
        install_root.join(".failed-pending")
    };

    if failed_dir.exists() {
        let _ = fs::remove_dir_all(&failed_dir);
    }

    if fixed_dir.exists() && rename_with_retry(&fixed_dir, &failed_dir).is_err() {
        return false;
    }

    if rename_with_retry(&active_dir, &fixed_dir).is_err() {
        if failed_dir.exists() {
            let _ = rename_with_retry(&failed_dir, &fixed_dir);
        }
        return false;
    }

    let _ = fs::remove_dir_all(&failed_dir);
    true
}

fn scan_highest_app_version(install_root: &Path) -> Option<(String, PathBuf, PathBuf)> {
    let entries = fs::read_dir(install_root).ok()?;
    let mut best: Option<(String, PathBuf, PathBuf)> = None;

    for entry in entries.flatten() {
        let path = entry.path();
        if !path.is_dir() {
            continue;
        }
        let Some(name) = path.file_name().and_then(|n| n.to_str()) else {
            continue;
        };
        let Some(version) = name.strip_prefix("app-") else {
            continue;
        };
        if !is_valid_version_token(version) {
            continue;
        }
        let exe = path.join(CORE_EXE_NAME);
        if !exe.is_file() {
            continue;
        }

        let replace = match &best {
            None => true,
            Some((best_ver, _, _)) => compare_semver(version, best_ver) == Ordering::Greater,
        };
        if replace {
            best = Some((version.to_string(), path, exe));
        }
    }

    best
}

pub fn resolve_launch_decision(install_root: &Path) -> Result<LaunchDecision, String> {
    let manifest_result = read_manifest(install_root);
    let mut manifest_was_recovered = false;
    let mut swap_deferred_reason: Option<&'static str> = None;

    let mut manifest = match manifest_result {
        Ok(m) => m,
        Err(_) => {
            manifest_was_recovered = true;
            LauncherManifest::default()
        }
    };

    if let Some(pending_ver) = manifest.pending.clone() {
        let pending_in_fixed = manifest.app_version.as_deref() == Some(pending_ver.as_str())
            && fixed_app_dir(install_root).is_some();

        if manifest.pending_attempts < MAX_PENDING_ATTEMPTS {
            if pending_in_fixed {
                let (dir, exe) = fixed_app_dir(install_root).unwrap();
                manifest.pending_attempts += 1;
                return Ok(LaunchDecision {
                    target_version: pending_ver,
                    target_dir: dir,
                    target_exe: exe,
                    is_pending: true,
                    swap_deferred_reason: None,
                    updated_manifest: Some(manifest),
                });
            }

            if app_dir_for_version(install_root, &pending_ver).is_some() {
                let backup_ver = manifest
                    .app_version
                    .as_deref()
                    .or(manifest.active.as_deref());
                match swap_versioned_into_fixed_app(install_root, &pending_ver, backup_ver) {
                    Ok((dir, exe)) => {
                        manifest.app_version = Some(pending_ver.clone());
                        manifest.pending_attempts += 1;
                        return Ok(LaunchDecision {
                            target_version: pending_ver,
                            target_dir: dir,
                            target_exe: exe,
                            is_pending: true,
                            swap_deferred_reason: None,
                            updated_manifest: Some(manifest),
                        });
                    }
                    Err(SwapError::FixedDirLocked) => {
                        if let Some((dir, exe)) = fixed_app_dir(install_root) {
                            let running_ver = manifest
                                .app_version
                                .clone()
                                .or_else(|| manifest.active.clone())
                                .unwrap_or_default();
                            return Ok(LaunchDecision {
                                target_version: running_ver,
                                target_dir: dir,
                                target_exe: exe,
                                is_pending: false,
                                swap_deferred_reason: Some("fixed_dir_locked"),
                                updated_manifest: None,
                            });
                        }
                        swap_deferred_reason = Some("fixed_dir_locked");
                    }
                    Err(SwapError::IncomingMoveFailed) => {
                        // Fall through to active branch without crashing; preserve pending.
                        swap_deferred_reason = Some("incoming_move_failed");
                    }
                }
            } else {
                // Pending directory missing/invalid: clear stale pending field.
                manifest.pending = None;
                manifest.pending_attempts = 0;
                manifest_was_recovered = true;
            }
        } else {
            // Exceeded crash-rollback threshold: abandon pending and fall back to active.
            if pending_in_fixed {
                if let Some(active_ver) = manifest.active.clone() {
                    if rollback_fixed_app_to_active(install_root, &active_ver, &pending_ver) {
                        manifest.app_version = Some(active_ver);
                    }
                }
            }
            manifest.last_failed_version = Some(pending_ver);
            manifest.pending = None;
            manifest.pending_attempts = 0;
            manifest_was_recovered = true;
        }
    }

    if let Some(active_ver) = manifest.active.clone() {
        if let Some((dir, exe)) = fixed_app_dir(install_root) {
            if manifest.app_version.as_deref() == Some(active_ver.as_str())
                || manifest.app_version.is_none()
            {
                if manifest.app_version.is_none() {
                    manifest.app_version = Some(active_ver.clone());
                    manifest_was_recovered = true;
                }
                return Ok(LaunchDecision {
                    target_version: active_ver,
                    target_dir: dir,
                    target_exe: exe,
                    is_pending: false,
                    swap_deferred_reason,
                    updated_manifest: if manifest_was_recovered {
                        Some(manifest)
                    } else {
                        None
                    },
                });
            }
        }

        if let Some((legacy_dir, legacy_exe)) = app_dir_for_version(install_root, &active_ver) {
            match swap_versioned_into_fixed_app(install_root, &active_ver, None) {
                Ok((dir, exe)) => {
                    manifest.app_version = Some(active_ver.clone());
                    return Ok(LaunchDecision {
                        target_version: active_ver,
                        target_dir: dir,
                        target_exe: exe,
                        is_pending: false,
                        swap_deferred_reason,
                        updated_manifest: Some(manifest),
                    });
                }
                Err(_) => {
                    if let Some((dir, exe)) = fixed_app_dir(install_root) {
                        let running_ver = manifest.app_version.clone().unwrap_or(active_ver);
                        return Ok(LaunchDecision {
                            target_version: running_ver,
                            target_dir: dir,
                            target_exe: exe,
                            is_pending: false,
                            swap_deferred_reason,
                            updated_manifest: if manifest_was_recovered {
                                Some(manifest)
                            } else {
                                None
                            },
                        });
                    }
                    return Ok(LaunchDecision {
                        target_version: active_ver,
                        target_dir: legacy_dir,
                        target_exe: legacy_exe,
                        is_pending: false,
                        swap_deferred_reason,
                        updated_manifest: if manifest_was_recovered {
                            Some(manifest)
                        } else {
                            None
                        },
                    });
                }
            }
        }
    }

    if let Some((dir, exe)) = fixed_app_dir(install_root) {
        let recovered_ver = manifest
            .app_version
            .clone()
            .or_else(|| manifest.active.clone())
            .unwrap_or_default();
        manifest.active = if recovered_ver.is_empty() {
            None
        } else {
            Some(recovered_ver.clone())
        };
        manifest.app_version = if recovered_ver.is_empty() {
            None
        } else {
            Some(recovered_ver.clone())
        };
        manifest.pending = None;
        manifest.pending_attempts = 0;
        return Ok(LaunchDecision {
            target_version: recovered_ver,
            target_dir: dir,
            target_exe: exe,
            is_pending: false,
            swap_deferred_reason,
            updated_manifest: Some(manifest),
        });
    }

    if let Some((best_ver, legacy_dir, legacy_exe)) = scan_highest_app_version(install_root) {
        match swap_versioned_into_fixed_app(install_root, &best_ver, None) {
            Ok((dir, exe)) => {
                manifest.active = Some(best_ver.clone());
                manifest.app_version = Some(best_ver.clone());
                manifest.pending = None;
                manifest.pending_attempts = 0;
                return Ok(LaunchDecision {
                    target_version: best_ver,
                    target_dir: dir,
                    target_exe: exe,
                    is_pending: false,
                    swap_deferred_reason,
                    updated_manifest: Some(manifest),
                });
            }
            Err(_) => {
                manifest.active = Some(best_ver.clone());
                manifest.pending = None;
                manifest.pending_attempts = 0;
                return Ok(LaunchDecision {
                    target_version: best_ver,
                    target_dir: legacy_dir,
                    target_exe: legacy_exe,
                    is_pending: false,
                    swap_deferred_reason,
                    updated_manifest: Some(manifest),
                });
            }
        }
    }

    Err(format!(
        "No valid DSplay application version directory (app or app-*) found in {}",
        install_root.display()
    ))
}

pub fn parse_launcher_args(args: Vec<OsString>) -> (Option<u32>, Vec<OsString>) {
    let mut wait_pid: Option<u32> = None;
    let mut forwarded = Vec::with_capacity(args.len());

    for arg in args {
        if let Some(s) = arg.to_str() {
            if let Some(pid_str) = s.strip_prefix(WAIT_PID_ARG_PREFIX) {
                if let Ok(parsed) = pid_str.trim().parse::<u32>() {
                    if parsed > 0 {
                        wait_pid = Some(parsed);
                    }
                }
                continue;
            }
        }
        forwarded.push(arg);
    }

    if wait_pid.is_none() {
        if let Ok(env_pid) = std::env::var("DSPLAY_WAIT_PID") {
            if let Ok(parsed) = env_pid.trim().parse::<u32>() {
                if parsed > 0 {
                    wait_pid = Some(parsed);
                }
            }
        }
    }

    (wait_pid, forwarded)
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::time::{SystemTime, UNIX_EPOCH};

    struct TempDirGuard(PathBuf);

    impl TempDirGuard {
        fn new(label: &str) -> Self {
            let unique = SystemTime::now()
                .duration_since(UNIX_EPOCH)
                .unwrap()
                .as_nanos();
            let dir = std::env::temp_dir().join(format!(
                "dsplay_launcher_test_{label}_{}_{}",
                std::process::id(),
                unique
            ));
            fs::create_dir_all(&dir).unwrap();
            Self(dir)
        }
    }

    impl Drop for TempDirGuard {
        fn drop(&mut self) {
            let _ = fs::remove_dir_all(&self.0);
        }
    }

    fn create_app_version_with_bytes(root: &Path, version: &str, exe_bytes: &[u8]) {
        let dir = root.join(format!("app-{version}"));
        fs::create_dir_all(&dir).unwrap();
        fs::write(dir.join(CORE_EXE_NAME), exe_bytes).unwrap();
    }

    fn create_app_version(root: &Path, version: &str) {
        create_app_version_with_bytes(root, version, b"stub-exe");
    }

    fn create_fixed_app_with_bytes(root: &Path, exe_bytes: &[u8]) {
        let dir = root.join(FIXED_APP_DIR_NAME);
        fs::create_dir_all(&dir).unwrap();
        fs::write(dir.join(CORE_EXE_NAME), exe_bytes).unwrap();
    }

    #[test]
    fn launches_active_version_in_fixed_app_dir() {
        let tmp = TempDirGuard::new("fixed_active");
        create_fixed_app_with_bytes(&tmp.0, b"core-2.26.26");
        let manifest = LauncherManifest {
            active: Some("2.26.26".to_string()),
            app_version: Some("2.26.26".to_string()),
            ..Default::default()
        };
        write_manifest_atomic(&tmp.0, &manifest).unwrap();

        let decision = resolve_launch_decision(&tmp.0).unwrap();
        assert_eq!(decision.target_version, "2.26.26");
        assert!(!decision.is_pending);
        assert!(decision.updated_manifest.is_none());
        assert_eq!(
            decision.target_exe,
            tmp.0.join(FIXED_APP_DIR_NAME).join(CORE_EXE_NAME)
        );
    }

    #[test]
    fn migrates_legacy_versioned_active_dir_into_fixed_app() {
        let tmp = TempDirGuard::new("legacy_migrate");
        create_app_version_with_bytes(&tmp.0, "2.26.26", b"core-2.26.26");
        let manifest = LauncherManifest {
            active: Some("2.26.26".to_string()),
            ..Default::default()
        };
        write_manifest_atomic(&tmp.0, &manifest).unwrap();

        let decision = resolve_launch_decision(&tmp.0).unwrap();
        assert_eq!(decision.target_version, "2.26.26");
        assert!(!decision.is_pending);
        assert_eq!(
            decision.target_exe,
            tmp.0.join(FIXED_APP_DIR_NAME).join(CORE_EXE_NAME)
        );
        assert!(!tmp.0.join("app-2.26.26").exists());
        assert_eq!(
            fs::read(tmp.0.join(FIXED_APP_DIR_NAME).join(CORE_EXE_NAME)).unwrap(),
            b"core-2.26.26"
        );
        let updated = decision.updated_manifest.unwrap();
        assert_eq!(updated.app_version.as_deref(), Some("2.26.26"));
    }

    #[test]
    fn stages_pending_into_fixed_app_and_rolls_back_after_limit() {
        let tmp = TempDirGuard::new("rollback");
        create_fixed_app_with_bytes(&tmp.0, b"core-2.26.26");
        create_app_version_with_bytes(&tmp.0, "2.27.0", b"core-2.27.0");
        let manifest = LauncherManifest {
            active: Some("2.26.26".to_string()),
            app_version: Some("2.26.26".to_string()),
            pending: Some("2.27.0".to_string()),
            pending_attempts: 0,
            ..Default::default()
        };
        write_manifest_atomic(&tmp.0, &manifest).unwrap();

        // Attempt 1: swaps app-2.27.0 into app/ and backs up 2.26.26 to app-2.26.26
        let d1 = resolve_launch_decision(&tmp.0).unwrap();
        assert_eq!(d1.target_version, "2.27.0");
        assert!(d1.is_pending);
        assert_eq!(
            d1.target_exe,
            tmp.0.join(FIXED_APP_DIR_NAME).join(CORE_EXE_NAME)
        );
        assert_eq!(
            fs::read(tmp.0.join(FIXED_APP_DIR_NAME).join(CORE_EXE_NAME)).unwrap(),
            b"core-2.27.0"
        );
        assert_eq!(
            fs::read(tmp.0.join("app-2.26.26").join(CORE_EXE_NAME)).unwrap(),
            b"core-2.26.26"
        );
        let m1 = d1.updated_manifest.unwrap();
        assert_eq!(m1.pending_attempts, 1);
        assert_eq!(m1.app_version.as_deref(), Some("2.27.0"));
        write_manifest_atomic(&tmp.0, &m1).unwrap();

        // Attempt 2: stays in app/
        let d2 = resolve_launch_decision(&tmp.0).unwrap();
        assert_eq!(d2.target_version, "2.27.0");
        assert!(d2.is_pending);
        assert_eq!(
            d2.target_exe,
            tmp.0.join(FIXED_APP_DIR_NAME).join(CORE_EXE_NAME)
        );
        let m2 = d2.updated_manifest.unwrap();
        assert_eq!(m2.pending_attempts, 2);
        write_manifest_atomic(&tmp.0, &m2).unwrap();

        // Attempt 3 -> rolls back app/ to active 2.26.26 and records lastFailedVersion
        let d3 = resolve_launch_decision(&tmp.0).unwrap();
        assert_eq!(d3.target_version, "2.26.26");
        assert!(!d3.is_pending);
        assert_eq!(
            d3.target_exe,
            tmp.0.join(FIXED_APP_DIR_NAME).join(CORE_EXE_NAME)
        );
        assert_eq!(
            fs::read(tmp.0.join(FIXED_APP_DIR_NAME).join(CORE_EXE_NAME)).unwrap(),
            b"core-2.26.26"
        );
        let m3 = d3.updated_manifest.unwrap();
        assert_eq!(m3.pending, None);
        assert_eq!(m3.pending_attempts, 0);
        assert_eq!(m3.app_version.as_deref(), Some("2.26.26"));
        assert_eq!(m3.last_failed_version.as_deref(), Some("2.27.0"));
    }

    #[test]
    fn missing_or_corrupt_manifest_scans_highest_semver_and_migrates_to_fixed_app() {
        let tmp = TempDirGuard::new("scan");
        create_app_version(&tmp.0, "2.26.26");
        create_app_version_with_bytes(&tmp.0, "2.27.1", b"core-2.27.1");
        create_app_version(&tmp.0, "2.27.0");
        fs::write(tmp.0.join(MANIFEST_FILE_NAME), b"{corrupt json").unwrap();

        let decision = resolve_launch_decision(&tmp.0).unwrap();
        assert_eq!(decision.target_version, "2.27.1");
        assert!(!decision.is_pending);
        assert_eq!(
            decision.target_exe,
            tmp.0.join(FIXED_APP_DIR_NAME).join(CORE_EXE_NAME)
        );
        assert_eq!(
            fs::read(tmp.0.join(FIXED_APP_DIR_NAME).join(CORE_EXE_NAME)).unwrap(),
            b"core-2.27.1"
        );
        let updated = decision.updated_manifest.unwrap();
        assert_eq!(updated.active.as_deref(), Some("2.27.1"));
        assert_eq!(updated.app_version.as_deref(), Some("2.27.1"));
    }

    #[test]
    fn missing_or_corrupt_manifest_launches_existing_fixed_app() {
        let tmp = TempDirGuard::new("scan_fixed");
        create_fixed_app_with_bytes(&tmp.0, b"core-fixed");
        fs::write(tmp.0.join(MANIFEST_FILE_NAME), b"{corrupt json").unwrap();

        let decision = resolve_launch_decision(&tmp.0).unwrap();
        assert_eq!(decision.target_version, "");
        assert!(!decision.is_pending);
        assert_eq!(
            decision.target_exe,
            tmp.0.join(FIXED_APP_DIR_NAME).join(CORE_EXE_NAME)
        );
        let updated = decision.updated_manifest.unwrap();
        assert_eq!(updated.active, None);
        assert_eq!(updated.app_version, None);
    }

    #[test]
    fn rejects_path_traversal_version_tokens() {
        assert!(!is_valid_version_token(""));
        assert!(!is_valid_version_token(".."));
        assert!(!is_valid_version_token("../evil"));
        assert!(!is_valid_version_token("1.0\\evil"));
        assert!(!is_valid_version_token("1.0/evil"));
        assert!(is_valid_version_token("2.27.0"));
        assert!(is_valid_version_token("2.27.0+190"));
    }

    #[test]
    fn parse_launcher_args_strips_wait_pid_and_preserves_rest() {
        let args = vec![
            OsString::from("--dsplay-wait-pid=12345"),
            OsString::from("--fullscreen"),
            OsString::from("C:\\Videos\\movie.mkv"),
        ];
        let (wait_pid, forwarded) = parse_launcher_args(args);
        assert_eq!(wait_pid, Some(12345));
        assert_eq!(
            forwarded,
            vec![
                OsString::from("--fullscreen"),
                OsString::from("C:\\Videos\\movie.mkv"),
            ]
        );
    }
}
