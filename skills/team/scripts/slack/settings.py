"""Where the Slack sync finds its settings and keeps its working files.

Settings are the TEAM_SLACK_* lines of the team's .env file: ~/.claude/.env, the file the
team skill's scripts/internal/load-env.sh sources ($TEAM_ENV_FILE names another one):
  TEAM_SLACK_OWNER           Slack user id of the one person whose messages are typed into a
                             pane. Required: without it nothing is read from Slack and, on
                             the chrome route, nothing is sent.
  TEAM_SLACK_CHANNEL         bot route: the id of the channel the threads are in
  TEAM_SLACK_VIA             chrome (the default) | bot: the route for a pane put on Slack
  TEAM_SLACK_KEEP_PREFIX     an owner reply starting with this stays in Slack (default ".")
  TEAM_SLACK_SEPARATOR       what the hourglass reply turns into (default :robot_face:)
  TEAM_SLACK_UNREAD          false: replies are not made to show as unread (chrome route)
  TEAM_SLACK_QUIET           a shared thread: a Slack user id, a blank, and how a message of
                             that user starts that a member is not told of and is not shown
                             (another agent's progress notes), in quotes: 'U0123ABCD > ['
  TEAM_SLACK_READER          a shared thread: the token of a Slack bot that reads the thread's
                             channel (xoxb-...). The program never prints it or writes it to
                             the log. Without it, or where that bot cannot read, a shared
                             thread is read through the owner's session in the automation Chrome
  TEAM_SLACK_EMOJI_WORKING, TEAM_SLACK_EMOJI_WAITING, TEAM_SLACK_EMOJI_ARCHIVED
                             the status emoji on a thread's top message
That file is shell: the team's scripts source it. Here its lines are only read, never run,
so a value is plain text, alone on its line or in single or double quotes.

Working files (the log, the lock files, what the loop guard remembers, what was read of a
shared thread, people's names) are kept in
~/.claude/slack-sync ($SLACKSYNC_STATE names another folder, for tests). Nothing is written
into the folder this program is in: that folder is part of a git repository.
"""
import json
import os
import re

ENV_FILE = os.environ.get("TEAM_ENV_FILE") or os.path.expanduser("~/.claude/.env")
STATE = os.environ.get("SLACKSYNC_STATE") or os.path.expanduser("~/.claude/slack-sync")

DEFAULTS = {
    "via": "chrome",     # the route for a pane that is put on Slack: chrome | bot
    "keep_prefix": ".",  # an owner reply starting with this stays in Slack
    "separator": ":robot_face:",  # what the hourglass reply turns into
    "unread": True,      # chrome route: make a reply show as unread
    "emoji": {
        "working": ":hourglass_flowing_sand:",
        "waiting": ":blob_wave:",
        "archived": ":file_cabinet:",
    },
}

LINE = re.compile(r"^\s*(?:export\s+)?(TEAM_SLACK_[A-Z_]+)=(.*)$")
USER_ID = re.compile(r"^[UW][A-Z0-9]+$")       # the shape of a Slack user id
CHANNEL_ID = re.compile(r"^[CDG][A-Z0-9]+$")   # the shape of a Slack channel id
OFF = ("false", "0", "no", "off")


def state_file(name):
    """The path of a working file, in a folder only the user can read."""
    os.makedirs(STATE, mode=0o700, exist_ok=True)
    return os.path.join(STATE, name)


def unquoted(raw):
    """The value of a KEY=value line the way a shell reads it, for plain and quoted text."""
    raw = raw.strip()
    if raw[:1] in ("'", '"'):
        end = raw.find(raw[0], 1)
        return raw[1:end] if end > 0 else raw[1:]
    return raw.split()[0] if raw else ""  # what follows a blank is a comment


def env_values():
    """The TEAM_SLACK_* lines of the .env file as {name: value}; a later line wins."""
    out = {}
    try:
        with open(ENV_FILE, encoding="utf-8") as f:
            for line in f:
                m = LINE.match(line.rstrip("\r\n"))
                if m:
                    out[m.group(1)] = unquoted(m.group(2))
    except (OSError, UnicodeDecodeError):
        pass
    return out


def config():
    """The settings, with the defaults for what the .env file does not set. "owner" and
    "channel" are present only when the file gives them the shape of a Slack id."""
    cfg = json.loads(json.dumps(DEFAULTS))
    env = env_values()
    if USER_ID.match(env.get("TEAM_SLACK_OWNER", "")):
        cfg["owner"] = env["TEAM_SLACK_OWNER"]
    if CHANNEL_ID.match(env.get("TEAM_SLACK_CHANNEL", "")):
        cfg["channel"] = env["TEAM_SLACK_CHANNEL"]
    for key in ("via", "keep_prefix", "separator"):
        if "TEAM_SLACK_" + key.upper() in env:
            cfg[key] = env["TEAM_SLACK_" + key.upper()]
    if env.get("TEAM_SLACK_READER", "").strip():
        cfg["reader"] = env["TEAM_SLACK_READER"].strip()
    quiet = env.get("TEAM_SLACK_QUIET", "").split(None, 1)
    if len(quiet) == 2 and USER_ID.match(quiet[0]):
        cfg["quiet"] = quiet
    if "TEAM_SLACK_UNREAD" in env:
        cfg["unread"] = env["TEAM_SLACK_UNREAD"].lower() not in OFF
    for status in cfg["emoji"]:
        value = env.get("TEAM_SLACK_EMOJI_" + status.upper())
        if value:
            cfg["emoji"][status] = value
    return cfg


def stopped():
    """True while the owner has switched the sync off: from `slacksync.py stop` until
    `slacksync.py start`. See "Off and on" at the top of slacksync.py. What says so is a
    file among the working files."""
    return os.path.exists(os.path.join(STATE, "stopped"))


SWITCHED_OFF = ("the Slack sync is switched off (slacksync.py stop): switch it on again with "
                "slacksync.py start")
NO_OWNER = "no owner is set: TEAM_SLACK_OWNER in %s must be a Slack user id"


def no_owner():
    """What to tell the user when the .env file names no owner."""
    return NO_OWNER % ENV_FILE
