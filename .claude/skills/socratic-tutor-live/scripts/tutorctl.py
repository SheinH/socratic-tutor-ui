#!/usr/bin/env python3
"""tutorctl: the only way the tutor (Claude) talks to the Tutor app.

Files per topic, in <root>/<slug>/:
  state.json   dashboard snapshot, rewritten whole        (tutor -> app)
  feed.jsonl   tutor messages, append-only                 (tutor -> app)
  inbox.jsonl  learner answers and commands, append-only   (app -> tutor)
  .cursor      number of inbox lines the tutor has read
  progress.md  the current lesson's progress document     (tutor writes, any time)
  lesson.json  the current lesson's number and title       (app)
  lessons/NN/  an earlier lesson: its progress.md, lesson.json, chat and final state.json

Commands:
  init  <slug> --topic T   create the folder (no-op if it exists)
  state <slug> [--file F]  state JSON object -> state.json (atomic)
  post  <slug> [--file F]  message object or array -> feed.jsonl
                           JSON comes from --file F (deleted after), --json STR, or stdin
  pull  <slug>             print unread inbox entries as JSON lines, mark read
  wait  <slug> [--timeout S]  block until there is unread input, then pull
  ls                       list topics
  history [slug]           list every lesson's progress document (all topics, or one)

Root is $TUTOR_ROOT or ./tutor.
"""
import argparse, json, os, sys, tempfile, time
from datetime import datetime, timezone

ROOT = os.environ.get("TUTOR_ROOT", os.path.join(os.getcwd(), "tutor"))
PHASES = {"diagnostic", "teaching", "review", "assessment", "complete"}
KINDS = {"text", "question", "feedback"}


def now():
    return datetime.now(timezone.utc).isoformat(timespec="milliseconds").replace("+00:00", "Z")


def die(msg):
    print(f"tutorctl: {msg}", file=sys.stderr)
    sys.exit(1)


def topic_dir(slug, must_exist=True):
    d = os.path.join(ROOT, slug)
    if must_exist and not os.path.isdir(d):
        die(f"no topic '{slug}' in {ROOT} (run init first)")
    return d


def write_atomic(path, text):
    fd, tmp = tempfile.mkstemp(dir=os.path.dirname(path), prefix=".tmp-")
    with os.fdopen(fd, "w") as f:
        f.write(text)
    os.replace(tmp, path)


def read_lines(path):
    if not os.path.exists(path):
        return []
    with open(path) as f:
        return [json.loads(l) for l in f if l.strip()]


def read_input_json(a):
    """JSON from --json, from --file (deleted after reading), or from stdin."""
    if getattr(a, "json", None):
        raw = a.json
    elif getattr(a, "file", None):
        with open(a.file) as f:
            raw = f.read()
        os.remove(a.file)
    else:
        raw = sys.stdin.read()
    try:
        return json.loads(raw)
    except json.JSONDecodeError as e:
        die(f"stdin is not valid JSON: {e}")


def cmd_init(a):
    d = topic_dir(a.slug, must_exist=False)
    os.makedirs(d, exist_ok=True)
    for name in ("feed.jsonl", "inbox.jsonl"):
        open(os.path.join(d, name), "a").close()
    sp = os.path.join(d, "state.json")
    if not os.path.exists(sp):
        write_atomic(sp, json.dumps({
            "topic": a.topic or a.slug, "phase": "diagnostic", "target": 4,
            "current": None, "updatedAt": now(), "stats": {"asked": 0, "correct": 0},
            "subskills": [], "log": [], "misconceptions": []}, indent=2))
    print(d)


def cmd_state(a):
    d = topic_dir(a.slug)
    s = read_input_json(a)
    if not isinstance(s, dict) or "topic" not in s or not isinstance(s.get("subskills"), list):
        die("state needs at least 'topic' and a 'subskills' list")
    if s.get("phase") and s["phase"] not in PHASES:
        die(f"phase must be one of {sorted(PHASES)}")
    for sk in s["subskills"]:
        if not {"id", "name", "level"} <= sk.keys() or not 0 <= sk["level"] <= 5:
            die(f"bad subskill (needs id, name, level 0-5): {sk}")
    s["log"] = s.get("log", [])[-30:]
    s["updatedAt"] = now()
    write_atomic(os.path.join(d, "state.json"), json.dumps(s, indent=2, ensure_ascii=False))
    print("state ok")


LAYOUT_NODES = {"vstack", "hstack", "section", "disclosure"}
NODE_TYPES = LAYOUT_NODES | {"divider", "text", "code", "grid", "html", "picker", "segmented", "radio",
                             "multi", "toggle", "textfield", "textarea", "slider", "stepper", "reorder", "blanks"}
OPTION_NODES = {"picker", "segmented", "radio", "multi"}


def check_node(n, where, ids):
    if not isinstance(n, dict) or n.get("type") not in NODE_TYPES:
        die(f"{where}: each node needs a 'type' from {sorted(NODE_TYPES)}: {str(n)[:120]}")
    t = n["type"]
    if n.get("id"):
        if n["id"] in ids:
            die(f"{where}: duplicate id '{n['id']}'")
        ids.add(n["id"])
    if t in OPTION_NODES and len(n.get("options", [])) < 2:
        die(f"{where}: a {t} needs 2+ 'options'")
    if t == "reorder" and len(n.get("items", [])) < 2:
        die(f"{where}: a reorder needs 2+ 'items'")
    if t == "blanks" and "___" not in n.get("source", ""):
        die(f"{where}: a blanks node needs 'source' with ___ gaps")
    if t == "html" and not n.get("html"):
        die(f"{where}: an html node needs 'html'")
    if t == "grid":
        if not n.get("rows") or not n.get("columns"):
            die(f"{where}: a grid needs 'rows' (strings) and 'columns' (input nodes)")
        for c in n["columns"]:
            check_node(c, f"{where} > grid column", set())
    if t in LAYOUT_NODES:
        for i, c in enumerate(n.get("children", [])):
            check_node(c, f"{where} > {t}[{i}]", ids)


def check_form(q):
    if not isinstance(q.get("form"), dict):
        die("a form question needs 'form': a node tree (see SKILL.md)")
    check_node(q["form"], "form", set())


def cmd_post(a):
    d = topic_dir(a.slug)
    msgs = read_input_json(a)
    msgs = msgs if isinstance(msgs, list) else [msgs]
    path = os.path.join(d, "feed.jsonl")
    n = len(read_lines(path))
    out = []
    for i, m in enumerate(msgs):
        if not isinstance(m, dict) or not m.get("text"):
            die(f"each message needs 'text': {m}")
        m.setdefault("kind", "text")
        if m["kind"] not in KINDS:
            die(f"kind must be one of {sorted(KINDS)}")
        q = m.get("question")
        if m["kind"] == "question":
            q = m.setdefault("question", {})
            q.setdefault("type", "text")
            if q["type"] == "choice" and len(q.get("choices", [])) < 2:
                die("a choice question needs 2+ 'choices'")
            if q["type"] == "form":
                check_form(q)
        m.setdefault("id", f"t{n + i + 1}")
        m["role"] = "tutor"
        m["at"] = now()
        out.append(json.dumps(m, ensure_ascii=False))
    with open(path, "a") as f:
        f.write("\n".join(out) + "\n")
    print(f"posted {len(out)}: " + ", ".join(json.loads(o)["id"] for o in out))


def unread(d):
    entries = read_lines(os.path.join(d, "inbox.jsonl"))
    cp = os.path.join(d, ".cursor")
    cur = int(open(cp).read().strip() or 0) if os.path.exists(cp) else 0
    return entries[cur:], len(entries), cp


def cmd_pull(a):
    d = topic_dir(a.slug)
    new, total, cp = unread(d)
    for e in new:
        print(json.dumps(e, ensure_ascii=False))
    write_atomic(cp, str(total))
    if not new:
        print("(no new input)")


def cmd_wait(a):
    d = topic_dir(a.slug)
    deadline = time.time() + a.timeout if a.timeout else None
    while not unread(d)[0]:
        if deadline and time.time() > deadline:
            print("(timed out, no new input)")
            return
        time.sleep(0.5)
    cmd_pull(a)


def cmd_ls(a):
    if not os.path.isdir(ROOT):
        return
    for name in sorted(os.listdir(ROOT)):
        sp = os.path.join(ROOT, name, "state.json")
        if os.path.exists(sp):
            print(f"{name}\t{json.load(open(sp)).get('topic', name)}")


def lesson_meta(d, fallback_number, fallback_title):
    p = os.path.join(d, "lesson.json")
    m = json.load(open(p)) if os.path.exists(p) else {}
    return m.get("number", fallback_number), m.get("title", fallback_title), m.get("startedAt"), m.get("endedAt")


def cmd_history(a):
    """Each lesson's progress document, oldest first, as `slug  lesson  title  dates  path`."""
    if not os.path.isdir(ROOT):
        return
    rel = lambda p: os.path.relpath(p, os.getcwd())
    found = False
    for slug in sorted(os.listdir(ROOT)):
        d = os.path.join(ROOT, slug)
        sp = os.path.join(d, "state.json")
        if (a.slug and slug != a.slug) or not os.path.exists(sp):
            continue
        topic = json.load(open(sp)).get("topic", slug)
        ld = os.path.join(d, "lessons")
        past = sorted(n for n in os.listdir(ld) if n.isdigit()) if os.path.isdir(ld) else []
        rows = [(os.path.join(ld, n), int(n), f"Lesson {int(n)}", "") for n in past]
        rows.append((d, len(past) + 1, topic, "current"))
        print(f"## {slug}: {topic}")
        for path, n, title, tag in rows:
            num, title, start, end = lesson_meta(path, n, title)
            doc = os.path.join(path, "progress.md")
            dates = " to ".join(x[:10] for x in (start, end) if x) or "-"
            where = rel(doc) if os.path.exists(doc) else "(no progress.md)"
            print(f"  {num}. {title}  [{tag or dates}]  {where}")
            found = True
    if not found:
        print("(no lessons)")


p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
sub = p.add_subparsers(dest="cmd", required=True)
x = sub.add_parser("init"); x.add_argument("slug"); x.add_argument("--topic"); x.set_defaults(f=cmd_init)
for name, f in (("state", cmd_state), ("post", cmd_post)):
    x = sub.add_parser(name); x.add_argument("slug"); x.add_argument("--file"); x.add_argument("--json")
    x.set_defaults(f=f)
x = sub.add_parser("pull"); x.add_argument("slug"); x.set_defaults(f=cmd_pull)
x = sub.add_parser("wait"); x.add_argument("slug"); x.add_argument("--timeout", type=float); x.set_defaults(f=cmd_wait)
sub.add_parser("ls").set_defaults(f=cmd_ls)
x = sub.add_parser("history"); x.add_argument("slug", nargs="?"); x.set_defaults(f=cmd_history)
args = p.parse_args()
args.f(args)
