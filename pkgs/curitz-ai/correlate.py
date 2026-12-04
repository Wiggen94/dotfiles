"""AI correlation for curitz (Sikt patch; source: ai-tools/sources/alarm-correlate/curitz_patch).

A background thread sends the open cases to the alarm-correlate service whenever they change and long-polls for
the answer; the curses UI only reads the latest answer (no network on the UI thread). READ-ONLY: this module never
touches the Zino session, so nothing is ever written to Zino (or anywhere else).

Config: env CURITZ_CORRELATE_URL (default https://llm.uninett.no), token in ~/.curitz/correlate.key or env
CURITZ_CORRELATE_TOKEN, CURITZ_AI=0 disables it.
"""
from __future__ import annotations

import enum
import hashlib
import ipaddress
import json
import logging
import os
import textwrap
import threading
import time
import urllib.error
import urllib.request
from datetime import datetime, timedelta

log = logging.getLogger(__name__)

BASE_URL = os.environ.get("CURITZ_CORRELATE_URL", "https://llm.uninett.no").rstrip("/")
TOKEN_FILE = os.path.expanduser("~/.curitz/correlate.key")
MAX_CASES = 80
SKIP_STATES = {"ignored", "closed"}
LONG_POLL_S = 20
RETRY_S = 30
RESEND_FAILED_S = 90      # resend unchanged cases when the last answer failed (e.g. after a server restart)
RENAME = {"portstate": "port_state", "bgpos": "bgp_os", "bgpas": "bgp_as", "bfdstate": "bfd_state",
          "bfdaddr": "bfd_addr"}
DROP = {"history", "log"}
STATE_KEYS = ("id", "type", "router", "port", "state", "port_state", "bgp_os", "bfd_state", "reachability",
              "alarm_count")
LETTERS = "ABCDEFGHIJKLMNOPQRSTUVWXYZ"


# ------------------------------------------------------------------ case conversion (pure)

def _jsonable(v):
    if isinstance(v, enum.Enum):
        return v.value
    if isinstance(v, datetime):   # zinolib: naive local time -> explicit offset
        return (v.astimezone() if v.tzinfo is None else v).isoformat(timespec="seconds")
    if isinstance(v, timedelta):
        return int(v.total_seconds())
    if isinstance(v, (ipaddress.IPv4Address, ipaddress.IPv6Address)):
        return str(v)
    if isinstance(v, (str, int, float, bool)) or v is None:
        return v
    return str(v)


def case_to_dict(case) -> dict:
    attrs = getattr(case, "_attrs", None)
    if attrs is None:
        attrs = {k: case.get(k) for k in case.keys()}
    return {RENAME.get(k, k): _jsonable(v) for k, v in attrs.items() if k not in DROP}


def open_cases(cases: dict) -> list[dict]:
    """Not ignored/closed, newest update first, at most MAX_CASES."""
    out = [d for d in (case_to_dict(c) for c in cases.values())
           if str(d.get("state", "")).lower() not in SKIP_STATES]
    out.sort(key=lambda d: str(d.get("updated", "")), reverse=True)
    return out[:MAX_CASES]


def state_key(payload: list[dict]) -> str:
    rows = sorted([str(c.get(k, "")) for k in STATE_KEYS] for c in payload)
    return hashlib.sha256(json.dumps(rows).encode()).hexdigest()[:16]


# ------------------------------------------------------------------ the shared state

class Correlator:
    def __init__(self, base_url: str = BASE_URL, token: str | None = None, http=None):
        self.base_url = base_url
        self.token = token if token is not None else _read_token()
        self.enabled = bool(self.token) and os.environ.get("CURITZ_AI", "1") != "0"
        self.grouping = True                     # 'g' toggles: show a group's cases next to each other
        self._http = http or _http
        self._lock = threading.Lock()
        self._wake = threading.Event()
        self._thread: threading.Thread | None = None
        self._key = None                         # state_key of the newest payload
        self._pending: list[dict] | None = None  # payload not yet sent
        self._view: dict | None = None           # last answer from the service
        self._view_key = None                    # which payload that answer belongs to
        self._error = ""
        self._changed = False
        self._sent: list[dict] | None = None     # last payload sent, for resending after a failed answer
        self._sent_at = 0.0

    # -- called from the UI thread (cheap, no network) --------------------------------------------------------
    def update(self, cases: dict) -> None:
        if not self.enabled:
            return
        try:
            payload = open_cases(cases)
        except Exception:
            log.exception("AI: could not convert cases")
            return
        key = state_key(payload)
        with self._lock:
            if key == self._key:
                return
            self._key, self._pending = key, payload
        if self._thread is None or not self._thread.is_alive():
            self._thread = threading.Thread(target=self._run, name="curitz-ai", daemon=True)
            self._thread.start()
        self._wake.set()

    def changed(self) -> bool:
        """True once after a new answer arrived (the UI then redraws)."""
        with self._lock:
            c, self._changed = self._changed, False
            return c

    def _current(self):
        """(groups, final?) of the latest answer. While the answer for changed cases is on its way (~0.5 s) the
        previous one stays on screen: tags are per case id, so it is still right for the cases it knows, and the
        column does not blink on every Zino state change."""
        with self._lock:
            v = self._view
        if not v:
            return [], False
        if v.get("final") and v["final"].get("groups") is not None:
            return v["final"]["groups"], True
        return (v.get("preliminary") or {}).get("groups") or [], False

    def tags(self) -> dict:
        groups, final = self._current()
        out = {}
        for n, g in enumerate(groups[: len(LETTERS)]):
            tag = LETTERS[n] if final and not is_rules(g) else LETTERS[n].lower() + "?"
            for cid in g.get("case_ids", []):
                out[cid] = tag
        return out

    def tag(self, case_id) -> str:
        return self.tags().get(case_id, "")

    def order(self, ids: list) -> list:
        """Keep curitz's order but pull each group's cases up to its first member."""
        if not self.grouping:
            return ids
        groups, _ = self._current()
        group_of = {cid: n for n, g in enumerate(groups) for cid in g.get("case_ids", [])}
        out, placed = [], set()
        for cid in ids:
            if cid in placed:
                continue
            if cid in group_of:
                members = [m for m in ids if group_of.get(m) == group_of[cid]]
                out.extend(members)
                placed.update(members)
            else:
                out.append(cid)
                placed.add(cid)
        return out

    def header(self) -> str:
        if not self.enabled:
            return "AI: off (no token)" if not self.token else "AI: off"
        with self._lock:
            err, v = self._error, self._view
            has_answer = v is not None and self._key is not None
        if err and not has_answer:
            return f"AI: offline ({err[:40]})"
        if not has_answer:
            return "AI: correlating..."
        groups, final = self._current()
        n = len(groups)
        text = f"AI: {n} group{'s' if n != 1 else ''}" if n else "AI: no correlation"
        if final and (v.get("final") or {}).get("carried"):
            text += " (updating)"            # previous AI answer kept while the new one is computed
        elif not final:
            status = v.get("status")
            text += " (rules; AI " + ("failed)" if status == "error" else f"pending {int(v.get('age_s', 0))}s)")
        if err:
            text += " (offline: showing last answer)"
        return text + ("" if self.grouping else " [ungrouped]")

    def detail(self, case_id, labels: dict, width: int) -> list[str]:
        groups, final = self._current()
        with self._lock:
            v = self._view or {}
        return format_detail(v, groups, final, case_id, labels, width)

    # -- background thread ---------------------------------------------------------------------------------
    def _run(self) -> None:
        fp = None
        while True:
            try:
                with self._lock:
                    pending, key = self._pending, self._key
                    self._pending = None
                if pending is None and self._should_resend():
                    with self._lock:
                        pending, key = self._sent, self._key
                if pending is not None:
                    self._sent, self._sent_at = pending, time.time()
                    view = self._http("POST", f"{self.base_url}/snapshot", self.token,
                                      {"cases": pending, "wait_s": 0}, timeout=30)
                    fp = view.get("fp")
                    self._store(view, key)
                elif fp and self._needs_poll():
                    view = self._http("GET", f"{self.base_url}/snapshot/{fp}?wait_s={LONG_POLL_S}", self.token,
                                      None, timeout=LONG_POLL_S + 15)
                    self._store(view, key)
                else:
                    self._wake.wait(timeout=RESEND_FAILED_S)
                    self._wake.clear()
            except _NotFound:                    # server restarted / evicted: send the cases again
                with self._lock:
                    self._key = None
                fp = None
            except Exception as e:
                with self._lock:
                    self._error = str(e)
                    self._changed = True
                    if self._pending is None and self._key is not None:
                        self._key = None         # make the next update() resend
                log.warning("AI: %s", e)
                self._wake.wait(timeout=RETRY_S)
                self._wake.clear()

    def _should_resend(self) -> bool:
        with self._lock:
            v = self._view
            failed = bool(v) and self._view_key == self._key and v.get("status") in ("error", "superseded")
        return failed and self._sent is not None and time.time() - self._sent_at >= RESEND_FAILED_S

    def _needs_poll(self) -> bool:
        with self._lock:
            v = self._view
            return bool(v) and self._view_key == self._key and v.get("status") in ("preparing", "queued", "running")

    def _store(self, view: dict, key) -> None:
        with self._lock:
            if key != self._key:                 # the cases changed meanwhile; this answer is stale
                return
            self._view, self._view_key, self._error, self._changed = view, key, "", True


def is_rules(group: dict) -> bool:
    """Rule-based group (no LLM confirmation): preliminary, or an AI grouping the service rejected."""
    return group.get("confidence") == "heuristic"


# ------------------------------------------------------------------ detail window text (pure)

def format_detail(view: dict, groups: list, final: bool, case_id, labels: dict, width: int) -> list[str]:
    w = max(40, width - 4)
    lines: list[str] = []

    def add(text, indent=""):
        for ln in textwrap.wrap(str(text), w - len(indent)) or [""]:
            lines.append(indent + ln)

    if not view:
        return ["No AI answer yet (correlating...)."]
    mine = [(n, g) for n, g in enumerate(groups) if case_id in g.get("case_ids", [])]
    if final and view.get("final", {}).get("summary"):
        add(view["final"]["summary"])
        lines.append("")
    if not mine:
        add(f"Case {case_id} is not correlated with other open cases"
            + ("." if final else " (rules only so far; AI answer pending)."))
    for n, g in mine:
        add(f"[{LETTERS[n] if n < len(LETTERS) else n}] {g.get('title', '')}  ({g.get('confidence', '?')})")
        if not final:
            source = "rules (preliminary; AI answer pending)"
        elif is_rules(g):
            source = "rules (the AI did not confirm this grouping)"
        elif (view.get("final") or {}).get("carried"):
            source = "AI (previous answer; updating)"
        else:
            source = "AI"
        add("Source: " + source, "    ")
        for cid in g.get("case_ids", []):
            add(f"{'>' if cid == case_id else '-'} case {cid} {labels.get(cid, '')}".rstrip(), "    ")
        for label, key in (("Cause", "root_cause"), ("Impact", "impact"), ("Next", "next_check")):
            if g.get(key):
                add(f"{label}: {g[key]}", "    ")
        if g.get("planned_work"):
            add("Planned work (RT): " + ", ".join(map(str, g["planned_work"])), "    ")
        for e in g.get("evidence", []):
            add(e, "      ")
    if view.get("unavailable"):
        add("WARNING: lookups unavailable: " + ", ".join(view["unavailable"]))
    if final and view.get("final", {}).get("error"):
        add("WARNING: " + view["final"]["error"])
    lines.append("")
    add("AI suggestion: verify before acting. Nothing is written to Zino.")
    return lines


# ------------------------------------------------------------------ HTTP

class _NotFound(Exception):
    pass


def _read_token() -> str:
    tok = os.environ.get("CURITZ_CORRELATE_TOKEN", "").strip()
    if tok:
        return tok
    try:
        with open(TOKEN_FILE) as f:
            return f.read().strip()
    except OSError:
        return ""


def _http(method: str, url: str, token: str, body, timeout: float) -> dict:
    data = json.dumps(body).encode() if body is not None else None
    req = urllib.request.Request(url, data=data, method=method,
                                 headers={"Authorization": "Bearer " + token, "Content-Type": "application/json"})
    try:
        with urllib.request.urlopen(req, timeout=timeout) as r:
            return json.load(r)
    except urllib.error.HTTPError as e:
        if e.code == 404 and method == "GET":   # the server forgot this snapshot (restart): resend the cases
            raise _NotFound() from None
        raise RuntimeError(f"HTTP {e.code}") from None
    except urllib.error.URLError as e:
        raise RuntimeError(str(e.reason)[:60]) from None


correlator = Correlator()
