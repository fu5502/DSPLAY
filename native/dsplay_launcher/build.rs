use std::env;
use std::fs;
use std::path::{Path, PathBuf};
use std::process::Command;

fn main() {
    let target_os = env::var("CARGO_CFG_TARGET_OS").unwrap_or_default();
    if target_os != "windows" {
        return;
    }

    let manifest_dir = PathBuf::from(env::var("CARGO_MANIFEST_DIR").unwrap());
    let icon_path = manifest_dir
        .join("..")
        .join("..")
        .join("windows")
        .join("runner")
        .join("resources")
        .join("app_icon.ico");

    println!("cargo:rerun-if-changed={}", icon_path.display());

    if !icon_path.exists() {
        println!(
            "cargo:warning=Icon file not found at {}; skipping Windows resource embedding",
            icon_path.display()
        );
        return;
    }

    let target_arch = env::var("CARGO_CFG_TARGET_ARCH").unwrap_or_else(|_| "x86_64".to_string());
    let Some(rc_exe) = find_rc_exe(&target_arch) else {
        println!("cargo:warning=rc.exe not found; skipping Windows resource embedding");
        return;
    };

    let out_dir = PathBuf::from(env::var("OUT_DIR").unwrap());
    let rc_file = out_dir.join("dsplay_launcher.rc");
    let res_file = out_dir.join("dsplay_launcher.res");

    let canonical_icon = fs::canonicalize(&icon_path).unwrap_or(icon_path);
    // Strip Windows extended-length prefix (\\?\) for rc.exe compatibility and escape backslashes.
    let icon_str = canonical_icon
        .to_string_lossy()
        .trim_start_matches(r"\\?\")
        .replace('\\', "\\\\");

    // Use raw Win32 resource constants so rc.exe succeeds even when INCLUDE is unset.
    let rc_content = format!(
        r#"#pragma code_page(65001)
101 ICON "{icon_str}"

1 VERSIONINFO
 FILEVERSION 1,0,0,0
 PRODUCTVERSION 1,0,0,0
 FILEFLAGSMASK 0x3fL
 FILEFLAGS 0x0L
 FILEOS 0x40004L
 FILETYPE 0x1L
 FILESUBTYPE 0x0L
BEGIN
    BLOCK "StringFileInfo"
    BEGIN
        BLOCK "040904b0"
        BEGIN
            VALUE "CompanyName", "io.github.fu5502\0"
            VALUE "FileDescription", "DSPLAY\0"
            VALUE "FileVersion", "1.0.0\0"
            VALUE "InternalName", "DSPLAY\0"
            VALUE "LegalCopyright", "Copyright (C) 2026 io.github.fu5502. All rights reserved.\0"
            VALUE "OriginalFilename", "dsplay.exe\0"
            VALUE "ProductName", "DSPLAY\0"
            VALUE "ProductVersion", "1.0.0\0"
        END
    END
    BLOCK "VarFileInfo"
    BEGIN
        VALUE "Translation", 0x409, 1200
    END
END
"#
    );

    fs::write(&rc_file, rc_content).expect("failed to write rc file");

    let status = Command::new(&rc_exe)
        .arg("/nologo")
        .arg("/fo")
        .arg(&res_file)
        .arg(&rc_file)
        .status();

    match status {
        Ok(s) if s.success() => {
            println!("cargo:rustc-link-arg-bins={}", res_file.display());
        }
        Ok(s) => {
            println!("cargo:warning=rc.exe exited with {s}; skipping resource embedding");
        }
        Err(e) => {
            println!("cargo:warning=failed to run rc.exe ({e}); skipping resource embedding");
        }
    }
}

fn find_rc_exe(target_arch: &str) -> Option<PathBuf> {
    if let Some(path_var) = env::var_os("PATH") {
        for dir in env::split_paths(&path_var) {
            let candidate = dir.join("rc.exe");
            if candidate.is_file() {
                return Some(candidate);
            }
        }
    }

    let kits_bin = Path::new(r"C:\Program Files (x86)\Windows Kits\10\bin");
    if !kits_bin.is_dir() {
        return None;
    }

    let mut versions: Vec<PathBuf> = fs::read_dir(kits_bin)
        .ok()?
        .filter_map(|e| e.ok().map(|e| e.path()))
        .filter(|p| p.is_dir())
        .collect();
    versions.sort_by(|a, b| compare_kit_versions(b.file_name(), a.file_name()));

    let preferred_sub = if target_arch == "aarch64" {
        ["arm64", "x64"]
    } else {
        ["x64", "arm64"]
    };

    for ver_dir in versions {
        for arch_sub in preferred_sub {
            let candidate = ver_dir.join(arch_sub).join("rc.exe");
            if candidate.is_file() {
                return Some(candidate);
            }
        }
    }

    None
}

fn compare_kit_versions(
    a: Option<&std::ffi::OsStr>,
    b: Option<&std::ffi::OsStr>,
) -> std::cmp::Ordering {
    let parse = |s: Option<&std::ffi::OsStr>| -> Vec<u64> {
        s.and_then(|v| v.to_str())
            .unwrap_or("")
            .split('.')
            .map(|p| p.parse::<u64>().unwrap_or(0))
            .collect()
    };
    parse(a).cmp(&parse(b))
}
