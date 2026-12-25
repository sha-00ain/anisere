#![cfg_attr(not(debug_assertions), windows_subsystem = "windows")]

use std::net::{TcpListener, TcpStream};
use std::path::PathBuf;
use std::process::{Child, Command, Stdio};
use std::sync::Mutex;
use std::thread;
use std::time::{Duration, Instant};
use tauri::{Manager, RunEvent};

#[cfg(target_os = "windows")]
use std::os::windows::process::CommandExt;

struct ServerState(Mutex<Option<Child>>);

fn find_free_port() -> u16 {
    TcpListener::bind("127.0.0.1:0")
        .and_then(|l| l.local_addr())
        .map(|a| a.port())
        .unwrap_or(3210)
}

fn wait_for_port(port: u16, timeout_ms: u64) -> bool {
    let deadline = Instant::now() + Duration::from_millis(timeout_ms);
    while Instant::now() < deadline {
        if TcpStream::connect(("127.0.0.1", port)).is_ok() {
            return true;
        }
        thread::sleep(Duration::from_millis(120));
    }
    false
}

fn locate_server_script(app: &tauri::AppHandle) -> Option<PathBuf> {
    if let Ok(res_dir) = app.path().resource_dir() {
        let p1 = res_dir.join("server.mjs");
        if p1.exists() {
            return Some(p1);
        }
        let p2 = res_dir.join("dist-server").join("server.mjs");
        if p2.exists() {
            return Some(p2);
        }
    }
    let fallback = PathBuf::from("dist-server").join("server.mjs");
    if fallback.exists() {
        return Some(fallback);
    }
    None
}

fn spawn_local_server(script: PathBuf, dist_dir: Option<PathBuf>, port: u16) -> Option<Child> {
    let mut cmd = Command::new("node");
    cmd.arg(script)
        .env("NODE_ENV", "production")
        .env("HOST", "127.0.0.1")
        .env("PORT", port.to_string())
        .stdin(Stdio::null())
        .stdout(Stdio::null())
        .stderr(Stdio::null());

    if let Some(d) = dist_dir {
        cmd.env("ANISERE_DIST_DIR", d);
    }

    #[cfg(target_os = "windows")]
    cmd.creation_flags(0x0800_0000); // CREATE_NO_WINDOW

    cmd.spawn().ok()
}

fn locate_dist_dir(app: &tauri::AppHandle) -> Option<PathBuf> {
    if let Ok(res_dir) = app.path().resource_dir() {
        let p = res_dir.join("dist");
        if p.exists() {
            return Some(p);
        }
    }
    let fallback = PathBuf::from("dist");
    if fallback.exists() {
        return Some(fallback);
    }
    None
}

fn main() {
    let app = tauri::Builder::default()
        .manage(ServerState(Mutex::new(None)))
        .setup(|app| {
            let handle = app.handle();
            if let Some(script) = locate_server_script(handle) {
                let dist_dir = locate_dist_dir(handle);
                let port = find_free_port();
                if let Some(child) = spawn_local_server(script, dist_dir, port) {
                    if let Ok(mut guard) = app.state::<ServerState>().0.lock() {
                        *guard = Some(child);
                    }
                    if wait_for_port(port, 8000) {
                        if let Some(win) = app.get_webview_window("main") {
                            let url = format!("http://127.0.0.1:{}", port);
                            let _ = win.eval(&format!("window.location.replace('{}')", url));
                        }
                    }
                }
            }
            Ok(())
        })
        .build(tauri::generate_context!())
        .expect("failed to build AniSere desktop app");

    app.run(|app_handle, event| {
        if matches!(event, RunEvent::ExitRequested { .. } | RunEvent::Exit) {
            if let Ok(mut guard) = app_handle.state::<ServerState>().0.lock() {
                if let Some(mut child) = guard.take() {
                    let _ = child.kill();
                    let _ = child.wait();
                }
            }
        }
    });
}
