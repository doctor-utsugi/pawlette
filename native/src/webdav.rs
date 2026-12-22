//! WebDAV client: Godot's HTTPClient has no PROPFIND/MKCOL/MOVE. Each request runs on
//! its own thread, polled like `Jobs`. Paths are relative to the server address.

use std::collections::HashMap;
use std::io::{Read, Write};
use std::sync::Mutex;
use std::sync::atomic::{AtomicI64, Ordering};
use std::thread::JoinHandle;
use std::time::Duration;

use godot::prelude::*;

#[derive(Default)]
struct Entry {
    path: String,
    dir: bool,
    size: i64,
    mtime: i64,
    etag: String,
}

#[derive(Default)]
struct Outcome {
    ok: bool,
    status: i64,
    error: String,
    entries: Vec<Entry>,
    etag: String,
    body: String,
}

impl Outcome {
    fn failed(status: i64, error: String) -> Self {
        Outcome { status, error, ..Default::default() }
    }
}

static DAV_JOBS: Mutex<Option<HashMap<i64, JoinHandle<Outcome>>>> = Mutex::new(None);
static NEXT_DAV_JOB: AtomicI64 = AtomicI64::new(1);
/// One agent per server, so its connections are reused across requests.
static AGENTS: Mutex<Option<HashMap<String, ureq::Agent>>> = Mutex::new(None);

#[derive(GodotClass)]
#[class(init, base = RefCounted)]
struct WebDav {}

#[godot_api]
impl WebDav {
    /// Returns the request id, 0 for an unknown op. Ops and args: check/list/mkcol/delete [path],
    /// get [path, local], put [local, path], move [from, to]; Seafile's API, from the server's
    /// origin: token [] (the reply in "body"), fetch [path?query, token, local or "" for "body"].
    #[func]
    fn start(op: GString, url: GString, user: GString, password: GString, args: PackedStringArray) -> i64 {
        let op = op.to_string();
        if !["check", "list", "get", "put", "mkcol", "delete", "move", "token", "fetch"].contains(&op.as_str()) {
            return 0;
        }
        let base = url.to_string();
        let (user, password) = (user.to_string(), password.to_string());
        let auth = basic_auth(&user, &password);
        let a: Vec<String> = args.as_slice().iter().map(|s| s.to_string()).collect();
        let arg = move |i: usize| a.get(i).cloned().unwrap_or_default();
        let handle = std::thread::spawn(move || {
            let dav = Dav::new(&base, &auth);
            match op.as_str() {
                "check" => dav.propfind(&arg(0), "0"),
                "list" => dav.propfind(&arg(0), "1"),
                "get" => dav.get(&arg(0), &arg(1)),
                "put" => dav.put(&arg(0), &arg(1)),
                "mkcol" => dav.simple("MKCOL", &arg(0), None),
                "delete" => dav.simple("DELETE", &arg(0), None),
                "token" => dav.token(&user, &password),
                "fetch" => dav.fetch(&arg(0), &arg(1), &arg(2)),
                _ => dav.simple("MOVE", &arg(0), Some(&arg(1))),
            }
        });
        let id = NEXT_DAV_JOB.fetch_add(1, Ordering::Relaxed);
        DAV_JOBS.lock().unwrap().get_or_insert_with(Default::default).insert(id, handle);
        id
    }

    #[func]
    fn done(id: i64) -> bool {
        DAV_JOBS.lock().unwrap().as_ref().and_then(|m| m.get(&id)).is_none_or(|h| h.is_finished())
    }

    /// {"ok", "status" (0: unreachable), "error", "entries": [{path, dir, size, mtime, etag}], "etag"}.
    #[func]
    fn take(id: i64) -> VarDictionary {
        let handle = DAV_JOBS.lock().unwrap().as_mut().and_then(|m| m.remove(&id));
        let out = match handle {
            Some(h) => h.join().unwrap_or_else(|_| Outcome::failed(0, "the request crashed".into())),
            None => Outcome::failed(0, "unknown request".into()),
        };
        let mut d = VarDictionary::new();
        d.set("ok", &out.ok.to_variant());
        d.set("status", &out.status.to_variant());
        d.set("error", &GString::from(out.error.as_str()).to_variant());
        d.set("etag", &GString::from(out.etag.as_str()).to_variant());
        d.set("body", &GString::from(out.body.as_str()).to_variant());
        let mut list = VarArray::new();
        for e in out.entries {
            let mut item = VarDictionary::new();
            item.set("path", &GString::from(e.path.as_str()).to_variant());
            item.set("dir", &e.dir.to_variant());
            item.set("size", &e.size.to_variant());
            item.set("mtime", &e.mtime.to_variant());
            item.set("etag", &GString::from(e.etag.as_str()).to_variant());
            list.push(&item.to_variant());
        }
        d.set("entries", &list.to_variant());
        d
    }
}

struct Dav {
    agent: ureq::Agent,
    base: String,
    /// Decoded path part of `base`: the prefix PROPFIND hrefs carry.
    base_path: String,
    auth: String,
}

const PROPFIND_BODY: &str = r#"<?xml version="1.0" encoding="utf-8"?>
<d:propfind xmlns:d="DAV:"><d:prop><d:resourcetype/><d:getcontentlength/><d:getlastmodified/><d:getetag/></d:prop></d:propfind>"#;

impl Dav {
    fn new(base: &str, auth: &str) -> Self {
        let mut base = base.trim().to_string();
        if !base.ends_with('/') {
            base.push('/');
        }
        let after_scheme = base.split_once("://").map(|(_, r)| r).unwrap_or(&base);
        let base_path = after_scheme.find('/').map(|i| decode(&after_scheme[i..])).unwrap_or_else(|| "/".into());
        let agent = AGENTS
            .lock()
            .unwrap()
            .get_or_insert_with(Default::default)
            .entry(base.clone())
            .or_insert_with(|| {
                ureq::AgentBuilder::new()
                    .timeout_connect(Duration::from_secs(15))
                    .timeout_read(Duration::from_secs(120))
                    .timeout_write(Duration::from_secs(120))
                    .redirects(0)
                    .build()
            })
            .clone();
        Dav { agent, base, base_path, auth: auth.to_string() }
    }

    fn url(&self, path: &str) -> String {
        let encoded: Vec<String> = path.split('/').filter(|s| !s.is_empty()).map(encode).collect();
        format!("{}{}", self.base, encoded.join("/"))
    }

    fn request(&self, method: &str, path: &str) -> ureq::Request {
        let mut r = self.agent.request(method, &self.url(path)).set("User-Agent", "Pawlette");
        if !self.auth.is_empty() {
            r = r.set("Authorization", &self.auth);
        }
        r
    }

    fn propfind(&self, path: &str, depth: &str) -> Outcome {
        let mut url_path = path.trim_matches('/').to_string();
        if depth == "1" && !url_path.is_empty() {
            url_path.push('/');  // a folder: some servers redirect without the slash
        }
        let req = self.request("PROPFIND", &url_path).set("Depth", depth).set("Content-Type", "application/xml; charset=utf-8");
        let reply = match req.send_string(PROPFIND_BODY) {
            Ok(r) => r,
            Err(e) => return failure(e),
        };
        let status = reply.status() as i64;
        let mut body = String::new();
        if let Err(e) = reply.into_reader().take(64 * 1024 * 1024).read_to_string(&mut body) {
            return Outcome::failed(status, format!("reading the reply: {e}"));
        }
        if status != 207 {
            return Outcome::failed(status, "not a WebDAV folder".into());
        }
        let wanted = path.trim_matches('/');
        let mut entries = Vec::new();
        for e in parse_multistatus(&body) {
            let Some(rel) = self.relative(&e.path) else { continue };
            if depth == "1" && rel == wanted {
                continue;
            }
            entries.push(Entry { path: rel, ..e });
        }
        Outcome { ok: true, status, entries, ..Default::default() }
    }

    fn relative(&self, href: &str) -> Option<String> {
        let mut p = decode(href);
        if let Some((_, rest)) = p.split_once("://") {
            p = rest.find('/').map(|i| rest[i..].to_string()).unwrap_or_else(|| "/".into());
        }
        let p = if p.ends_with('/') { p } else { format!("{p}/") };
        p.strip_prefix(&self.base_path).map(|r| r.trim_matches('/').to_string())
    }

    fn origin(&self) -> String {
        let (scheme, rest) = self.base.split_once("://").unwrap_or(("https", &self.base));
        format!("{scheme}://{}", rest.split('/').next().unwrap_or_default())
    }

    fn token(&self, user: &str, password: &str) -> Outcome {
        let url = format!("{}/api2/auth-token/", self.origin());
        match self.agent.post(&url).set("User-Agent", "Pawlette").send_form(&[("username", user), ("password", password)]) {
            Ok(r) => {
                let status = r.status() as i64;
                let mut body = String::new();
                let _ = r.into_reader().take(64 * 1024).read_to_string(&mut body);
                Outcome { ok: true, status, body, ..Default::default() }
            }
            Err(e) => failure(e),
        }
    }

    fn fetch(&self, path: &str, token: &str, local: &str) -> Outcome {
        let url = format!("{}/{}", self.origin(), path.trim_start_matches('/'));
        let req = self.agent.get(&url).set("User-Agent", "Pawlette").set("Authorization", &format!("Token {token}"));
        let reply = match req.call() {
            Ok(r) => r,
            Err(e) => return failure(e),
        };
        if local.is_empty() {
            let status = reply.status() as i64;
            let mut body = String::new();
            if let Err(e) = reply.into_reader().take(16 * 1024 * 1024).read_to_string(&mut body) {
                return Outcome::failed(status, format!("reading the reply: {e}"));
            }
            return Outcome { ok: true, status, body, ..Default::default() };
        }
        Self::save(reply, local)
    }

    fn get(&self, path: &str, local: &str) -> Outcome {
        match self.request("GET", path).call() {
            Ok(r) => Self::save(r, local),
            Err(e) => failure(e),
        }
    }

    fn save(reply: ureq::Response, local: &str) -> Outcome {
        let status = reply.status() as i64;
        let etag = tidy_etag(reply.header("ETag").unwrap_or_default());
        let part = format!("{local}.part");
        if let Some(dir) = std::path::Path::new(local).parent() {
            let _ = std::fs::create_dir_all(dir);
        }
        let written = std::fs::File::create(&part).and_then(|mut f| {
            std::io::copy(&mut reply.into_reader(), &mut f)?;
            f.flush()
        });
        if let Err(e) = written.and_then(|_| std::fs::rename(&part, local)) {
            let _ = std::fs::remove_file(&part);
            return Outcome::failed(status, format!("writing {local}: {e}"));
        }
        Outcome { ok: true, status, etag, ..Default::default() }
    }

    fn put(&self, local: &str, path: &str) -> Outcome {
        let file = match std::fs::File::open(local) {
            Ok(f) => f,
            Err(e) => return Outcome::failed(0, format!("reading {local}: {e}")),
        };
        let len = file.metadata().map(|m| m.len()).unwrap_or(0);
        let req = self.request("PUT", path).set("Content-Length", &len.to_string()).set("Content-Type", "application/octet-stream");
        match req.send(file) {
            Ok(r) => Outcome {
                ok: true,
                status: r.status() as i64,
                etag: tidy_etag(r.header("ETag").unwrap_or_default()),
                ..Default::default()
            },
            Err(e) => failure(e),
        }
    }

    fn simple(&self, method: &str, path: &str, to: Option<&str>) -> Outcome {
        let mut req = self.request(method, path);
        if let Some(to) = to {
            req = req.set("Destination", &self.url(to)).set("Overwrite", "F");
        }
        match req.call() {
            Ok(r) => Outcome { ok: true, status: r.status() as i64, ..Default::default() },
            Err(e) => failure(e),
        }
    }
}

fn failure(e: ureq::Error) -> Outcome {
    match e {
        ureq::Error::Status(code, _) => Outcome::failed(code as i64, format!("the server answered {code}")),
        ureq::Error::Transport(t) => Outcome::failed(0, t.to_string()),
    }
}

fn parse_multistatus(xml: &str) -> Vec<Entry> {
    use quick_xml::events::Event;
    let mut reader = quick_xml::Reader::from_str(xml);
    let mut out = Vec::new();
    let mut current: Option<Entry> = None;
    let mut field = String::new();
    loop {
        match reader.read_event() {
            Ok(Event::Start(e)) => {
                let name = String::from_utf8_lossy(e.local_name().as_ref()).to_lowercase();
                match name.as_str() {
                    "response" => current = Some(Entry::default()),
                    "collection" => {
                        if let Some(c) = current.as_mut() {
                            c.dir = true;
                        }
                    }
                    _ => {}
                }
                field = name;
            }
            Ok(Event::Empty(e)) => {
                if e.local_name().as_ref().eq_ignore_ascii_case(b"collection") {
                    if let Some(c) = current.as_mut() {
                        c.dir = true;
                    }
                }
            }
            Ok(Event::Text(t)) => {
                let text = t.unescape().map(|s| s.trim().to_string()).unwrap_or_default();
                if let (Some(c), false) = (current.as_mut(), text.is_empty()) {
                    match field.as_str() {
                        "href" => c.path = text,
                        "getcontentlength" => c.size = text.parse().unwrap_or(0),
                        "getlastmodified" => {
                            c.mtime = httpdate::parse_http_date(&text)
                                .ok()
                                .and_then(|t| t.duration_since(std::time::UNIX_EPOCH).ok())
                                .map(|d| d.as_secs() as i64)
                                .unwrap_or(0)
                        }
                        "getetag" => c.etag = tidy_etag(&text),
                        _ => {}
                    }
                }
            }
            Ok(Event::End(e)) => {
                if e.local_name().as_ref().eq_ignore_ascii_case(b"response") {
                    if let Some(c) = current.take() {
                        if !c.path.is_empty() {
                            out.push(c);
                        }
                    }
                }
                field.clear();
            }
            Ok(Event::Eof) | Err(_) => break,
            _ => {}
        }
    }
    out
}

/// PUT replies quote ETags and listings may not: compare them bare.
fn tidy_etag(raw: &str) -> String {
    raw.trim().trim_start_matches("W/").trim_matches('"').to_string()
}

fn basic_auth(user: &str, password: &str) -> String {
    if user.is_empty() && password.is_empty() {
        return String::new();
    }
    format!("Basic {}", base64(format!("{user}:{password}").as_bytes()))
}

fn base64(bytes: &[u8]) -> String {
    const T: &[u8; 64] = b"ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
    let mut out = String::new();
    for chunk in bytes.chunks(3) {
        let b = [chunk[0], *chunk.get(1).unwrap_or(&0), *chunk.get(2).unwrap_or(&0)];
        let n = (b[0] as u32) << 16 | (b[1] as u32) << 8 | b[2] as u32;
        for i in 0..4 {
            if i <= chunk.len() {
                out.push(T[(n >> (18 - 6 * i) & 63) as usize] as char);
            } else {
                out.push('=');
            }
        }
    }
    out
}

fn encode(segment: &str) -> String {
    let mut out = String::new();
    for b in segment.bytes() {
        if b.is_ascii_alphanumeric() || b"-._~".contains(&b) {
            out.push(b as char);
        } else {
            out.push_str(&format!("%{b:02X}"));
        }
    }
    out
}

fn decode(s: &str) -> String {
    let b = s.as_bytes();
    let mut out = Vec::with_capacity(b.len());
    let mut i = 0;
    while i < b.len() {
        if b[i] == b'%' && i + 2 < b.len() {
            let hex = std::str::from_utf8(&b[i + 1..i + 3]).unwrap_or("");
            if let Ok(v) = u8::from_str_radix(hex, 16) {
                out.push(v);
                i += 3;
                continue;
            }
        }
        out.push(b[i]);
        i += 1;
    }
    String::from_utf8_lossy(&out).into_owned()
}
