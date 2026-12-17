#!/usr/bin/env python3
"""The Chrome route of the Slack sync: call the Slack API as the user, through the Slack tab
of the "automation Chrome".

The automation Chrome is Google Chrome Beta (in /Applications) with its own profile
(~/cdp-chrome-beta-profile) and a DevTools port on 127.0.0.1:9222. The user signs in to Slack in
it once; the profile remembers the session. Chrome Beta is an application apart from the user's
own Google Chrome: an update of Chrome and its relaunch leave it alone, and the Dock icon of
Chrome and links opened from other applications go to the user's Chrome. Google's updater keeps
Chrome Beta current, and Google's signature lets it read the Keychain item "Chrome Safe
Storage" without asking (Chrome for Testing was tried 2026-12-16: it is not signed by Google,
so macOS asked for the Keychain after each update).

A call runs as JavaScript inside the Slack tab, with the page's own session: the session token
never leaves the page, and this program only gets Slack's answer back.

Run this file by itself to make sure a signed-in Slack tab exists, or to learn what is missing:
    python3 chrome.py

That runs establish_auth(), which does these steps in order:
  1. The automation Chrome does not answer on its DevTools port: start it.
  2. Look at the Slack tabs that are already open, and use the first one whose session works.
  3. A Slack tab whose stored session Slack rejects is signed out for good: close it.
  4. A tab on a sign-in page is left alone: the user may be signing in there.
  5. Only when no Slack tab is left: open a new one. The user signs in there by hand.

The Dock icon (macOS). Chrome Beta's icon looks like the icon of the user's own Chrome.
dock_icon() sends the automation Chrome
a picture of its own to show there: the file DOCK_ICON, in the team skill's
references/assets folder. The picture holds until that Chrome quits. So it is sent to a
Chrome that establish_auth() has just started, whenever this file is run by hand, and by the
watcher of slacksync.py every ten minutes, which covers a Chrome that somebody else started.
Without the picture file nothing is sent.

Safeguards:
  - only the Slack methods in ALLOWED can be called
  - a session that belongs to somebody other than the owner is never used
  - a thread read returns only the fields the sync needs from each message
  - while the sync is switched off (slacksync.py stop) nothing is called, Chrome is not
    started, and no tab is opened or closed: Chrome can be quit and stays quit. Only this
    file, run by hand, still does its steps then
"""
import base64
import fcntl
import json
import os
import socket
import struct
import subprocess
import sys
import time
import urllib.request
from urllib.parse import urlparse

sys.dont_write_bytecode = True  # nothing is written into this folder: see settings.py
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import settings  # noqa: E402  (where the settings and the working files are)

BASE = os.environ.get("CDP_BASE", "http://127.0.0.1:9222")
PROFILE = os.environ.get("CDP_PROFILE", os.path.expanduser("~/cdp-chrome-beta-profile"))
CHROME = "Google Chrome Beta"  # the application the automation Chrome runs as
APP = "https://app.slack.com/client"
WAIT = 20          # seconds to wait for a newly opened Slack tab to load
START_WAIT = 15    # seconds to wait for a newly started Chrome to answer
RETRY_START = 600  # seconds before a failed start of Chrome is tried again
DOCK_ICON = os.path.normpath(os.path.join(  # the picture the automation Chrome shows in the Dock
    os.path.dirname(os.path.abspath(__file__)), "..", "..", "references", "assets",
    "sync-chrome-dock-icon.png"))

ALLOWED = ("auth.test", "conversations.open", "conversations.replies",
           "subscriptions.thread.mark",
           "chat.postMessage", "chat.update",
           # a shared thread: the names of the people who write there, and file uploads
           "users.info", "files.getUploadURLExternal", "files.completeUploadExternal")
# Slack's answers that mean the stored session is dead, not that the call was wrong.
SIGNED_OUT = ("invalid_auth", "not_authed", "token_revoked", "token_expired", "account_inactive")
NO_SESSION = "no_session"  # the page holds no session at all: a sign-in page


def log(*parts):  # slacksync.py replaces this with its own log
    pass


# Runs inside the Slack tab. The token is read and used there and is not part of the answer.
API_JS = r"""(async (method, params) => {
  let cfg = {};
  try { cfg = JSON.parse(localStorage.localConfig_v2 || "{}"); } catch (e) {}
  const teams = cfg.teams || {};
  const team = teams[cfg.lastActiveTeamId] || Object.values(teams)[0];
  if (!team || !team.token) return {ok: false, error: "no_session"};
  const body = new FormData();
  body.append("token", team.token);
  for (const [k, v] of Object.entries(params)) body.append(k, v);
  const stop = new AbortController();
  const timer = setTimeout(() => stop.abort(), 15000);
  try {
    const r = await fetch("/api/" + method,
                          {method: "POST", body, credentials: "include", signal: stop.signal});
    if (r.status === 429)
      return {ok: false, error: "ratelimited", retry_after: Number(r.headers.get("Retry-After")) || 5};
    const d = await r.json();
    if (Array.isArray(d.messages))
      d.messages = d.messages.map(m => ({ts: m.ts, user: m.user, bot_id: m.bot_id,
        subtype: m.subtype, text: m.text, client_msg_id: m.client_msg_id,
        last_read: m.last_read, thread_ts: m.thread_ts, latest_reply: m.latest_reply,
        bot_name: (m.bot_profile && m.bot_profile.name) || m.username,
        files: Array.isArray(m.files) ? m.files.map(f => ({name: f.name})) : undefined}));
    return d;
  } catch (e) {
    return {ok: false, error: "fetch_failed (" + e.name + ")"};
  } finally {
    clearTimeout(timer);
  }
})(%s, %s)"""


def form_value(v):
    if isinstance(v, bool):
        return "true" if v else "false"
    if isinstance(v, (dict, list)):
        return json.dumps(v)
    return str(v)


class Session:
    """One DevTools connection to a tab: a WebSocket, written with the standard library."""

    def __init__(self, ws_url, timeout=30):
        u = urlparse(ws_url)
        self.sock = socket.create_connection((u.hostname, u.port or 80), timeout=timeout)
        key = base64.b64encode(os.urandom(16)).decode()
        # No Origin header: Chrome then accepts the connection whatever its
        # --remote-allow-origins setting is.
        self.sock.sendall((
            "GET %s HTTP/1.1\r\nHost: %s:%s\r\nUpgrade: websocket\r\nConnection: Upgrade\r\n"
            "Sec-WebSocket-Key: %s\r\nSec-WebSocket-Version: 13\r\n\r\n"
            % (u.path, u.hostname, u.port or 80, key)).encode())
        head = b""
        while b"\r\n\r\n" not in head:
            c = self.sock.recv(4096)
            if not c:
                raise RuntimeError("DevTools closed the connection")
            head += c
        head, self.buf = head.split(b"\r\n\r\n", 1)
        if b" 101 " not in head.split(b"\r\n", 1)[0]:
            raise RuntimeError("DevTools refused the connection: %r" % head.split(b"\r\n", 1)[0])
        self.next_id = 0

    def close(self):
        try:
            self.sock.close()
        except OSError:
            pass

    def _send(self, obj):
        payload = json.dumps(obj).encode()
        h = bytearray([0x81])
        n = len(payload)
        if n < 126:
            h.append(0x80 | n)
        elif n < 65536:
            h.append(0x80 | 126)
            h += struct.pack(">H", n)
        else:
            h.append(0x80 | 127)
            h += struct.pack(">Q", n)
        mask = os.urandom(4)
        h += mask
        self.sock.sendall(bytes(h) + bytes(b ^ mask[i % 4] for i, b in enumerate(payload)))

    def _read(self, n):
        while len(self.buf) < n:
            c = self.sock.recv(65536)
            if not c:
                raise RuntimeError("DevTools closed the connection")
            self.buf += c
        out, self.buf = self.buf[:n], self.buf[n:]
        return out

    def _recv(self):
        data = b""
        while True:
            b0, b1 = self._read(2)
            n = b1 & 0x7F
            if n == 126:
                n = struct.unpack(">H", self._read(2))[0]
            elif n == 127:
                n = struct.unpack(">Q", self._read(8))[0]
            part = self._read(n)
            op = b0 & 0x0F
            if op == 8:
                raise RuntimeError("DevTools closed the connection")
            if op in (9, 10):  # ping, pong
                continue
            data += part
            if b0 & 0x80:
                return json.loads(data.decode())

    def call(self, method, params=None):
        self.next_id += 1
        mid = self.next_id
        self._send({"id": mid, "method": method, "params": params or {}})
        while True:
            m = self._recv()
            if m.get("id") == mid:
                if "error" in m:
                    raise RuntimeError("%s failed" % method)
                return m.get("result", {})

    def eval(self, expr):
        """Run JavaScript in the page, wait for its promise, and return its value."""
        r = self.call("Runtime.evaluate",
                      {"expression": expr, "returnByValue": True, "awaitPromise": True})
        if r.get("exceptionDetails"):
            raise RuntimeError("JavaScript error in the page")
        return r.get("result", {}).get("value")


class Browser:
    """The automation Chrome, reached through its DevTools port."""

    def _get(self, path, method="GET", timeout=5):
        req = urllib.request.Request(BASE + path, method=method)
        with urllib.request.urlopen(req, timeout=timeout) as r:
            return r.read()

    def up(self):
        try:
            self._get("/json/version", timeout=2)
            return True
        except Exception:
            return False

    def start(self):
        """Start Chrome with the automation profile, in the background, and wait for its
        DevTools port."""
        u = urlparse(BASE)
        if u.hostname not in ("127.0.0.1", "localhost"):
            return False
        subprocess.run(["open", "-gna", CHROME, "--args",
                        "--remote-debugging-port=%d" % (u.port or 9222),
                        "--remote-allow-origins=*", "--user-data-dir=" + PROFILE,
                        "--no-first-run"], capture_output=True)
        end = time.time() + START_WAIT
        while time.time() < end:
            if self.up():
                return True
            time.sleep(1)
        return self.up()

    def dock(self, png):
        """Show the picture `png` as this Chrome's icon in the Dock (macOS), until this
        Chrome quits. The DevTools command for it is marked experimental (seen working
        2026-12-09, Chrome 159). Its other parameter, a badge text, did not show in the Dock."""
        s = Session(json.loads(self._get("/json/version"))["webSocketDebuggerUrl"], timeout=10)
        try:
            s.call("Browser.setDockTile", {"image": base64.b64encode(png).decode()})
        finally:
            s.close()

    def tabs(self):
        return [{"id": t["id"], "url": t.get("url", ""), "ws": t.get("webSocketDebuggerUrl")}
                for t in json.loads(self._get("/json/list")) if t.get("type") == "page"]

    def open(self, url):
        return json.loads(self._get("/json/new?" + url, method="PUT"))["id"]

    def close(self, tab_id):
        self._get("/json/close/" + tab_id)

    def run(self, tab, method, params):
        """One Slack API call inside the tab."""
        s = Session(tab["ws"])
        try:
            d = s.eval(API_JS % (json.dumps(method),
                                 json.dumps({k: form_value(v) for k, v in params.items()})))
        finally:
            s.close()
        return d if isinstance(d, dict) else {"ok": False, "error": "no answer from the Slack tab"}


def host(url):
    return urlparse(url).hostname or ""


def is_slack(url):
    return host(url) == "slack.com" or host(url).endswith(".slack.com")


def is_app(url):
    """The Slack web client itself, the only place a session can be used from."""
    return host(url) == "app.slack.com"


def _state():
    try:
        with open(settings.state_file("chrome-state.json")) as f:
            return json.load(f)
    except (OSError, ValueError):
        return {}


def _save(state):
    try:
        with open(settings.state_file("chrome-state.json"), "w") as f:
            json.dump(state, f)
    except OSError:
        pass


def probe(b, tab):
    try:
        return b.run(tab, "auth.test", {})
    except Exception as e:
        return {"ok": False, "error": "the tab did not answer (%s)" % e.__class__.__name__}


def survey(b, owner=None, opened=None):
    """Look at the open tabs without changing anything.

    Returns (tab, dead, waiting, problem): the tab to use, or None; the tabs whose stored
    session Slack rejects; whether some tab waits for the user to sign in (a Slack tab that
    is not signed in, or the tab this program opened, wherever a single sign-on took it); and,
    without a tab to use, what is wrong."""
    dead, waiting, problem = [], False, None
    for tab in b.tabs():
        if not is_app(tab["url"]):
            if is_slack(tab["url"]) or tab["id"] == opened:
                waiting = True
            continue
        d = probe(b, tab)
        if d.get("ok"):
            if owner and d.get("user_id") != owner:
                problem = ("the Slack session in the automation Chrome belongs to another "
                           "Slack user, not to the owner (TEAM_SLACK_OWNER)")
                continue
            return tab, dead, waiting, None
        if d.get("error") in SIGNED_OUT:
            dead.append(tab)
        elif d.get("error") == NO_SESSION:
            waiting = True
        else:
            waiting = True
            problem = "Slack did not answer in the automation Chrome: %s" % d.get("error")
    return None, dead, waiting, problem


_dock_said = [None]  # what this process logged last about the Dock icon: said once, not every time


def dock_icon(browser=None):
    """Send the automation Chrome its own picture for the Dock: see "The Dock icon" at the
    top. A Chrome that does not run is not started for it. True when Chrome took the picture.
    Never raises; what happened is logged once, and again only when it changes."""
    try:
        with open(DOCK_ICON, "rb") as f:
            png = f.read()
    except OSError:
        return False  # no picture: the automation Chrome keeps Chrome's icon
    b = browser or Browser()
    try:
        if not b.up():
            return False
        b.dock(png)
        took, said = True, "chrome: the automation Chrome shows its own Dock icon"
    except Exception as e:
        took, said = False, ("chrome: the Dock icon of the automation Chrome could not be set (%s)"
                             % e.__class__.__name__)
    if _dock_said[0] != said:
        _dock_said[0] = said
        log(said)
    return took


SIGN_IN = ("sign in to Slack in the automation Chrome: a Slack tab is open there and waits "
           "for you")


def establish_auth(owner=None, browser=None, force=False):
    """Make sure the automation Chrome has a Slack tab with a working session.

    Returns (tab, problem): the tab to use and None, or None and what the user has to do.
    One process at a time runs this, so two of them never both start Chrome or open a tab."""
    if settings.stopped() and not force:
        return None, settings.SWITCHED_OFF
    b = browser or Browser()
    with open(settings.state_file("chrome.lock"), "a+") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        state = _state()
        started = False
        if not b.up():
            if not force and time.time() - state.get("start_failed", 0) < RETRY_START:
                return None, "the automation Chrome is not running and could not be started"
            log("chrome: the automation Chrome is not running: starting it")
            if not b.start():
                state["start_failed"] = time.time()
                _save(state)
                log("chrome: the automation Chrome did not come up")
                return None, "the automation Chrome is not running and could not be started"
            started = True
        if state.pop("start_failed", None):
            _save(state)
        if started or force:  # a new Chrome has Chrome's icon; by hand: send it in any case
            dock_icon(b)
        tab, dead, waiting, problem = survey(b, owner, state.get("opened"))
        for t in dead:
            log("chrome: closing a signed-out Slack tab")
            try:
                b.close(t["id"])
            except Exception:
                pass
        if tab:
            return tab, None
        if problem:
            return None, problem
        if waiting:
            return None, SIGN_IN
        log("chrome: no Slack tab is open: opening one")
        try:
            opened = b.open(APP)
        except Exception as e:
            return None, "could not open a Slack tab in the automation Chrome (%s)" % e.__class__.__name__
        state["opened"] = opened
        _save(state)
        # A profile that is still signed in loads straight into Slack: wait for that.
        end = time.time() + WAIT
        while True:
            tab, _, _, problem = survey(b, owner, opened)
            if tab:
                return tab, None
            if time.time() >= end:
                return None, problem or SIGN_IN
            time.sleep(1)


def status(owner=None, browser=None):
    """One line on the Chrome route, without starting or changing anything."""
    b = browser or Browser()
    if not b.up():
        return "the automation Chrome is not running"
    tab, dead, waiting, problem = survey(b, owner, _state().get("opened"))
    if tab:
        return "signed in to Slack as the owner"
    if problem:
        return problem
    if dead:
        return "the Slack tab in the automation Chrome is signed out"
    return SIGN_IN if waiting else "no Slack tab is open in the automation Chrome"


def api(method, params, owner=None, browser=None):
    """One Slack API call as the user. Returns Slack's answer, or {"ok": False, "error": ...}.

    The open Slack tab is used directly. Only when that fails for lack of a working session
    does establish_auth() run, once, before the call is tried again."""
    if method not in ALLOWED:
        return {"ok": False, "error": "chrome: the method %s is not allowed" % method}
    if settings.stopped():
        return {"ok": False, "error": "chrome: " + settings.SWITCHED_OFF}
    b = browser or Browser()
    d = None
    for attempt in range(3):
        try:
            tab = next((t for t in b.tabs() if is_app(t["url"])), None)
            d = b.run(tab, method, params) if tab else None
        except Exception:
            d = None
        if d is None or d.get("error") in SIGNED_OUT + (NO_SESSION,):
            tab, problem = establish_auth(owner, b)
            if not tab:
                return {"ok": False, "error": "chrome: " + problem}
            try:
                d = b.run(tab, method, params)
            except Exception as e:
                return {"ok": False, "error": "chrome: the Slack tab did not answer (%s)"
                                              % e.__class__.__name__}
        if d.get("error") != "ratelimited":
            return d
        time.sleep(min(int(d.get("retry_after") or 5), 30))
    return d


def main():
    owner = settings.config().get("owner")
    tab, problem = establish_auth(owner, force=True)
    if tab:
        print("ok: the automation Chrome is signed in to Slack%s"
              % (" as the owner (TEAM_SLACK_OWNER)" if owner else ""))
        if not owner:
            print("but " + settings.no_owner())
        return 0
    print("not ready:", problem)
    return 1


if __name__ == "__main__":
    sys.exit(main())
