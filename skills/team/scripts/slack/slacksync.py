#!/usr/bin/env python3
"""Sync tmux panes running Claude Code with Slack threads.

There are two routes to Slack, chosen by TEAM_SLACK_VIA when a pane is put on Slack (the
settings are lines of the team's .env file: see settings.py next to this file):
  chrome  (the default) the thread is in the owner's Slack DM to themselves, and everything is
          read and written as the owner, through the Slack tab of the automation Chrome (see
          chrome.py next to this file). Nobody else can read or write there.
  bot     the thread is in the channel named by TEAM_SLACK_CHANNEL, read and written by the
          bot whose token is in $SLACK_BOT_TOKEN. Other people can read that channel.

A pane is "linked" when it carries these tmux pane options:
  @slack_channel  channel id
  @slack_via      chrome | bot: the route of this pane's thread (not set means bot)
  @slack_thread   ts of the thread's parent message; ~/.tmux.conf and ~/bin/tmux-mining-team
                  read this option to draw a linked pane's border in red
  @slack_seen     ts of the last thread reply already handled
  @slack_ask      while the hook handles a permission prompt of the pane's session:
                  "wait-PID" until the prompt is taken to the thread, then "open-PID", and
                  the owner's next message in the thread is the answer (PID: that hook)
  @slack_answer   the owner's answer to that prompt: allow | deny | instead
  @slack_status   working | waiting, as last written to the thread's top message
  @slack_title    the top message's title, kept for after the topic badge is cleared
  @slack_rejected Slack user ids already told once that they are ignored
  @slack_reply    "1" while the most recent prompt in the pane came from Slack
  @slack_turn     "1" while a turn of the session itself runs (from a prompt to its Stop)
  @slack_pending  ts of the hourglass reply under the owner's newest message, until the
                  session's answer is posted
  @slack_unread   chrome route: "FIRST LAST TIME", a post of this program (the ts of its
                  first and last message, and when it was made) that the watcher still
                  has to make show as unread
  @slack_topic    the topic the pane held while on Slack; once that topic is finished
                  and the session is not mid-turn, the watcher archives the thread
  @slack_file     the file the link is also kept in, see "A pane that comes back" below

Subcommands:
  on [PANE [FILE]]               put a pane on Slack: create its thread, post the summary
                                 given on stdin as its first reply, link the pane, make
                                 sure the watcher runs (PANE defaults to $TMUX_PANE), and
                                 keep the link in FILE too
  rejoin PANE FILE               put a pane that is not on Slack back on the thread kept
                                 in FILE; does nothing when FILE holds no link
  off [PANE]                     take a pane off Slack: mark its thread archived, unlink it
  status                         linked panes, whether the watcher runs, and whether the
                                 automation Chrome is signed in to Slack
  stop                           stop the watcher (nothing from Slack is typed any more)
                                 until a pane is put on Slack or rejoins its thread
  poll [seconds]                 the watcher: type the owner's thread replies into panes
  ensure                         start the watcher when a pane is on Slack and none runs
                                 (what the timer of slack-launchd.sh runs)
  hook                           Claude Code hook entry point (hook JSON on stdin)
  link PANE CHANNEL THREAD_TS [chrome|bot]
                                 link a pane to an existing thread (route: TEAM_SLACK_VIA)
  unlink PANE                    remove the link, leave the thread as it is

Only a pane with a valid team persona takes part: its @persona option must name a persona
file of the team skill. Without one, nothing is posted from it and nothing is typed into it.
And a pane is put on Slack only while it holds a topic (its @topic option, the team skill's
topic badge): the thread belongs to that topic and is archived when the topic is finished.

A pane that comes back. The pane options end with the pane: a killed pane, a killed tmux
window, a reboot. So `on` also writes the link (channel, thread ts, route) to FILE, a file
the team skill names: it lies in the state folder of the pane's topic, which stands for
the directory, the topic and the member that holds it. When that member comes back in
another pane, the team skill's get-topic.sh runs `rejoin` with the same file, and the new
pane is linked to the same thread, starting after the thread's newest message: what the
owner wrote while no pane was on the thread stays in Slack. A pane that still carries that
thread is taken off it: the thread follows the member, and one thread is never typed into
two panes. The file is removed when the pane is taken off Slack or its thread is archived.

The watcher is kept running: a round that fails is logged and the next one runs, and every
hook of a pane on Slack starts the watcher when none runs, so one that died comes back
with the session's next step. A watcher that dies while every session sits idle has no
such next step: for that, slack-launchd.sh (macOS only) has launchd run `ensure` every 30
seconds. `stop` is the owner's off switch and is respected by the hooks and by that timer:
after it only `on` or `rejoin` starts the watcher again.

The thread's top message is "<emoji> *Persona* `directory:topic`" and nothing more (Slack
shows the persona in bold, and directory and topic as code); the emoji shows whether the
session is busy, waiting for the owner, or archived. A thread reply from the owner is typed
into the pane unless it starts with the keep prefix ("." by default) or with an emoji, which
keeps it in Slack.

What is posted to the thread: the summary when the thread is created, and after that only
the session's reply to a prompt that came from Slack. A reply to a prompt typed in the
terminal is not posted; the owner asks in the thread when they want the status. The status
emoji follows the session either way: busy from a prompt until that turn ends, then waiting.
A helper agent of the session (a subagent) that keeps working in the background after the
turn has ended does not show as busy: the session itself is waiting for the owner then.

When the watcher types an owner's message into the pane it also posts an hourglass as a
reply in the thread, so the owner sees that the message arrived and that the session is at
work. When the session's reply is ready, the hourglass is edited into the robot face
(TEAM_SLACK_SEPARATOR) and the reply is posted below it as a new message. And every reply
or notice of this program ends with a robot face of its own, posted after it. So what this
program wrote stands between two robot faces, and what the owner writes stands between a
robot face and the hourglass. Hourglass and robot face are an emoji and nothing else, which
Slack shows large. There is one hourglass at a time, under the owner's newest message: an
earlier one becomes the robot face when a newer message arrives.

A permission prompt (chrome route only: its text goes to the thread). Claude Code runs the
hook when a prompt opens and goes on showing the prompt in the terminal; the hook may
answer it (seen 2026-12-03, Claude Code 2.1.335). The hook first waits a few seconds, in
which the prompt can be answered at the desk. Then it posts what is asked for to the
thread and waits for the owner's next message there: "yes" or "y" allows; "no" or "n"
denies and stops the turn; anything else denies, stops the turn, and is then typed into the
pane as the owner's message (a text handed to Claude Code with the denial is shown to the
session as a tool's error, which it does not take for the owner's word). Capitals do not
matter. A prompt answered in the terminal meanwhile ends the wait: the hook sees the input
line come back. One prompt at a time is taken to the thread; a second one that opens
meanwhile is left to the terminal.

On the chrome route Slack counts every post of this program as read the moment it is
made, because the owner is its author: the thread would never show as unread, with or
without a mention of the owner (checked 2026-12-02). So after a reply or a notice the
watcher moves the owner's read mark for the thread back to just before that post, which
makes the thread show under "Threads" as unread (TEAM_SLACK_UNREAD=false turns this
off). Slack sends no notification to a phone for it: that only happens for a message
somebody else wrote. See show_unread().

On the chrome route every message in the thread has the owner as its author, also the ones
this program posts. A post of this program that was typed back into its own pane would be
answered, posted and typed again, without end. Three checks, each enough by itself, keep a
post of this program out of the pane:
  1. Shape. Every post of this program starts with an emoji (the hourglass, the robot
     face, the status on the top message) or with the marker, the persona in square brackets
     ("[Fred] ..."). The watcher never types a message that starts with an emoji or with
     the pane's marker. write(), the one function that sends a message, refuses a text of
     any other shape, so the two sides cannot drift apart.
  2. Author. Slack gives a message written in one of its apps a client id; a message sent
     through the API, as every post of this program is, has none. The watcher types only
     messages that have one.
  3. Loop guard. write() remembers the opening of every text it sends to a thread, reduced
     to its letters. The watcher never types a message that opens with the same letters.
So a message the owner writes that starts with an emoji or with the pane's marker is not
typed either; like one that starts with the keep prefix, it stays in Slack.

Safeguards for text coming from Slack:
  - only the owner (TEAM_SLACK_OWNER) is ever typed into a pane; anyone else is told once
    per thread ("nice try, ...") and then ignored in silence; other bots are always ignored
  - without an owner the watcher does not start, and nothing is sent on the chrome route
  - on the chrome route the Slack session must belong to the owner, and only the owner's DM
    to themselves is written to
  - only linked panes can be reached, only while they carry a valid team persona, and only
    while a Claude Code session runs in them, so text can never land in a bare shell
  - typed text always starts with PREFIX, so it cannot trigger Claude Code's "!" shell
    mode or a "/" command
  - control characters are removed before typing
  - text is typed only while the pane shows Claude Code's input line. A permission prompt,
    or any other dialog, takes that line's place on the screen, and keys typed then would
    answer the dialog. The screen is looked at before typing and again before the Enter
  - the bot token comes from $SLACK_BOT_TOKEN and is never written to disk; the owner's
    Slack session stays inside the Chrome tab and never reaches this program

This folder holds the program only. Its settings are in the team's .env file and its working
files (the log, the lock files, what the loop guard remembers) in ~/.claude/slack-sync: see
settings.py.
"""
import fcntl
import hashlib
import json
import os
import re
import signal
import subprocess
import sys
import time
import unicodedata
import urllib.error
import urllib.parse
import urllib.request

sys.dont_write_bytecode = True  # nothing is written into this folder: see settings.py
CODE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, CODE)
import chrome  # noqa: E402  (the chrome route; the file next to this one)
import settings  # noqa: E402  (where the settings and the working files are)

PREFIX = "[via Slack] "
DRYRUN = os.environ.get("SLACKSYNC_DRYRUN") == "1"
SOCKET = os.environ.get("SLACKSYNC_TMUX_SOCKET")  # tests only
MAX_MD = 11000  # Slack caps markdown_text at 12,000 characters


def log(*parts):
    line = time.strftime("%Y-%m-%d %H:%M:%S ") + " ".join(str(p) for p in parts)
    try:
        with open(settings.state_file("sync.log"), "a") as f:
            f.write(line + "\n")
    except OSError:
        pass


chrome.log = log

config = settings.config


# ---------------------------------------------------------------- slack

def api(method, params, post=False, via="bot"):
    if via == "chrome":
        owner = config().get("owner")
        if not owner:  # whose session it has to be is not known: use nobody's
            return {"ok": False, "error": settings.no_owner()}
        return chrome.api(method, params, owner=owner)
    token = os.environ.get("SLACK_BOT_TOKEN")
    if not token:
        return {"ok": False, "error": "no SLACK_BOT_TOKEN in environment"}
    url = "https://slack.com/api/" + method
    headers = {"Authorization": "Bearer " + token}
    data = None
    if post:
        data = json.dumps(params).encode()
        headers["Content-Type"] = "application/json; charset=utf-8"
    else:
        url += "?" + urllib.parse.urlencode(params)
    for _ in range(3):
        try:
            req = urllib.request.Request(url, data=data, headers=headers)
            with urllib.request.urlopen(req, timeout=15) as r:
                return json.load(r)
        except urllib.error.HTTPError as e:
            if e.code == 429:
                time.sleep(int(e.headers.get("Retry-After", "5")))
                continue
            return {"ok": False, "error": "http %s" % e.code}
        except Exception as e:  # network trouble: report, let the caller retry later
            return {"ok": False, "error": "%s" % e.__class__.__name__}
    return {"ok": False, "error": "rate_limited"}


def chunks(text, size=MAX_MD):
    """Split on paragraph boundaries so each piece fits one Slack message."""
    out, cur = [], ""
    for para in text.split("\n\n"):
        while len(para) > size:
            if cur:
                out.append(cur)
                cur = ""
            out.append(para[:size])
            para = para[size:]
        if cur and len(cur) + 2 + len(para) > size:
            out.append(cur)
            cur = para
        else:
            cur = cur + "\n\n" + para if cur else para
    if cur:
        out.append(cur)
    return out


# A line that starts a Markdown block (heading, list, code block, quote, table, rule): it
# only shows as that block when it begins a paragraph of its own.
BLOCK_START = re.compile(r"\s*(#{1,6}\s|```|~~~|[-*+]\s|\d+[.)]\s|>|\||---|\*\*\*|___)")


def marked(mark, piece):
    """The piece with the marker in front: "[Fred] text", or the marker as a paragraph of
    its own when the text opens with a Markdown block, which would otherwise not show as one."""
    if not mark:
        return piece
    return mark + ("\n\n" if BLOCK_START.match(piece) else " ") + piece


def post(pane, channel, thread, markdown, via="bot", mark="", replace=None, sent=None):
    """Post to a thread, in as many messages as the text needs. Every message starts with
    `mark`. With `replace`, the ts of a message this program posted in the thread, the first
    message is written into that one (an edit) instead of being posted; when the edit fails
    it is posted after all. A notice takes the hourglass's place this way. The ts of every
    message written is added to the list `sent`."""
    sent = [] if sent is None else sent
    for piece in chunks(markdown.strip()):
        piece = marked(mark, piece)
        if DRYRUN:
            print("--- would %s %s/%s (%d chars)\n%s" % ("put in place of %s in" % replace if replace
                  else "post to", channel, thread, len(piece), piece))
            replace = None
            continue
        if replace:
            target, replace = replace, None
            d = write(pane, thread, "chat.update",
                      {"channel": channel, "ts": target, "markdown_text": piece}, via)
            if d.get("ok"):
                sent.append(target)
                continue
            log("could not write into the hourglass message:", d.get("error"),
                "- posting a new message instead")
        d = write(pane, thread, "chat.postMessage",
                  {"channel": channel, "thread_ts": thread, "markdown_text": piece}, via)
        if not d.get("ok"):
            log("post markdown failed:", d.get("error"), "- retrying as plain text")
            d = write(pane, thread, "chat.postMessage",
                      {"channel": channel, "thread_ts": thread, "text": piece[:3900]}, via)
            if not d.get("ok"):
                log("post failed:", d.get("error"))
                return False
        if d.get("ts"):
            sent.append(d["ts"])
    return True


def clean(text):
    """Turn Slack's message encoding back into what the person typed."""
    def link(m):
        url, label = m.group(1), m.group(2)
        if not label or label == url or url.endswith("//" + label):
            return label or url
        return "%s (%s)" % (label, url)
    text = re.sub(r"<((?:https?|mailto):[^|>]+)(?:\|([^>]*))?>", link, text or "")
    text = text.replace("&lt;", "<").replace("&gt;", ">").replace("&amp;", "&")
    return text.strip()


def sanitize(text):
    """Remove control characters (escape sequences, ctrl keys); a tab becomes a space."""
    return re.sub(r"[\x00-\x08\x0b-\x1f\x7f]", "", text.replace("\t", " "))


# ----------------------------------------------------------------- tmux

def tmux(*args, stdin=None):
    cmd = ["tmux"] + (["-L", SOCKET] if SOCKET else []) + list(args)
    return subprocess.run(cmd, input=stdin, capture_output=True, text=True)


def pane_opt(pane, name):
    r = tmux("display-message", "-p", "-t", pane, "#{%s}" % name)
    return r.stdout.strip() if r.returncode == 0 else ""


def set_opt(pane, name, value):
    tmux("set-option", "-p", "-t", pane, name, value)


def unset_opt(pane, name):
    tmux("set-option", "-p", "-u", "-t", pane, name)


FIELDS = ["pane_id", "@slack_channel", "@slack_thread", "@slack_seen",
          "@persona", "b:pane_current_path", "@topic", "@slack_status", "@slack_topic",
          "@slack_via", "@slack_unread"]


def linked_panes():
    fmt = "\t".join("#{%s}" % f for f in FIELDS)
    r = tmux("list-panes", "-a", "-F", fmt)
    panes = []
    for line in r.stdout.splitlines():
        p = dict(zip(FIELDS, line.split("\t")))
        if p.get("@slack_channel") and p.get("@slack_thread"):
            panes.append(p)
    return panes


# The personas of the team skill this program is part of (scripts/slack is two folders down).
PERSONA_DIR = os.path.normpath(os.path.join(CODE, "..", "..", "references", "personas"))


def persona_name(pane):
    """The pane's team persona ("Ed" from "[ Ed ]"), or "" unless it names a persona file."""
    name = pane_opt(pane, "@persona").strip("[] ")
    if not re.match(r"^[A-Za-z0-9_-]+$", name):
        return ""
    return name if os.path.isfile(os.path.join(PERSONA_DIR, name + ".md")) else ""


def route(pane):
    """chrome | bot: the route of the pane's thread. A pane linked before the chrome route
    existed carries no @slack_via and is on the bot route."""
    return pane_opt(pane, "@slack_via") or "bot"


NO_PERSONA_MARK = "[slack sync]"  # marker of a post from a pane without a valid persona


def mark_of(pane, via):
    """The marker a reply or a notice from this pane starts with. Only the chrome route needs
    one: there the post is written as the owner. See ours()."""
    if via != "chrome":
        return ""
    name = persona_name(pane)
    return "[%s]" % name if name else NO_PERSONA_MARK


def end_mark(pane, channel, thread, via):
    """Post the robot face that ends a reply or a notice: a message of its own, so the owner
    sees where the text of this program ends and their own next message begins. Returns its
    ts, or "" when it could not be posted."""
    text = config()["separator"]
    if DRYRUN:
        print("--- would end the post in %s/%s with: %s" % (channel, thread, text))
        return ""
    d = write(pane, thread, "chat.postMessage",
              {"channel": channel, "thread_ts": thread, "text": text}, via)
    if not d.get("ok"):
        log("the robot face after a post failed:", d.get("error"))
        return ""
    return d.get("ts") or ""


def say(pane, channel, thread, markdown, replace=None, sent=None):
    """Post a reply or a notice to the pane's thread by the pane's route, with the pane's
    marker, and end it with the robot face. `replace`: see post(). On the chrome route the
    post, robot face included, is then noted for the watcher to make it show as unread.
    The ts of every message written is added to the list `sent`."""
    via = route(pane)
    sent = [] if sent is None else sent
    done = post(pane, channel, thread, markdown, via, mark_of(pane, via), replace, sent)
    if sent:
        end = end_mark(pane, channel, thread, via)
        if end:
            sent.append(end)
    if via == "chrome" and sent and config()["unread"]:
        # An earlier post that still waits for its unread mark stays the first one.
        first = (pane_opt(pane, "@slack_unread").split() or sent)[0]
        set_opt(pane, "@slack_unread", "%s %s %d" % (first, sent[-1], time.time()))
    return done


EMOJI_CODE = re.compile(r":[a-z0-9_+'-]+:")  # how Slack stores an emoji in a message's text


def starts_with_emoji(text):
    """True when the text opens with an emoji, in Slack's ":name:" form or as the character."""
    text = (text or "").lstrip()
    if EMOJI_CODE.match(text):
        return True
    c = text[:1]
    return bool(c) and (unicodedata.category(c) == "So" or 0x1F000 <= ord(c) <= 0x1FAFF)


def own_shape(pane, text):
    """True for a text shaped like a post of this program: see check 1 at the top."""
    return starts_with_emoji(text) or ours(pane, text)


GUARD_LETTERS = 40


def letters(text):
    """The first GUARD_LETTERS letters of a text, with everything that is not a letter left
    out. That is the same for a text this program sent and for what Slack stored of it:
    Slack rewrites Markdown marks, bullets, list numbers, links and emoji, and leaves the
    words. Only the opening is compared because Slack drops some things from the stored text
    altogether (seen 2026-12-02: a table further down in a reply)."""
    text = EMOJI_CODE.sub("", clean(text).lower())
    return "".join(c for c in text if c.isalpha())[:GUARD_LETTERS]


def sent_file(thread):
    return os.path.join(settings.state_file("sent"), re.sub(r"[^0-9.]", "", thread or "") or "none")


def remember(thread, text):
    """Note a text this program sends to a thread, for sent_before()."""
    key = letters(text)
    if not key:
        return
    try:
        os.makedirs(settings.state_file("sent"), exist_ok=True)
        with open(sent_file(thread), "a") as f:
            f.write(hashlib.sha1(key.encode()).hexdigest()[:16] + "\n")
    except OSError as e:
        log("could not note a sent text:", e.__class__.__name__)


def sent_before(thread, text):
    """True when the text opens, letter for letter, like one this program sent to the thread."""
    key = letters(text)
    if not key:
        return False
    try:
        with open(sent_file(thread)) as f:
            return hashlib.sha1(key.encode()).hexdigest()[:16] in f.read().split()
    except OSError:
        return False


def write(pane, thread, method, params, via):
    """Send one message: a new one (chat.postMessage) or an edit (chat.update). Every message
    of this program goes through here. On the chrome route a text that the watcher would not
    know for a post of this program is refused, and every text is remembered for the loop
    guard. `thread` is None for a thread's top message, which the watcher never reads."""
    text = params.get("markdown_text") or params.get("text") or ""
    if via == "chrome":
        if not own_shape(pane, text):
            log("refused to send a message the watcher could take for the owner's:",
                repr(text[:40]))
            return {"ok": False, "error": "not shaped like a post of the sync"}
        if thread:
            remember(thread, text)
    return api(method, params, post=True, via=via)


def placeholder(pane, channel, thread):
    """Post the hourglass reply for a message that is about to be typed into the pane.
    Returns its ts, or "" when it could not be posted: the session's reply is then posted
    without a separator above it."""
    via = route(pane)
    text = config()["emoji"]["working"]
    if DRYRUN:
        print("--- would post the hourglass to %s/%s: %s" % (channel, thread, text))
        return ""
    d = write(pane, thread, "chat.postMessage",
              {"channel": channel, "thread_ts": thread, "text": text}, via)
    if not d.get("ok"):
        log("hourglass reply failed:", d.get("error"))
        return ""
    return d.get("ts") or ""


def ours(pane, text):
    """True when a message on the chrome route is a post of this program, not something the
    owner wrote: it starts with the pane's marker. The persona is taken as the pane carries
    it, without checking that its persona file exists, so that a post is still recognized
    when that file cannot be read."""
    text = (text or "").lstrip()
    name = pane_opt(pane, "@persona").strip("[] ")
    for mark in (name and "[%s]" % name, NO_PERSONA_MARK):
        if mark and text.startswith(mark) and text[len(mark):len(mark) + 1] in ("", " ", "\n"):
            return True
    return False


def separate(pane, channel, thread, ts):
    """Edit the hourglass reply `ts` into the separator: the line between the owner's
    message above it and the session's reply below it."""
    via = route(pane)
    text = config()["separator"]
    if DRYRUN:
        print("--- would turn the hourglass %s in %s/%s into: %s" % (ts, channel, thread, text))
        return True
    d = write(pane, thread, "chat.update", {"channel": channel, "ts": ts, "text": text}, via)
    if not d.get("ok"):
        log("could not turn the hourglass into the separator:", d.get("error"))
    return bool(d.get("ok"))


# What tmux reports as the running command of a pane with a Claude Code session: the
# version number (for example "2.1.333"), or "claude" / "node" for other installs.
CLAUDE_CMD = re.compile(r"^(claude|node|\d+\.\d+\.\d+)$")


def is_claude(pane):
    return bool(CLAUDE_CMD.match(pane_opt(pane, "pane_current_command")))


RULE_LINE = re.compile(r"^\u2500{20,}$")  # the horizontal rule above and below the input line
PROMPT_SIGN = "\u276f"                     # what the input line starts with
DIALOG_SIGNS = ("Do you want to proceed?", "Esc to cancel", "Enter to confirm")
INPUT_REACH = 12  # the input line is among the last lines of the screen that are not empty


def input_line_in(screen):
    """True when a screen of Claude Code shows its input line: a line that starts with the
    prompt sign right under a horizontal rule, near the bottom, with no sign of a dialog
    below it. A permission prompt, or any other dialog, takes the input line's place (seen
    2026-12-03 with Claude Code 2.1.335), and keys typed then go to that dialog."""
    lines = [line.rstrip() for line in screen.splitlines() if line.strip()]
    for i in range(len(lines) - 1, max(0, len(lines) - INPUT_REACH), -1):
        if lines[i].startswith(PROMPT_SIGN) and RULE_LINE.match(lines[i - 1]):
            return not any(sign in line for line in lines[i:] for sign in DIALOG_SIGNS)
    return False


def input_shown(pane):
    """True when the pane shows Claude Code's input line right now."""
    r = tmux("capture-pane", "-p", "-t", pane)
    return r.returncode == 0 and input_line_in(r.stdout)


def inject(pane, text):
    """Type text into the pane and submit it, the way the team scripts do. The Enter is
    pressed only while the pane still shows the input line: a prompt that opened while the
    text was typed would take the Enter for its answer."""
    if pane_opt(pane, "pane_in_mode") == "1":
        tmux("send-keys", "-t", pane, "-X", "cancel")
    text = PREFIX + text
    if "\n" in text:  # bracketed paste keeps the line breaks inside one prompt
        tmux("load-buffer", "-b", "slacksync", "-", stdin=text)
        r = tmux("paste-buffer", "-p", "-d", "-b", "slacksync", "-t", pane)
    else:
        r = tmux("send-keys", "-t", pane, "-l", "--", text)
    if r.returncode != 0:
        return False
    time.sleep(0.4)
    if not input_shown(pane):
        log("inject", pane, "the input line was gone before the Enter: Enter not pressed")
        return False
    return tmux("send-keys", "-t", pane, "Enter").returncode == 0


# --------------------------------------------------------------- status

def title(pane):
    """"*Persona* `directory:topic`", remembered so it survives the topic badge being cleared.

    The directory is the last part of the pane's working directory (the ticket for a team
    pane), the same thing the tmux pane border shows. The tmux window name is not used: the
    user's shell rewrites it on every prompt."""
    persona = pane_opt(pane, "@persona").strip("[] ")
    directory = pane_opt(pane, "b:pane_current_path")
    topic = pane_opt(pane, "@topic")
    kept = pane_opt(pane, "@slack_title")
    if kept and not topic:
        return kept
    if topic and topic != pane_opt(pane, "@slack_topic"):
        set_opt(pane, "@slack_topic", topic)
    place = ":".join(x for x in (directory, topic) if x)
    text = " ".join(x for x in (persona and "*%s*" % persona, place and "`%s`" % place) if x)
    if text != kept:
        set_opt(pane, "@slack_title", text)
    return text


def top_message(pane, status):
    return "%s %s" % (config()["emoji"][status], title(pane))


def set_status(pane, channel, thread, status, force=False):
    """Rewrite the thread's top message when the session's status changes."""
    if pane_opt(pane, "@slack_status") == status and not force:
        return True
    text = top_message(pane, status)
    if DRYRUN:
        print("--- would set top message of %s/%s to: %s" % (channel, thread, text))
        d = {"ok": True}
    else:
        d = write(pane, None, "chat.update", {"channel": channel, "ts": thread, "text": text},
                  route(pane))
    if not d.get("ok"):
        log("status", pane, status, "failed:", d.get("error"))
        return False
    set_opt(pane, "@slack_status", status)
    return True


# ----------------------------------------------------------------- poll

def ts_key(ts):
    return tuple(int(x) for x in ts.split("."))


_poll_error = {}  # pane id -> the read failure last logged for it


def note_error(pid, error):
    """Log a pane's read failure once, not on every round for as long as it lasts."""
    if _poll_error.get(pid) != error:
        _poll_error[pid] = error
        log("poll", pid, "error:", error)


UNREAD_WAIT = 30    # seconds to wait for Slack's own read mark on a post, then give up
UNREAD_STEP = 10    # microseconds between a post and the read mark set before it


def just_before(ts):
    """A Slack ts a little earlier than `ts`, and later than any message before it."""
    sec, _, frac = ts.partition(".")
    n = int(sec) * 1000000 + int((frac + "000000")[:6]) - UNREAD_STEP
    return "%d.%06d" % divmod(n, 1000000)


def show_unread(pane, top, new, owner):
    """Chrome route: make the post noted in @slack_unread show as unread for the owner.

    Slack moves the owner's read mark for the thread onto each message the owner is the
    author of, a moment after it is posted, and a mark set before that moment is
    overwritten (seen 2026-12-02). So this waits until Slack's mark has reached the post's
    last message, then sets it back to just before the first, once. It is not repeated:
    afterwards the mark moves when the owner reads the thread, and that must stand.
    Nothing is marked when the owner wrote in the thread after the post: they have seen it.
    `top` is the thread's top message as Slack returned it, `new` the replies not handled
    yet."""
    pid = pane["pane_id"]
    if not pane.get("@slack_unread"):
        return
    # Read again: a hook may have added a later post since the watcher listed the panes.
    want = pane_opt(pid, "@slack_unread").split()
    if not want:
        return
    try:
        first, last, since = want[0], want[1], float(want[2])
        ts_key(first), ts_key(last)
    except (IndexError, ValueError):
        unset_opt(pid, "@slack_unread")
        return
    if any(m.get("user") == owner and m.get("client_msg_id")
           and ts_key(m["ts"]) > ts_key(last) for m in new):
        unset_opt(pid, "@slack_unread")
        return
    read = (top or {}).get("last_read") or ""
    if not read or ts_key(read) < ts_key(last):
        if time.time() - since > UNREAD_WAIT:
            unset_opt(pid, "@slack_unread")
            log("poll", pid, "Slack's read mark stayed before the post, which counts as "
                "unread already: nothing to mark")
        return
    unset_opt(pid, "@slack_unread")
    d = api("subscriptions.thread.mark",
            {"channel": pane["@slack_channel"], "thread_ts": pane["@slack_thread"],
             "ts": just_before(first), "read": "0"}, post=True, via="chrome")
    if d.get("ok"):
        log("poll", pid, "marked the thread unread from", first)
    else:
        log("poll", pid, "could not mark the thread unread:", d.get("error"))


def hourglass_under(pid, channel, thread):
    """Post the hourglass under the owner's newest message. One that still waits under an
    earlier message becomes the robot face: its message is answered together with this one.
    Returns the new hourglass's ts, or ""."""
    earlier = pane_opt(pid, "@slack_pending")
    mine = placeholder(pid, channel, thread)
    if mine:
        set_opt(pid, "@slack_pending", mine)
        if earlier:
            separate(pid, channel, thread, earlier)
    return mine


def deliver(pid, channel, thread, m, text):
    """Type the owner's message into the pane, with the hourglass under it in the thread."""
    mine = hourglass_under(pid, channel, thread)
    if inject(pid, text):
        log("poll", pid, "delivered message", m["ts"])
    else:
        if mine:
            unset_opt(pid, "@slack_pending")
        say(pid, channel, thread, "Not delivered: could not type into the pane.", replace=mine)
        log("poll", pid, "inject failed")


def ask_open(pane):
    """True while a permission prompt of the pane waits for the owner's answer in the thread:
    @slack_ask is "open-PID" and that hook still runs."""
    state, _, pid = pane_opt(pane, "@slack_ask").partition("-")
    try:
        os.kill(int(pid), 0)
    except (ValueError, OSError):
        if state:
            unset_opt(pane, "@slack_ask")  # its hook is gone
        return False
    return state == "open"


YES, NO = ("yes", "y"), ("no", "n")
ANSWER_WAIT = 15  # seconds for a denied prompt to leave the screen before the text is typed


def answer(pid, channel, thread, m, text):
    """Take the owner's message as the answer to the open permission prompt: "yes" or "y"
    allows, "no" or "n" denies and stops the turn, and anything else denies, stops the turn,
    and is then typed into the pane as the owner's message. Capitals do not matter."""
    word = text.strip().lower()
    if word in YES:
        hourglass_under(pid, channel, thread)  # the session goes on working
        set_opt(pid, "@slack_reply", "1")      # the owner follows in the thread: reply there
        set_opt(pid, "@slack_answer", "allow")
        log("poll", pid, "permission prompt answered in the thread: yes", m["ts"])
    elif word in NO:
        set_opt(pid, "@slack_answer", "deny")
        log("poll", pid, "permission prompt answered in the thread: no", m["ts"])
    else:
        set_opt(pid, "@slack_answer", "instead")
        log("poll", pid, "permission prompt answered in the thread with other words: "
            "denied, the words go to the session", m["ts"])
        end = time.time() + ANSWER_WAIT
        while not input_shown(pid) and time.time() < end:
            time.sleep(0.5)
        if input_shown(pid):
            deliver(pid, channel, thread, m, text)
        else:
            say(pid, channel, thread, "Not delivered: the prompt did not leave the screen. "
                "Look at the terminal.")
            log("poll", pid, "the prompt did not leave the screen after the denial")


def handle(pane, owner, me, keep_prefix="."):
    pid, channel, thread = pane["pane_id"], pane["@slack_channel"], pane["@slack_thread"]
    via = pane.get("@slack_via") or "bot"
    seen = pane["@slack_seen"] or thread
    d = api("conversations.replies",
            {"channel": channel, "ts": thread, "oldest": seen, "limit": 200}, via=via)
    if not d.get("ok"):
        note_error(pid, d.get("error"))
        return
    if _poll_error.pop(pid, None):
        log("poll", pid, "the thread can be read again")
    new = [m for m in d.get("messages", [])
           if m.get("ts") != thread and ts_key(m["ts"]) > ts_key(seen)]
    if via == "chrome":
        show_unread(pane, next((m for m in d.get("messages", []) if m.get("ts") == thread),
                               None), new, owner)
    for m in sorted(new, key=lambda m: ts_key(m["ts"])):
        uid = m.get("user")
        if m.get("bot_id") or uid == me:
            pass  # never answer bots, including ourselves
        elif m.get("subtype") not in (None, "thread_broadcast", "file_share"):
            pass
        elif not uid:
            pass
        elif uid != owner:
            told = pane_opt(pid, "@slack_rejected").split()
            if uid in told:
                log("poll", pid, "ignored message from", uid)
            else:
                say(pid, channel, thread, "nice try, <@%s>, I'm ignoring you" % uid)
                set_opt(pid, "@slack_rejected", " ".join(told + [uid]))
                log("poll", pid, "rejected message from", uid)
        else:
            text = sanitize(clean(m.get("text")))
            written_in_app = bool(m.get("client_msg_id"))
            if not text:
                pass
            elif via == "chrome" and ours(pid, text):
                pass  # check 1: the pane's marker, so a post of this program
            elif starts_with_emoji(text):  # check 1 again, and the owner's own notes
                if written_in_app or via != "chrome":
                    log("poll", pid, "kept in Slack (starts with an emoji)", m["ts"])
            elif keep_prefix and text.startswith(keep_prefix):
                log("poll", pid, "kept in Slack (starts with keep prefix)", m["ts"])
            elif via == "chrome" and not written_in_app:  # check 2
                say(pid, channel, thread, "Not delivered: only a message written in a Slack "
                                          "app is typed into the pane, and this one was not.")
                log("poll", pid, "refused: not written in a Slack app", m["ts"])
            elif via == "chrome" and sent_before(thread, text):  # check 3
                say(pid, channel, thread, "Not delivered: that message is a copy of one the "
                                          "sync posted in this thread.")
                log("poll", pid, "loop guard: a copy of the sync's own post", m["ts"])
            elif not persona_name(pid):
                say(pid, channel, thread, "Not delivered: that pane has no team persona.")
                log("poll", pid, "refused: no valid persona on pane")
            elif not is_claude(pid):
                say(pid, channel, thread, "Not delivered: no Claude Code session is running in that pane.")
                log("poll", pid, "refused: no Claude session in pane")
            elif not input_shown(pid):
                # A permission prompt or another dialog has the input line's place.
                if via == "chrome" and ask_open(pid):
                    answer(pid, channel, thread, m, text)
                else:
                    say(pid, channel, thread, "Not delivered: that pane shows a prompt or a "
                        "dialog instead of its input line. Answer it in the terminal, then "
                        "send this again.")
                    log("poll", pid, "held message (no input line on the screen)")
            else:
                deliver(pid, channel, thread, m, text)
        set_opt(pid, "@slack_seen", m["ts"])


def sweep():
    """Archive the thread of every pane whose topic was finished.

    Finishing a topic clears the pane's @topic. The thread is archived only once the session
    is no longer mid-turn, so the member's closing reply still reaches the thread first."""
    for pane in linked_panes():
        if pane["@slack_topic"] and not pane["@topic"] and pane["@slack_status"] == "waiting":
            log("sweep", pane["pane_id"], "topic", pane["@slack_topic"], "finished: archiving")
            archive(pane["pane_id"])


def poll(interval):
    cfg = config()
    if not cfg.get("owner"):  # nobody's messages may be typed: do not watch at all
        log("watcher not started:", settings.no_owner())
        print("watcher not started:", settings.no_owner())
        return 1
    lock = open(settings.state_file("poller.lock"), "a+")
    try:
        fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
    except OSError:
        print("another watcher is already running")
        return 1
    lock.seek(0)
    lock.truncate()
    lock.write(str(os.getpid()))
    lock.flush()
    log("poll started, interval", interval)
    bot = {}  # holds the bot's own Slack user id once a pane on the bot route needed it
    while True:
        try:
            poll_once(cfg["owner"], cfg["keep_prefix"], bot)
        except Exception as e:  # a round that fails must not end the watcher
            log("poll round failed:", repr(e))
        time.sleep(interval)


def poll_once(owner, keep_prefix, bot):
    """One round of the watcher over every linked pane. A route that does not work (no bot
    token, no signed-in Chrome) does not stop the panes on the other route."""
    for pane in linked_panes():
        pid = pane.get("pane_id")
        try:
            me = None
            if (pane.get("@slack_via") or "bot") == "bot":
                if "id" not in bot:
                    who = api("auth.test", {})
                    if not who.get("ok"):
                        note_error(pid, "bot sign-in failed: %s" % who.get("error"))
                        continue
                    bot["id"] = who.get("user_id")
                me = bot["id"]
            handle(pane, owner, me, keep_prefix)
        except Exception as e:
            log("poll", pid, "exception:", repr(e))
    try:
        sweep()
    except Exception as e:
        log("sweep exception:", repr(e))


# -------------------------------------------------------------- watcher

WATCHER_CMD = [sys.executable, os.path.abspath(__file__), "poll", "5"]


def watcher_running():
    """True while some process holds the watcher lock."""
    with open(settings.state_file("poller.lock"), "a+") as f:
        try:
            fcntl.flock(f, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except OSError:
            return True
        return False


def ensure_watcher(auto=False):
    """Start the watcher as its own detached process unless one already runs.

    `auto`: a hook asks, not a command. The hooks keep the watcher running, but `stop` is the
    owner's off switch: after it only a pane that is put on Slack or that rejoins its
    thread starts the watcher again."""
    stopped = settings.state_file("stopped")
    if auto:
        if os.path.exists(stopped):
            return "stopped"
    else:
        try:
            os.remove(stopped)
        except OSError:
            pass
    if watcher_running():
        return "running"
    out = open(settings.state_file("watcher.out"), "a")
    subprocess.Popen(WATCHER_CMD, stdin=subprocess.DEVNULL, stdout=out, stderr=out,
                     start_new_session=True)
    log("watcher started")
    return "started"


def keep_running():
    """What a timer runs (slack-launchd.sh): start the watcher when a pane is on Slack and no
    watcher runs. Like a hook it respects stop. While no pane is on Slack, or nobody's
    messages may be typed (no owner), there is nothing to keep running."""
    if config().get("owner") and linked_panes() and ensure_watcher(auto=True) == "started":
        log("the timer found no watcher running")
    return 0


def stop():
    try:  # the hooks do not start the watcher again: see ensure_watcher()
        open(settings.state_file("stopped"), "w").close()
    except OSError:
        pass
    if not watcher_running():
        print("watcher is not running")
        return 0
    try:
        with open(settings.state_file("poller.lock")) as f:
            os.kill(int(f.read().strip()), signal.SIGTERM)
    except (OSError, ValueError) as e:
        print("could not stop the watcher:", e)
        return 1
    log("watcher stopped")
    print("watcher stopped")
    return 0


# ------------------------------------------------------------- on / off

def own_dm(owner):
    """(channel id, None) for the owner's Slack DM to themselves, reached through the
    automation Chrome, or (None, what is wrong). Refuses a Slack session of anybody else:
    the DM it would open is then not the owner's own."""
    who = api("auth.test", {}, via="chrome")
    if not who.get("ok"):
        return None, re.sub(r"^chrome: ", "", str(who.get("error")))
    if who.get("user_id") != owner:
        return None, ("the Slack session in the automation Chrome does not belong to the "
                      "owner (TEAM_SLACK_OWNER): sign in there as the owner")
    dm = api("conversations.open", {"users": owner}, via="chrome")
    channel = (dm.get("channel") or {}).get("id") if dm.get("ok") else None
    if not channel or not channel.startswith("D"):
        return None, "Slack did not open the owner's DM to themselves (%s)" % dm.get("error")
    return channel, None


# A thread belongs to the topic the pane holds (@topic, the team skill's topic badge): it is
# archived when that topic is finished, see sweep(). A pane without a topic would get a thread
# that nothing ever closes, so it is not put on Slack.
NO_TOPIC = ("refused: this pane holds no topic. Slack sync is per topic, so that the thread is "
            "closed when the topic is finished. Start a topic first (topic/start-topic.sh), "
            "then ask again.")


def read_link(path):
    """(channel, thread, route) from the file a link is kept in, or None when it holds none."""
    try:
        with open(path) as f:
            parts = f.read().split()
    except (OSError, TypeError, ValueError):
        return None
    if (len(parts) != 3 or not settings.CHANNEL_ID.match(parts[0])
            or not re.fullmatch(r"\d+\.\d+", parts[1]) or parts[2] not in ("chrome", "bot")):
        return None
    return tuple(parts)


def keep_link(pane, path):
    """Write a linked pane's channel, thread and route to `path` too, and remember the path
    on the pane. See "A pane that comes back" at the top."""
    if not path:
        return
    try:
        with open(path, "w") as f:
            f.write("%s %s %s\n" % (pane_opt(pane, "@slack_channel"),
                                    pane_opt(pane, "@slack_thread"), route(pane)))
    except OSError as e:
        log("keep", pane, "could not write", path, repr(e))
        print("warning: the link could not be written to %s (%s): this pane will not be put "
              "back on its thread when it comes back" % (path, e.__class__.__name__))
        return
    set_opt(pane, "@slack_file", path)


def on(pane, summary, keep=None):
    if not pane:
        print("refused: not inside a tmux pane")
        return 1
    if not persona_name(pane):
        print("refused: this pane has no valid team persona. Slack sync works only for a "
              "team member started with /team <Name>.")
        return 1
    if pane_opt(pane, "@slack_thread"):
        keep_link(pane, keep)
        print("already on Slack: channel %s thread %s; watcher %s"
              % (pane_opt(pane, "@slack_channel"), pane_opt(pane, "@slack_thread"), ensure_watcher()))
        return 0
    if not pane_opt(pane, "@topic"):
        print(NO_TOPIC)
        return 1
    summary = (summary or "").strip()
    if not summary:
        print("refused: give a concise summary on stdin - what the topic is and where it "
              "stands. It becomes the first message in the thread.")
        return 1
    cfg = config()
    via, owner = cfg.get("via"), cfg.get("owner")
    if not owner:
        print("refused: %s" % settings.no_owner())
        return 1
    if via not in ("chrome", "bot"):
        print("refused: TEAM_SLACK_VIA in %s must be \"chrome\" or \"bot\"" % settings.ENV_FILE)
        return 1
    if via == "chrome":
        channel, problem = own_dm(owner)
        if not channel:
            print("could not put this pane on Slack: %s. Then ask again." % problem)
            return 1
        where = "the owner's Slack DM to themselves"
    else:
        channel = cfg.get("channel")
        if not channel:
            print("refused: the bot route needs TEAM_SLACK_CHANNEL, a Slack channel id, in %s"
                  % settings.ENV_FILE)
            return 1
        where = "channel %s" % channel
    text = top_message(pane, "working")
    d = write(pane, None, "chat.postMessage", {"channel": channel, "text": text}, via)
    if not d.get("ok"):
        print("could not create the thread:", d.get("error"))
        return 1
    set_opt(pane, "@slack_via", via)
    set_opt(pane, "@slack_channel", channel)
    set_opt(pane, "@slack_thread", d["ts"])
    set_opt(pane, "@slack_seen", d["ts"])
    set_opt(pane, "@slack_status", "working")
    keep_link(pane, keep)
    log("on", pane, channel, d["ts"])
    if not say(pane, channel, d["ts"], summary):
        print("warning: the thread exists but the summary could not be posted")
    print("on Slack: new thread \"%s\" in %s; watcher %s" % (text, where, ensure_watcher()))
    print("The user's replies in that thread arrive here starting with \"%s\". Only your "
          "reply to such a message is posted to the thread; replies to what the user types "
          "in the pane are not." % PREFIX.strip())
    return 0


def off(pane):
    if not pane:
        print("refused: not inside a tmux pane")
        return 1
    return archive(pane)


# ----------------------------------------------------------------- hook

def last_reply_from_transcript(path):
    """Final assistant text of the turn: the text blocks after the last user entry."""
    try:
        with open(path, "rb") as f:
            f.seek(0, 2)
            f.seek(max(0, f.tell() - 3_000_000))
            lines = f.read().decode("utf-8", "replace").splitlines()
    except OSError:
        return None
    parts = []
    for line in reversed(lines):
        try:
            d = json.loads(line)
        except ValueError:
            continue
        if d.get("isSidechain") or d.get("type") not in ("user", "assistant"):
            continue
        if d["type"] == "user":
            break
        content = (d.get("message") or {}).get("content")
        if isinstance(content, list):
            texts = [b.get("text", "") for b in content
                     if isinstance(b, dict) and b.get("type") == "text"]
            if texts:
                parts.append("\n\n".join(texts))
    return "\n\n".join(reversed(parts)).strip() or None


# Prompts that reach a session without the owner typing them. Claude Code fires
# UserPromptSubmit for these too, also in the middle of a turn (seen 2026-12-02: a finished
# background task arrived as "<task-notification>..." during a turn that a Slack message
# had started, and the reply to that Slack message was then not posted).
NOTICE = re.compile(r"<[a-z][a-z0-9_-]*[\s>]")   # written by Claude Code itself
TEAM_STAMP = re.compile(r"\[ ([A-Za-z0-9_-]+) \] ")  # "[ Joe ] ...": the team skill's send-message.sh


def typed_in_terminal(prompt):
    """False for a prompt nobody typed: a Claude Code notice or a team member's message.
    Such a prompt does not change whether the turn's reply is posted to the thread."""
    if NOTICE.match(prompt):
        return False
    m = TEAM_STAMP.match(prompt)
    if m and os.path.isfile(os.path.join(PERSONA_DIR, m.group(1) + ".md")):
        return False
    return True


ASK_GRACE = 6     # seconds a permission prompt may stand before it is taken to the thread
ASK_WAIT = 540    # seconds to wait for the owner's answer there (the hook may run 600)
ASK_MAX = 600     # characters of what is asked for that are shown in the thread
DECISION_OUT = None  # where the answer to a prompt is written: Claude Code reads the hook's output


def asked_for(d):
    """What a permission prompt asks for, as a notice for the thread."""
    given = d.get("tool_input")
    given = given if isinstance(given, dict) else {}
    what = (given.get("command") or given.get("file_path") or given.get("url")
            or json.dumps(given, ensure_ascii=False))
    what = sanitize(str(what)).replace("```", "'''")
    if len(what) > ASK_MAX:
        what = what[:ASK_MAX] + " ..."
    return (":warning: Permission needed for %s%s:\n\n```\n%s\n```\n\nReply **yes** or **no**, "
            "or write what to do instead."
            % (d.get("tool_name") or "a tool", " (a helper agent asks)" if d.get("agent_id") else "",
               what))


def decide(behavior, **more):
    """Answer the permission prompt for the owner."""
    out = DECISION_OUT or sys.__stdout__
    out.write(json.dumps({"hookSpecificOutput": {
        "hookEventName": "PermissionRequest", "decision": dict(more, behavior=behavior)}}))
    out.flush()


def ask(pane, channel, thread, d):
    """A permission prompt opened in the pane: take it to the thread and answer it with what
    the owner writes there. See "A permission prompt" at the top."""
    ask_open(pane)  # forgets a prompt whose hook is gone
    if pane_opt(pane, "@slack_ask"):
        log("hook", pane, "another permission prompt is being handled: this one is left to "
            "the terminal")
        return
    mine = "wait-%d" % os.getpid()
    set_opt(pane, "@slack_ask", mine)
    unset_opt(pane, "@slack_answer")
    try:
        seen, end = False, time.time() + ASK_GRACE
        while time.time() < end:
            time.sleep(0.5)
            if not input_shown(pane):
                seen = True
            elif seen:
                return  # the prompt was on the screen and is gone: answered at the desk
        if input_shown(pane):
            return  # no prompt on the screen
        notice, sent = asked_for(d), []
        say(pane, channel, thread, notice, sent=sent)
        set_status(pane, channel, thread, "waiting")
        mine = "open-%d" % os.getpid()
        set_opt(pane, "@slack_ask", mine)
        log("hook", pane, "permission prompt taken to the thread:", d.get("tool_name"))
        got, gone = "", 0
        end = time.time() + ASK_WAIT
        while time.time() < end:
            got = pane_opt(pane, "@slack_answer")
            gone = gone + 1 if input_shown(pane) else 0
            if got or gone >= 2:  # answered in the thread, or the prompt left the screen
                break
            time.sleep(1)
        if got == "allow":
            log("hook", pane, "permission prompt: allowed from the thread")
            decide("allow")
        elif got in ("deny", "instead"):
            # A turn stopped by a denial ends without a Stop event (seen 2026-12-03).
            unset_opt(pane, "@slack_turn")
            log("hook", pane, "permission prompt: denied from the thread")
            decide("deny", message="The user denied this from Slack.", interrupt=True)
            if got == "deny":
                pending = pane_opt(pane, "@slack_pending")
                unset_opt(pane, "@slack_pending")
                unset_opt(pane, "@slack_reply")
                say(pane, channel, thread, "Not run: you said no. The session has stopped and "
                    "waits for your next message.", replace=pending or None)
        elif sent:
            how = ("Answered in the terminal." if gone >= 2 else
                   "No answer here in time: the prompt still waits in the terminal.")
            via = route(pane)
            write(pane, thread, "chat.update", {"channel": channel, "ts": sent[0], "markdown_text":
                  marked(mark_of(pane, via), notice + "\n\n_" + how + "_")}, via)
            log("hook", pane, "permission prompt:", how)
    finally:
        if pane_opt(pane, "@slack_ask") == mine:
            unset_opt(pane, "@slack_ask")
        unset_opt(pane, "@slack_answer")


def hook():
    pane = os.environ.get("TMUX_PANE")
    if not pane:
        return 0
    channel, thread = pane_opt(pane, "@slack_channel"), pane_opt(pane, "@slack_thread")
    if not (channel and thread) or not persona_name(pane):
        return 0
    ensure_watcher(auto=True)  # a watcher that died comes back with the session's next step
    try:
        d = json.load(sys.stdin)
    except ValueError:
        d = {}
    event = d.get("hook_event_name", "")
    # Claude Code names the agent on an event that comes from a helper agent (a subagent)
    # inside the session; an event of the session itself has no agent_id (seen 2026-12-03).
    helper = bool(d.get("agent_id"))
    from_slack = pane_opt(pane, "@slack_reply") == "1"
    if event == "Stop":
        unset_opt(pane, "@slack_reply")
        unset_opt(pane, "@slack_turn")
        if from_slack:
            # A Stop of a turn that no Slack message started leaves the hourglass alone:
            # the message it stands for may still wait in the session's input queue.
            pending = pane_opt(pane, "@slack_pending")
            unset_opt(pane, "@slack_pending")
            text = d.get("last_assistant_message")
            if not isinstance(text, str) or not text.strip():
                text = last_reply_from_transcript(d.get("transcript_path") or "")
            if text:
                if pending:
                    separate(pane, channel, thread, pending)
                say(pane, channel, thread, text)
                log("hook", pane, "posted reply,", len(text), "chars")
            else:
                log("hook", pane, "Stop with no reply text found")
                if pending:
                    say(pane, channel, thread, "The turn ended without a reply.", replace=pending)
        set_status(pane, channel, thread, "waiting")
    elif event == "PermissionRequest":
        if route(pane) == "chrome":
            ask(pane, channel, thread, d)
    elif event == "Notification":
        if d.get("notification_type") == "permission_prompt" or "permission" in (d.get("message") or ""):
            # A prompt that the hook takes to the thread itself gets its notice there, see ask().
            if from_slack and not pane_opt(pane, "@slack_ask"):
                say(pane, channel, thread, ":warning: Waiting for you in the terminal: %s"
                     % (d.get("message") or "permission needed"))
                log("hook", pane, "posted permission notice")
            set_status(pane, channel, thread, "waiting")
    else:  # PostToolUse, PostToolUseFailure, PermissionDenied, UserPromptSubmit
        if event == "UserPromptSubmit":  # the most recent prompt decides whether to post
            set_opt(pane, "@slack_turn", "1")
            prompt = (d.get("prompt") or "").lstrip()
            if prompt.startswith(PREFIX.strip()):
                set_opt(pane, "@slack_reply", "1")
            elif from_slack and typed_in_terminal(prompt):
                unset_opt(pane, "@slack_reply")
                pending = pane_opt(pane, "@slack_pending")
                if pending:
                    unset_opt(pane, "@slack_pending")
                    say(pane, channel, thread, "Answered in the terminal: a prompt typed there "
                        "came after your message.", replace=pending)
                log("hook", pane, "a prompt typed in the terminal followed the Slack message:"
                    " the reply will not be posted")
        # A helper agent can go on working in the background after the session's turn has
        # ended (seen 2026-12-03: the top message went back to busy while the session waited
        # for the owner). Its events count as busy only while a turn of the session runs.
        if not helper or pane_opt(pane, "@slack_turn") == "1":
            set_status(pane, channel, thread, "working")
    return 0


# ------------------------------------------------------------------ cli

def attach(pane, channel, thread, via):
    """Link a pane to an existing thread, starting after the thread's newest message.
    Returns what is wrong, or None when the pane is linked."""
    if not pane_opt(pane, "@topic"):
        return NO_TOPIC
    if via not in ("chrome", "bot"):
        return "the route must be \"chrome\" or \"bot\""
    d = api("conversations.replies", {"channel": channel, "ts": thread, "limit": 200}, via=via)
    if not d.get("ok"):
        return "cannot read thread: %s" % d.get("error")
    latest = max((m["ts"] for m in d.get("messages", [])), key=ts_key, default=thread)
    set_opt(pane, "@slack_via", via)
    set_opt(pane, "@slack_channel", channel)
    set_opt(pane, "@slack_thread", thread)
    set_opt(pane, "@slack_seen", latest)
    log("linked", pane, channel, thread)
    return None


def link(pane, channel, thread, via=None):
    problem = attach(pane, channel, thread, via or config().get("via"))
    if problem:
        print(problem)
        return 1
    print("linked %s to %s thread %s (ignoring replies up to %s)"
          % (pane, channel, thread, pane_opt(pane, "@slack_seen")))
    return 0


def rejoin(pane, path):
    """Put a pane that is not on Slack back on the thread kept in `path`: see "A pane that
    comes back" at the top. Does nothing, and says nothing, for a pane that is on Slack
    already or a file that holds no link."""
    if not pane:
        print("refused: not inside a tmux pane")
        return 1
    if pane_opt(pane, "@slack_thread"):
        return 0
    kept = read_link(path)
    if not kept:
        return 0
    channel, thread, via = kept
    problem = (None if persona_name(pane) else "this pane has no valid team persona")
    problem = problem or attach(pane, channel, thread, via)
    if problem:
        log("rejoin", pane, "failed:", problem)
        print("not back on Slack: %s. The thread this topic was on is kept; run "
              "topic/get-topic.sh again once that is solved." % problem.rstrip("."))
        return 1
    for other in linked_panes():  # the thread follows the member: no second pane keeps it
        if (other["pane_id"] != pane and other["@slack_thread"] == thread
                and other["@slack_channel"] == channel):
            unlink(other["pane_id"], moved=True)
    set_opt(pane, "@slack_file", path)
    set_status(pane, channel, thread, "working", force=True)
    log("rejoined", pane, channel, thread)
    print("back on Slack: this pane is on its topic's Slack thread again; watcher %s. What the "
          "user writes in that thread arrives here starting with \"%s\", and only your reply "
          "to such a message is posted there. What the user wrote there while no pane was on "
          "the thread stays in Slack." % (ensure_watcher(), PREFIX.strip()))
    return 0


def unlink(pane, moved=False):
    """Remove a pane's link. `moved`: its thread goes on in another pane, so what belongs to
    the thread stays: the loop guard's memory and the file the link is kept in."""
    kept = pane_opt(pane, "@slack_file")
    here = (pane_opt(pane, "@slack_channel"), pane_opt(pane, "@slack_thread"))
    if not moved:
        try:
            os.remove(sent_file(pane_opt(pane, "@slack_thread")))
        except OSError:
            pass
        if kept and (read_link(kept) or ())[:2] == here:  # not a file of another thread
            try:
                os.remove(kept)
            except OSError:
                pass
    for name in ("@slack_channel", "@slack_via", "@slack_thread", "@slack_seen", "@slack_ask",
                 "@slack_file",
                 "@slack_answer",
                 "@slack_status", "@slack_title", "@slack_rejected", "@slack_reply",
                 "@slack_topic", "@slack_pending", "@slack_unread", "@slack_turn"):
        unset_opt(pane, name)
    log("unlinked", pane)
    return 0


def archive(pane):
    channel, thread = pane_opt(pane, "@slack_channel"), pane_opt(pane, "@slack_thread")
    if not (channel and thread):
        print("pane %s is not linked" % pane)
        return 1
    if not set_status(pane, channel, thread, "archived"):
        print("could not update the thread's top message; pane left linked")
        return 1
    log("archived", pane, channel, thread)
    unlink(pane)
    print("off Slack: thread %s in channel %s marked archived; pane unlinked" % (thread, channel))
    return 0


def status():
    print("watcher: %s" % ("running" if watcher_running() else "not running"))
    panes = linked_panes()
    cfg = config()
    if not cfg.get("owner"):
        print(settings.no_owner())
    elif cfg.get("via") == "chrome" or any(p["@slack_via"] == "chrome" for p in panes):
        print("chrome route: %s" % chrome.status(cfg.get("owner")))
    if not panes:
        print("no linked panes")
    for p in panes:
        print("%s  %s %s %s  status=%s via=%s channel=%s thread=%s seen=%s" % (
            p["pane_id"], p["@persona"], p["b:pane_current_path"], p["@topic"], p["@slack_status"] or "-",
            p["@slack_via"] or "bot",
            p["@slack_channel"], p["@slack_thread"], p["@slack_seen"]))
    return 0


def main(argv):
    cmd = argv[1] if len(argv) > 1 else ""
    here = os.environ.get("TMUX_PANE", "")
    if cmd == "on" and len(argv) in (2, 3, 4):
        summary = "" if sys.stdin.isatty() else sys.stdin.read()
        return on(argv[2] if len(argv) > 2 else here, summary, argv[3] if len(argv) == 4 else None)
    if cmd == "rejoin" and len(argv) == 4:
        return rejoin(argv[2], argv[3])
    if cmd == "off" and len(argv) in (2, 3):
        return off(argv[2] if len(argv) == 3 else here)
    if cmd == "stop":
        return stop()
    if cmd == "ensure" and len(argv) == 2:
        return keep_running()
    if cmd == "poll":
        return poll(float(argv[2]) if len(argv) > 2 else 5)
    if cmd == "hook":
        try:  # a failure is written to the log, not into the Claude Code session
            sys.stderr = open(settings.state_file("sync.log"), "a")
        except OSError:
            pass
        # Claude Code reads what the hook prints. Only decide() may answer it.
        sys.stdout = open(os.devnull, "w")
        return hook()
    if cmd == "link" and len(argv) in (5, 6):
        return link(argv[2], argv[3], argv[4], argv[5] if len(argv) == 6 else None)
    if cmd == "unlink" and len(argv) == 3:
        return unlink(argv[2])
    if cmd == "status":
        return status()
    print(__doc__)
    return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv))
