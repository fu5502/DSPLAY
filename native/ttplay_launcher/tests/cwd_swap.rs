#[cfg(windows)]
mod windows_cwd_swap_tests {
    use std::fs;
    use std::path::{Path, PathBuf};
    use std::process::Command;
    use std::thread;
    use std::time::{Duration, SystemTime, UNIX_EPOCH};

    struct TempDirGuard(PathBuf);

    impl TempDirGuard {
        fn new(label: &str) -> Self {
            let unique = SystemTime::now()
                .duration_since(UNIX_EPOCH)
                .unwrap()
                .as_nanos();
            let dir = std::env::temp_dir().join(format!(
                "ttplay_launcher_it_{label}_{}_{}",
                std::process::id(),
                unique
            ));
            fs::create_dir_all(&dir).unwrap();
            Self(dir)
        }
    }

    impl Drop for TempDirGuard {
        fn drop(&mut self) {
            for _ in 0..10 {
                if fs::remove_dir_all(&self.0).is_ok() {
                    return;
                }
                thread::sleep(Duration::from_millis(50));
            }
        }
    }

    fn wait_for_file_content(path: &Path, expected: &str) -> String {
        for _ in 0..60 {
            if let Ok(content) = fs::read_to_string(path) {
                if content == expected {
                    return content;
                }
            }
            thread::sleep(Duration::from_millis(50));
        }
        fs::read_to_string(path).unwrap_or_default()
    }

    #[test]
    fn swaps_pending_into_fixed_app_even_when_started_with_cwd_inside_app() {
        let tmp = TempDirGuard::new("cwd_app");
        let root = &tmp.0;

        let launcher_bin = PathBuf::from(env!("CARGO_BIN_EXE_ttplay_launcher"));
        let outer_launcher = root.join("ttplay.exe");
        fs::copy(&launcher_bin, &outer_launcher).unwrap();

        let comspec = std::env::var_os("COMSPEC").unwrap_or_else(|| "cmd.exe".into());
        let comspec_path = Path::new(&comspec);

        let app_dir = root.join("app");
        let pending_dir = root.join("app-2.27.0");
        fs::create_dir_all(&app_dir).unwrap();
        fs::create_dir_all(&pending_dir).unwrap();

        fs::copy(comspec_path, app_dir.join("ttplay.exe")).unwrap();
        fs::copy(comspec_path, pending_dir.join("ttplay.exe")).unwrap();
        fs::write(app_dir.join("marker.txt"), "2.26.46").unwrap();
        fs::write(pending_dir.join("marker.txt"), "2.27.0").unwrap();

        let initial_manifest = r#"{
  "schemaVersion": 1,
  "active": "2.26.46",
  "appVersion": "2.26.46",
  "pending": "2.27.0",
  "previous": null,
  "pendingAttempts": 0,
  "lastFailedVersion": null
}"#;
        fs::write(root.join("current.json"), initial_manifest).unwrap();

        let status = Command::new(&outer_launcher)
            .current_dir(&app_dir)
            .args(["/C", "exit", "0"])
            .status()
            .unwrap();
        assert!(status.success(), "launcher exited with {status}");

        assert_eq!(
            wait_for_file_content(&app_dir.join("marker.txt"), "2.27.0"),
            "2.27.0"
        );
        assert_eq!(
            wait_for_file_content(&root.join("app-2.26.46").join("marker.txt"), "2.26.46"),
            "2.26.46"
        );

        let manifest_raw = fs::read_to_string(root.join("current.json")).unwrap();
        let manifest_json: serde_json::Value = serde_json::from_str(&manifest_raw).unwrap();
        assert_eq!(manifest_json["appVersion"], "2.27.0");
        assert_eq!(manifest_json["pendingAttempts"], 1);
    }
}
