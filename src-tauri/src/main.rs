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

const ANTI_POPUP_SCRIPT: &str = r#"
(function() {
  const AD_PATTERNS = [
    'doubleclick.net','googlesyndication.com','googleadservices.com','popads.net','popcash.net',
    'propellerads.com','exoclick.com','exosrv.com','juicyads.com','trafficjunky.net',
    'adsterra.com','highperformanceformat.com','effectivegatecpm.com','profitablecpmrate.com',
    'adnxs.com','taboola.com','outbrain.com','mgid.com','revcontent.com','clickadu.com',
    'hilltopads.net','monetag.com','onclickalgo.com','alwingulla.com','pushwelcome.com',
    'notifpush.com','a-ads.com','bidvertiser.com','infolinks.com','yllix.com','ad-maven.com',
    'admaven.com','bet365.com','1xbet.com','melbet.com','mostbet.com','22bet.com','linebet.com',
    'histats.com','tsyndicate.com','realsrv.com','magsrv.com','acscdn.com','wpadmngr.com',
    'onclckmn.com','onclckvd.com','pemsrv.com','go.oclasrv.com','go.mnaspm.com',
    'chaturbate.com','stripchat.com','bongacams.com','cam4.com'
  ];
  const isAd = (u) => {
    try {
      const s = String(u || '').toLowerCase();
      return AD_PATTERNS.some((p) => s.includes(p));
    } catch { return false; }
  };
  const origOpen = window.open;
  window.open = function(url, target, features) {
    const s = String(url || '');
    if (!s || isAd(s)) return null;
    if (/aethryon-labs|github\.com|workers\.dev/i.test(s)) {
      return origOpen ? origOpen.call(window, url, target, features) : null;
    }
    return null;
  };
  const origFetch = window.fetch;
  if (origFetch) {
    window.fetch = function(input, init) {
      const url = typeof input === 'string' ? input : (input && input.url) || '';
      if (isAd(url)) {
        return Promise.resolve(new Response('', { status: 204 }));
      }
      return origFetch.call(this, input, init);
    };
  }
})();
"#;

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

fn locate_node_binary() -> String {
    let candidates: &[&str] = if cfg!(target_os = "windows") {
        &[
            "node",
            r"C:\Program Files\nodejs\node.exe",
            r"C:\Program Files (x86)\nodejs\node.exe",
        ]
    } else {
        &["node", "/opt/homebrew/bin/node", "/usr/local/bin/node", "/usr/bin/node"]
    };
    for c in candidates {
        if *c == "node" {
            if Command::new("node").arg("-v").stdout(Stdio::null()).stderr(Stdio::null()).status().is_ok() {
                return "node".to_string();
            }
        } else if PathBuf::from(c).exists() {
            return (*c).to_string();
        }
    }
    "node".to_string()
}

fn locate_server_script(app: &tauri::AppHandle) -> Option<PathBuf> {
    if let Ok(res_dir) = app.path().resource_dir() {
        let candidates = [
            res_dir.join("server.mjs"),
            res_dir.join("dist-server").join("server.mjs"),
            res_dir.join("_up_").join("dist-server").join("server.mjs"),
            res_dir.join("_up_").join("server.mjs"),
        ];
        for p in candidates {
            if p.exists() {
                return Some(p);
            }
        }
    }
    let fallback = PathBuf::from("dist-server").join("server.mjs");
    if fallback.exists() {
        return Some(fallback);
    }
    None
}

fn locate_dist_dir(app: &tauri::AppHandle) -> Option<PathBuf> {
    if let Ok(res_dir) = app.path().resource_dir() {
        let candidates = [
            res_dir.join("dist"),
            res_dir.join("_up_").join("dist"),
        ];
        for p in candidates {
            if p.exists() {
                return Some(p);
            }
        }
    }
    let fallback = PathBuf::from("dist");
    if fallback.exists() {
        return Some(fallback);
    }
    None
}

fn spawn_local_server(script: PathBuf, dist_dir: Option<PathBuf>, port: u16) -> Option<Child> {
    let node_bin = locate_node_binary();
    let mut cmd = Command::new(node_bin);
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

    if let Some(key) = option_env!("TMDB_API_KEY") {
        if !key.trim().is_empty() {
            cmd.env("TMDB_API_KEY", key.trim());
        }
    } else if let Some(key) = option_env!("VITE_TMDB_API_KEY") {
        if !key.trim().is_empty() {
            cmd.env("TMDB_API_KEY", key.trim());
        }
    }

    #[cfg(target_os = "windows")]
    cmd.creation_flags(0x0800_0000); // CREATE_NO_WINDOW

    cmd.spawn().ok()
}

fn main() {
    let app = tauri::Builder::default()
        .manage(ServerState(Mutex::new(None)))
        .setup(|app| {
            let handle = app.handle();
            let mut server_url: Option<String> = None;

            if let Some(script) = locate_server_script(handle) {
                let dist_dir = locate_dist_dir(handle);
                let port = find_free_port();
                if let Some(child) = spawn_local_server(script, dist_dir, port) {
                    if let Ok(mut guard) = app.state::<ServerState>().0.lock() {
                        *guard = Some(child);
                    }
                    if wait_for_port(port, 8000) {
                        server_url = Some(format!("http://127.0.0.1:{}", port));
                    }
                }
            }

            if let Some(win) = app.get_webview_window("main") {
                // Keep window strictly inside usable screen area (above taskbar / dock)
                if let Ok(Some(monitor)) = win.current_monitor() {
                    let area = monitor.work_area();
                    let scale = monitor.scale_factor();
                    let max_w = area.size.width;
                    let max_h = area.size.height;
                    // Leave a small margin for window frame decorations
                    let pad_w = (16.0 * scale) as u32;
                    let pad_h = (40.0 * scale) as u32;
                    let avail_w = max_w.saturating_sub(pad_w).max(640);
                    let avail_h = max_h.saturating_sub(pad_h).max(480);
                    let target_w = ((max_w as f64) * 0.92).round() as u32;
                    let target_h = ((max_h as f64) * 0.90).round() as u32;
                    let final_w = target_w.min(avail_w);
                    let final_h = target_h.min(avail_h);
                    let pos_x = area.position.x + ((max_w.saturating_sub(final_w)) / 2) as i32;
                    let pos_y = area.position.y + ((max_h.saturating_sub(final_h)) / 2) as i32;
                    let _ = win.set_size(tauri::PhysicalSize::new(final_w, final_h));
                    let _ = win.set_position(tauri::PhysicalPosition::new(pos_x, pos_y));
                }
                let _ = win.eval(ANTI_POPUP_SCRIPT);
                if let Some(url) = server_url {
                    let _ = win.eval(&format!("window.location.replace('{}')", url));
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
