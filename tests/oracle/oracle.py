import datetime
import json
import math
import os
import random
import re
import subprocess
import sys
import tempfile
import tomllib

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
DUMP = os.path.join(HERE, "dump.sh")

BARE = re.compile(r"^[A-Za-z0-9_-]+$")
ESC = {"\b": "\\b", "\t": "\\t", "\n": "\\n", "\f": "\\f", "\r": "\\r", '"': '\\"', "\\": "\\\\"}


def quote_key(k):
    if BARE.match(k):
        return k
    return basic(k)


def control_escape(ch, rnd):
    if ch == "\x1b" and rnd.random() < 0.5:
        return "\\e"
    if ord(ch) <= 0xFF and rnd.random() < 0.5:
        return "\\x%02x" % ord(ch)
    return "\\u%04x" % ord(ch)


def basic(s, rnd=None):
    rnd = rnd or random.Random(0)
    out = []
    for ch in s:
        if ch in ESC:
            out.append(ESC[ch])
        elif ord(ch) < 0x20 or ord(ch) == 0x7F:
            out.append(control_escape(ch, rnd))
        else:
            out.append(ch)
    return '"' + "".join(out) + '"'


def rand_text(rnd, alphabet):
    return "".join(rnd.choice(alphabet) for _ in range(rnd.randint(0, 12)))


TEXT_ALPHA = list("abcXYZ 019-_.,:;!?/()[]{}#=+*&%@~^|<>") + [
    '"', "'", "\\", "\t", "\n", "é", "中", "😀", "\x01", "\x1b", "\x7f", "\r", "\x00",
]


def render_string(s, rnd):
    if "\x00" in s:
        s = s.replace("\x00", "")
    choice = rnd.random()
    if choice < 0.35:
        return basic(s, rnd)
    if choice < 0.55 and "'" not in s and "\n" not in s and all(ord(c) >= 0x20 and ord(c) != 0x7F for c in s):
        return "'" + s + "'"
    if choice < 0.8 and '"""' not in s and not s.endswith('"'):
        body = "".join(
            ESC[c] if c in ("\\", '"') else ("\\u%04x" % ord(c) if (ord(c) < 0x20 and c not in "\n\t") or ord(c) == 0x7F else c)
            for c in s
        )
        return '"""' + "\n" + body + '"""'
    if "'''" not in s and not s.endswith("'") and all(c == "\n" or c == "\t" or (ord(c) >= 0x20 and ord(c) != 0x7F) for c in s):
        return "'''" + "\n" + s + "'''"
    return basic(s, rnd)


def render_int(n, rnd):
    r = rnd.random()
    if r < 0.2 and n >= 0:
        return "0x%x" % n
    if r < 0.3 and n >= 0:
        return "0o%o" % n
    if r < 0.4 and n >= 0:
        return "0b%s" % bin(n)[2:]
    text = str(abs(n))
    if len(text) > 3 and r < 0.6:
        groups = []
        while len(text) > 3:
            groups.insert(0, text[-3:])
            text = text[:-3]
        text = "_".join([text] + groups)
    return ("-" if n < 0 else "") + text


def render_float(f, rnd):
    if math.isnan(f):
        return rnd.choice(["nan", "+nan", "-nan"])
    if math.isinf(f):
        return rnd.choice(["inf", "+inf"]) if f > 0 else "-inf"
    text = repr(f)
    if "e" not in text and "." not in text:
        text += ".0"
    if rnd.random() < 0.3:
        text = "%e" % f
    return text


def render_datetime(v, rnd):
    has_time = isinstance(v, (datetime.datetime, datetime.time))
    omit = has_time and v.second == 0 and v.microsecond == 0 and rnd.random() < 0.4
    if isinstance(v, datetime.datetime):
        sep = rnd.choice(["T", " ", "t"])
        text = v.isoformat(sep=sep, timespec="minutes") if omit else v.isoformat(sep=sep)
        if v.tzinfo is not None and rnd.random() < 0.5:
            text = text.replace("+00:00", "Z")
        return text
    if isinstance(v, datetime.date):
        return v.isoformat()
    return v.isoformat(timespec="minutes") if omit else v.isoformat()


def render_value(v, rnd):
    if isinstance(v, bool):
        return "true" if v else "false"
    if isinstance(v, int):
        return render_int(v, rnd)
    if isinstance(v, float):
        return render_float(v, rnd)
    if isinstance(v, str):
        return render_string(v, rnd)
    if isinstance(v, (datetime.datetime, datetime.date, datetime.time)):
        return render_datetime(v, rnd)
    if isinstance(v, list):
        items = [render_value(x, rnd) for x in v]
        if rnd.random() < 0.3:
            body = "".join("\n  %s,  # item\n" % x for x in items)
            return "[" + body + "]"
        return "[" + ", ".join(items) + "]"
    if isinstance(v, dict):
        pairs = ["%s = %s" % (quote_key(k), render_value(x, rnd)) for k, x in v.items()]
        if pairs and rnd.random() < 0.4:
            body = "".join("  %s,%s\n" % (pair, "  # note" if rnd.random() < 0.3 else "") for pair in pairs)
            return "{  # open\n" + body + "}"
        return "{ " + ", ".join(pairs) + " }" if pairs else "{}"
    raise TypeError(type(v))


def is_inline_able(v):
    if isinstance(v, dict):
        return all(is_inline_able(x) for x in v.values())
    if isinstance(v, list):
        return all(not isinstance(x, dict) or is_inline_able(x) for x in v)
    return True


def is_aot(v):
    return isinstance(v, list) and v and all(isinstance(x, dict) for x in v)


def render_body(d, path, rnd, out):
    scalars = []
    children = []
    for k, v in d.items():
        if isinstance(v, dict) and not (rnd.random() < 0.4 and is_inline_able(v)):
            children.append((k, v))
        elif is_aot(v):
            children.append((k, v))
        else:
            scalars.append((k, v))
    for k, v in scalars:
        out.append("%s = %s" % (quote_key(k), render_value(v, rnd)))
    for k, v in children:
        if isinstance(v, dict):
            out.append("[" + ".".join(quote_key(x) for x in path + [k]) + "]")
            render_body(v, path + [k], rnd, out)
        else:
            for item in v:
                out.append("[[" + ".".join(quote_key(x) for x in path + [k]) + "]]")
                render_body(item, path + [k], rnd, out)


def render_document(d, rnd):
    out = []
    render_body(d, [], rnd, out)
    return "\n".join(out) + "\n"


def rand_scalar(rnd):
    r = rnd.random()
    if r < 0.3:
        return "".join(rnd.choice(TEXT_ALPHA) for _ in range(rnd.randint(0, 10)))
    if r < 0.55:
        return rnd.randint(-(2 ** 63), 2 ** 63 - 1) if rnd.random() < 0.3 else rnd.randint(-100000, 100000)
    if r < 0.7:
        return rnd.choice([0.0, -0.0, 1.5, -2.25, 1e21, 6.02214076e23, 3.14159, 1e-7, 123456.789])
    if r < 0.8:
        return rnd.random() < 0.5
    if r < 0.9:
        d = datetime.date(rnd.randint(1, 9999), rnd.randint(1, 12), rnd.randint(1, 28))
        return d
    tz = rnd.choice([None, datetime.timezone.utc, datetime.timezone(datetime.timedelta(hours=5, minutes=30))])
    return datetime.datetime(rnd.randint(1970, 2099), rnd.randint(1, 12), rnd.randint(1, 28),
                             rnd.randint(0, 23), rnd.randint(0, 59), rnd.randint(0, 59),
                             rnd.choice([0, 123000, 999999]), tzinfo=tz)


KEY_POOL = ["a", "b", "core", "job", "target", "x-y", "k_1", "with space", "dot.ted", "", "é", "0"]


def rand_node(rnd, depth):
    if depth <= 0 or rnd.random() < 0.4:
        if rnd.random() < 0.15:
            return [rand_scalar(rnd) for _ in range(rnd.randint(0, 3))]
        return rand_scalar(rnd)
    r = rnd.random()
    if r < 0.45:
        return rand_table(rnd, depth - 1)
    if r < 0.6:
        return [rand_table(rnd, depth - 1) for _ in range(rnd.randint(1, 3))]
    if r < 0.8:
        return [rand_node(rnd, depth - 1) for _ in range(rnd.randint(0, 3))]
    return rand_table(rnd, depth - 1)


def rand_table(rnd, depth):
    d = {}
    for k in rnd.sample(KEY_POOL, rnd.randint(1, 4)):
        d[k] = rand_node(rnd, depth)
    return d


def normalize_py(obj, path, out):
    if isinstance(obj, dict):
        if path:
            out.append(["table", path, ""])
        for k, v in obj.items():
            normalize_py(v, path + [k], out)
    elif isinstance(obj, list):
        out.append(["array", path, str(len(obj))])
        for i, v in enumerate(obj):
            normalize_py(v, path + [str(i)], out)
    elif isinstance(obj, bool):
        out.append(["boolean", path, "true" if obj else "false"])
    elif isinstance(obj, int):
        out.append(["integer", path, str(obj)])
    elif isinstance(obj, float):
        out.append(["float", path, repr(obj)])
    elif isinstance(obj, str):
        out.append(["string", path, obj])
    else:
        out.append(["datetime", path, obj.isoformat()])


def parse_dt(text):
    text = re.sub(r"(\.\d{6})\d+", r"\1", text)
    t = text.replace(" ", "T").replace("t", "T").replace("z", "Z")
    if ":" not in text:
        return datetime.date.fromisoformat(text).isoformat()
    if "-" in text:
        return datetime.datetime.fromisoformat(t).isoformat()
    return datetime.time.fromisoformat(text).isoformat()


def norm_record(rec):
    typ, path, value = rec
    if typ == "float":
        return [typ, path, repr(float(value))]
    if typ == "datetime":
        return [typ, path, parse_dt(value)]
    return [typ, path, value]


def decode_hex(h):
    return bytes.fromhex(h).decode("utf-8", errors="surrogateescape")


def run_bash(files):
    proc = subprocess.run(
        ["bash", DUMP, *files],
        capture_output=True,
        env={"PATH": os.environ.get("PATH", "/usr/bin:/bin"), "HOME": ROOT, "LC_ALL": "C"},
        check=False,
    )
    lines = proc.stdout.decode("utf-8", errors="replace").splitlines()
    results = {}
    for line in lines:
        if not line.strip():
            continue
        item = json.loads(line)
        results[item["file"]] = item
    return results, proc


stats = {"int64_limit": 0, "nul_limit": 0}


def referee_is_toml11():
    try:
        tomllib.loads("a = {\n  b = 1,\n}\n")
        tomllib.loads('a = "\\e"\n')
    except tomllib.TOMLDecodeError:
        return False
    return True


def has_nul(obj):
    if isinstance(obj, str):
        return "\x00" in obj
    if isinstance(obj, dict):
        return any(has_nul(v) for v in obj.values())
    if isinstance(obj, list):
        return any(has_nul(v) for v in obj)
    return False


def has_wide_int(obj):
    if isinstance(obj, bool):
        return False
    if isinstance(obj, int):
        return not (-(2 ** 63) <= obj <= 2 ** 63 - 1)
    if isinstance(obj, dict):
        return any(has_wide_int(v) for v in obj.values())
    if isinstance(obj, list):
        return any(has_wide_int(v) for v in obj)
    return False


def check_batch(paths, label):
    failures = []
    bash_results, proc = run_bash(paths)
    if proc.returncode != 0:
        failures.append(("dump", label, proc.stderr.decode(errors="replace")[:400]))
    for path in paths:
        name = os.path.basename(path)
        with open(path, "rb") as fh:
            raw = fh.read()
        try:
            text = raw.decode("utf-8")
            expected = tomllib.loads(text)
            py_ok = True
        except (tomllib.TOMLDecodeError, UnicodeDecodeError) as err:
            py_ok = False
            py_err = str(err)
        got = bash_results.get(name)
        if got is None:
            failures.append(("missing", name, label))
            continue
        if not py_ok:
            if got["ok"]:
                failures.append(("accepted-invalid", name, py_err[:120]))
            continue
        if not got["ok"]:
            msg = decode_hex(got["error_hex"])
            if "NUL" in msg and has_nul(expected):
                stats["nul_limit"] += 1
                continue
            if "64-bit" in msg and has_wide_int(expected):
                stats["int64_limit"] += 1
                continue
            failures.append(("rejected-valid", name, msg[:160]))
            continue
        py_records = []
        normalize_py(expected, [], py_records)
        bash_records = []
        for rec in got["records"]:
            typ, segs_hex, val_hex = rec
            segs = [decode_hex(s) for s in segs_hex.split(",")]
            bash_records.append([typ, segs, decode_hex(val_hex)])
        a = sorted(json.dumps(norm_record(r), sort_keys=True) for r in py_records if r[1])
        b = sorted(json.dumps(norm_record(r), sort_keys=True) for r in bash_records)
        if a != b:
            diff = sorted(set(a) ^ set(b))[:4]
            failures.append(("mismatch", name, diff))
    return failures


def generate(seed, count, outdir):
    rnd = random.Random(seed)
    valid = []
    attempts = 0
    while len(valid) < count and attempts < count * 20:
        attempts += 1
        model = rand_table(rnd, 3)
        text = render_document(model, rnd)
        try:
            parsed = tomllib.loads(text)
        except tomllib.TOMLDecodeError:
            continue
        if parsed != model and not contains_nan(model):
            continue
        valid.append(text)
    paths = []
    for i, text in enumerate(valid):
        p = os.path.join(outdir, "valid-%05d.toml" % i)
        with open(p, "w", encoding="utf-8") as fh:
            fh.write(text)
        paths.append(p)
    for i, text in enumerate(valid[: max(1, count // 2)]):
        mutated = mutate(text, rnd)
        p = os.path.join(outdir, "mutant-%05d.toml" % i)
        with open(p, "w", encoding="utf-8") as fh:
            fh.write(mutated)
        paths.append(p)
    return paths


def contains_nan(obj):
    if isinstance(obj, float):
        return math.isnan(obj)
    if isinstance(obj, dict):
        return any(contains_nan(v) for v in obj.values())
    if isinstance(obj, list):
        return any(contains_nan(v) for v in obj)
    return False


MUTATION_CHARS = list("\"'[]{}=#.,\n \t\\x0é")


def mutate(text, rnd):
    chars = list(text)
    for _ in range(rnd.randint(1, 3)):
        op = rnd.random()
        if not chars:
            break
        i = rnd.randrange(len(chars))
        if op < 0.4:
            del chars[i]
        elif op < 0.8:
            chars.insert(i, rnd.choice(MUTATION_CHARS))
        else:
            chars[i] = rnd.choice(MUTATION_CHARS)
    return "".join(chars)


def main(argv):
    seed = int(argv[1]) if len(argv) > 1 else 1
    count = int(argv[2]) if len(argv) > 2 else 300
    if sys.version_info < (3, 11):
        print("oracle: skipped, Python 3.11+ required for tomllib", file=sys.stderr)
        return 77
    if not referee_is_toml11():
        print("oracle: skipped, this tomllib implements TOML 1.0; the parser targets TOML 1.1 (use Python 3.15+)", file=sys.stderr)
        return 77
    keep = os.environ.get("ORACLE_DIR")
    if keep:
        os.makedirs(keep, exist_ok=True)
        paths = generate(seed, count, keep)
        failures = []
        for start in range(0, len(paths), 200):
            failures.extend(check_batch(paths[start:start + 200], "batch-%d" % start))
    else:
        with tempfile.TemporaryDirectory(prefix="toml-oracle-") as tmp:
            paths = generate(seed, count, tmp)
            failures = []
            for start in range(0, len(paths), 200):
                failures.extend(check_batch(paths[start:start + 200], "batch-%d" % start))
    if failures:
        for f in failures[:40]:
            print("FAIL", *f)
        print("oracle: %d failure(s) of %d documents (seed %d)" % (len(failures), len(paths), seed))
        return 1
    print("oracle: %d documents agree with tomllib 1.1 (seed %d); %d beyond-int64 and %d NUL documents rejected as documented" % (len(paths), seed, stats["int64_limit"], stats["nul_limit"]))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
