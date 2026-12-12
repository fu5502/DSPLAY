#![cfg_attr(all(windows, not(test)), windows_subsystem = "windows")]

mod manifest;
#[cfg(windows)]
mod win32;

use manifest::{parse_launcher_args, resolve_launch_decision, write_manifest_atomic};
use std::env;
use std::process::{self, Command};

fn main() {
    if let Err(err) = run() {
        #[cfg(windows)]
        win32::show_error_dialog("DSplay", &err);
        #[cfg(not(windows))]
        eprintln!("DSplay launcher error: {err}");
        process::exit(1);
    }
}

fn run() -> Result<(), String> {
    let launcher_exe =
        env::current_exe().map_err(|e| format!("Unable to locate DSplay launcher path: {e}"))?;
    let install_root = launcher_exe
        .parent()
        .ok_or_else(|| "Unable to determine DSplay install root directory".to_string())?;

    // Detach the launcher's CWD from `app/` (or any subdirectory) before
    // waiting/swapping so Windows does not reject renaming `app/`.
    let _ = env::set_current_dir(install_root);

    let raw_args: Vec<_> = env::args_os().skip(1).collect();
    let (wait_pid, forwarded_args) = parse_launcher_args(raw_args);

    #[cfg(windows)]
    if let Some(pid) = wait_pid {
        win32::wait_for_pid_exit(pid, 30_000);
    }
    #[cfg(not(windows))]
    let _ = wait_pid;

    let decision = resolve_launch_decision(install_root)?;
    if let Some(updated_manifest) = decision.updated_manifest.as_ref() {
        let _ = write_manifest_atomic(install_root, updated_manifest);
    }

    let mut command = Command::new(&decision.target_exe);
    command
        .current_dir(install_root)
        .args(&forwarded_args)
        .env("DSPLAY_INSTALL_ROOT", install_root)
        .env("DSPLAY_LAUNCHER_EXE", &launcher_exe)
        .env("DSPLAY_LAUNCHED_VERSION", &decision.target_version)
        .env(
            "DSPLAY_LAUNCH_IS_PENDING",
            if decision.is_pending { "1" } else { "0" },
        );
    if let Some(reason) = decision.swap_deferred_reason {
        command.env("DSPLAY_UPDATE_SWAP_DEFERRED", reason);
    }

    command.spawn().map_err(|e| {
        format!(
            "Failed to start DSplay ({}): {e}",
            decision.target_exe.display()
        )
    })?;

    Ok(())
}
