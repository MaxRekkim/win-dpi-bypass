#![cfg_attr(not(debug_assertions), windows_subsystem = "windows")]

use serde::Serialize;
use std::os::windows::process::CommandExt;
use std::path::PathBuf;
use std::process::Command;

const CREATE_NO_WINDOW: u32 = 0x08000000;

#[derive(Serialize)]
struct Status {
    dpi_running: bool,
    gateway_running: bool,
}

fn app_root() -> PathBuf {
    let exe = std::env::current_exe().unwrap_or_default();
    exe.parent().map(|p| p.to_path_buf()).unwrap_or_else(|| PathBuf::from("."))
}

fn is_service_running() -> bool {
    let out = Command::new("sc.exe")
        .args(["query", "win-dpi-bypass"])
        .creation_flags(CREATE_NO_WINDOW)
        .output();
    if let Ok(o) = out {
        let s = String::from_utf8_lossy(&o.stdout);
        return s.contains("RUNNING");
    }
    false
}

fn is_gateway_running() -> bool {
    let out = Command::new("tasklist")
        .args(["/FI", "IMAGENAME eq tor.exe"])
        .creation_flags(CREATE_NO_WINDOW)
        .output();
    if let Ok(o) = out {
        let s = String::from_utf8_lossy(&o.stdout);
        return s.to_lowercase().contains("tor.exe");
    }
    false
}

#[tauri::command]
fn get_status() -> Status {
    Status {
        dpi_running: is_service_running(),
        gateway_running: is_gateway_running(),
    }
}

#[tauri::command]
fn toggle_dpi() -> Result<bool, String> {
    let root = app_root();
    if is_service_running() {
        let _ = Command::new("sc.exe")
            .args(["stop", "win-dpi-bypass"])
            .creation_flags(CREATE_NO_WINDOW)
            .output();
        Ok(false)
    } else {
        let start_res = Command::new("sc.exe")
            .args(["start", "win-dpi-bypass"])
            .creation_flags(CREATE_NO_WINDOW)
            .output();
        if let Ok(o) = start_res {
            if o.status.success() {
                return Ok(true);
            }
        }
        // If service not installed yet, run service-install.bat
        let install_bat = root.join("service-install.bat");
        if install_bat.exists() {
            let _ = Command::new("cmd.exe")
                .args(["/c", install_bat.to_string_lossy().as_ref(), "--nopause"])
                .current_dir(&root)
                .creation_flags(CREATE_NO_WINDOW)
                .output();
        }
        Ok(is_service_running())
    }
}

#[tauri::command]
fn set_gateway(enable: bool) -> Result<bool, String> {
    let root = app_root();
    let script = root.join("scripts").join("gateway.ps1");
    if !script.exists() {
        return Err("scripts/gateway.ps1 not found".to_string());
    }
    let script_str = script.to_string_lossy();
    let mut args = vec![
        "-NoProfile",
        "-ExecutionPolicy",
        "Bypass",
        "-File",
        script_str.as_ref(),
    ];
    if !enable {
        args.push("-Stop");
    }
    let _ = Command::new("powershell.exe")
        .args(&args)
        .current_dir(&root)
        .creation_flags(CREATE_NO_WINDOW)
        .output();
    Ok(is_gateway_running())
}

fn ensure_admin() -> bool {
    let ok = Command::new("net")
        .args(["session"])
        .creation_flags(CREATE_NO_WINDOW)
        .output()
        .map(|o| o.status.success())
        .unwrap_or(false);
    if ok {
        return true;
    }
    if let Ok(exe) = std::env::current_exe() {
        let exe_str = exe.to_string_lossy().replace('\'', "''");
        let ps_cmd = format!("Start-Process -FilePath '{}' -Verb RunAs", exe_str);
        let _ = Command::new("powershell.exe")
            .args(["-NoProfile", "-Command", &ps_cmd])
            .creation_flags(CREATE_NO_WINDOW)
            .spawn();
    }
    false
}

fn main() {
    if !ensure_admin() {
        return;
    }
    tauri::Builder::default()
        .invoke_handler(tauri::generate_handler![get_status, toggle_dpi, set_gateway])
        .run(tauri::generate_context!())
        .expect("error while running tauri application");
}
