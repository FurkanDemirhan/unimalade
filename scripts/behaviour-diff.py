#!/usr/bin/env python3
"""Text-based behaviour diff: ours vs newer Android trees, per public method.

Stdlib only. No compiler, no build. Reads .java files as text.

Hit types (one TSV row each):
  guard_added     an if-guard / null check exists in the newer method, not in ours
  throw_ours_only ours throws an exception the newer method does not throw
  throw_new_only  the newer method throws an exception ours does not
  default_changed a class-level field initialiser literal differs
  catch_added     the newer method catches an exception type ours does not

Usage:
  behaviour-diff.py run [--newer 10|17|5.1|7.1] [--pkg NAME ...] [--out FILE]
  behaviour-diff.py stubs [FILE]          our methods that can only answer null, 0 or nothing where Android 10 cannot
  behaviour-diff.py verify-csv FILE        check every path:line in a tracker CSV
  behaviour-diff.py check-urls FILE        GET every https URL in a tracker CSV

Only this file and docs/behaviour-tracker/ are written. Trees are read-only.
guard_added is filtered: conditions on things our file does not have, or on a subject we already null-check,
are dropped; default_changed only looks at real fields. Private and package methods: run --private (only those a public one of the file reaches).
shortcut: regex parser, not javac. Overloads with the same erased types, anonymous
classes and lambdas can alias; duplicate keys are counted and the first one is kept.
"""
import bisect
import csv
import glob
import os
import re
import sys
import urllib.request
import urllib.error

REPO = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))

# version -> (framework core/java root, [libcore java roots])
TREES = {
    "ours": ("aosp-art/frameworks/base/core/java",
             ["aosp-art/libcore/luni/src/main/java", "aosp-art/libcore/libart/src/main/java"]),
    "5.1": ("ref/android-5.1/frameworks/base/core/java",
            ["ref/android-5.1/libcore/luni/src/main/java"]),
    "7.1": ("ref/android-7.1/frameworks/base/core/java",
            ["ref/android-7.1/libcore/ojluni/src/main/java"]),
    "10": ("ref/android-10/frameworks/base/core/java",
           ["ref/android-10/libcore/ojluni/src/main/java"]),
    "17": ("ref/android-17/frameworks/base/core/java",
           ["ref/android-17/libcore/ojluni/src/main/java"]),
}
CHAIN = ["5.1", "7.1", "10", "17"]  # since_version is the first of these showing the feature

# package name -> list of directories (relative to a tree root), non-recursive
PACKAGES = [
    ("android.animation", "fw", ["android/animation"]),
    ("android.view", "fw", ["android/view"]),
    ("android.widget", "fw", ["android/widget"]),
    ("android.app", "fw", ["android/app"]),
    ("android.content", "fw", ["android/content"]),
    ("android.graphics", "fw", ["android/graphics"]),
    ("android.graphics.drawable", "fw", ["android/graphics/drawable"]),
    ("android.text", "fw", ["android/text"]),
    ("android.os", "fw", ["android/os"]),
    ("android.media", "fw", ["android/media"]),
    ("android.util", "fw", ["android/util"]),
    ("android.webkit", "fw", ["android/webkit"]),
    ("android.net", "fw", ["android/net"]),
    ("android.provider", "fw", ["android/provider"]),
    ("android.database", "fw", ["android/database"]),
    ("java.lang", "lc", ["java/lang"]),
    ("java.util", "lc", ["java/util"]),
    ("java.io", "lc", ["java/io"]),
    ("java.net", "lc", ["java/net"]),
    ("java.nio", "lc", ["java/nio"]),
    ("java.math", "lc", ["java/math"]),
    ("java.text", "lc", ["java/text"]),
    ("java.security", "lc", ["java/security"]),
]

COMMENT_OR_STRING = re.compile(
    r'//[^\n]*|/\*.*?\*/|"(?:\\.|[^"\\\n])*"|\'(?:\\.|[^\'\\\n])*\'', re.S)
CLASS_RE = re.compile(r'(?<![\.\w])(?:class|interface|enum)\s+(\w+)[^{;]*\{')
METHOD_RE = re.compile(
    r'(?m)^[ \t]*((?:@\w+(?:\([^)]*\))?\s+)*)'
    r'((?:public|protected)\s+(?:(?:static|final|abstract|synchronized|native|strictfp)\s+)*)'
    r'(?:<[^>]*>\s*)?([\w.<>\[\], ?]+?)\s+(\w+)\s*\(([^)]*)\)\s*(?:throws\s+[\w.,\s]+)?\{')
# --private: package and private methods too (no modifier needed, so keywords that look like declarations are excluded)
ANY_METHOD_RE = re.compile(
    r'(?m)^[ \t]*((?:@\w+(?:\([^)]*\))?\s+)*)'
    r'((?:(?:public|protected|private|static|final|abstract|synchronized|native|strictfp)\s+)*)'
    r'(?:<[^>\n]*>[ \t]*)?(?!(?:new|else|return)\b)([A-Za-z_][\w.<>\[\], ?]*?)\s+(?!(?:if|for|while|switch|catch|synchronized)\b)'
    r'(\w+)\s*\(([^)]*)\)\s*(?:throws\s+[\w.,\s]+)?\{')
CALL_RE = re.compile(r'\b([a-zA-Z_]\w*)\s*\(')
CTOR_RE = re.compile(
    r'(?m)^[ \t]*((?:@\w+(?:\([^)]*\))?\s+)*)public\s+(\w+)\s*\(([^)]*)\)\s*(?:throws\s+[\w.,\s]+)?\{')
FIELD_RE = re.compile(
    r'(?m)^[ \t]*(?:(?:public|protected|private|static|final|volatile|transient)\s+)*'
    r'[\w<>\[\],.?]+\s+(\w+)\s*=\s*([^;{]+?);')
IF_RE = re.compile(r'\bif\s*\(((?:[^()]|\([^()]*\))*)\)\s*(\{?\s*)(return|throw)\b')
IF_ANY_RE = re.compile(r'\bif\s*\(((?:[^()]|\([^()]*\))*)\)')
THROW_RE = re.compile(r'\bthrow\s+new\s+([\w.]+)')
CATCH_RE = re.compile(r'\bcatch\s*\(\s*(?:final\s+)?([\w.|\s]+?)\s+\w+\s*\)')


ANNOTATION = re.compile(r'@(?!interface\b)[\w.]+(?:\((?:[^()]|\([^()]*\))*\))?')


def blank(m):
    return re.sub(r'[^\n]', ' ', m.group(0))


def strip_text(src):
    """Blank comments, literals and annotations (`public @NonNull String x()` must still parse), keep newlines
    so offsets and lines still match."""
    return ANNOTATION.sub(blank, COMMENT_OR_STRING.sub(blank, src))


def match_brace(s, open_idx):
    depth = 0
    for i in range(open_idx, len(s)):
        c = s[i]
        if c == '{':
            depth += 1
        elif c == '}':
            depth -= 1
            if depth == 0:
                return i
    return len(s) - 1


def norm_type(t):
    t = re.sub(r'@\w+(\([^)]*\))?', ' ', t)
    t = re.sub(r'<[^<>]*>', '', t)
    t = re.sub(r'<[^<>]*>', '', t)  # nested generics, two passes is enough here
    t = t.replace('final ', ' ').replace('...', '[]').strip()
    t = ' '.join(t.split())
    return t.split('.')[-1] if '.' in t and '[' not in t else t.replace('.', '')


def norm_params(p):
    p = re.sub(r'<[^<>]*>', '', re.sub(r'@\w+(\([^)]*\))?', ' ', p))
    parts = [x.strip() for x in p.split(',') if x.strip()]
    out = []
    for part in parts:
        toks = part.replace('...', '[]').replace('final', ' ').split()
        if len(toks) >= 2:
            out.append(norm_type(' '.join(toks[:-1]) + ('[]' if '[]' in part or '...' in part else '')))
        elif toks:
            out.append(norm_type(toks[0]))
    return ','.join(out)


def norm_cond(c):
    return re.sub(r'\s+', '', c)


NULL_CMP = re.compile(r'([\w.\[\]]+(?:\(\))?)\s*[!=]=\s*null\b|\bnull\s*[!=]=\s*([\w.\[\]]+(?:\(\))?)')
WORD = re.compile(r'(?<![\w.])[A-Za-z_]\w*')
JAVA_WORDS = set('null true false this super new instanceof int long float boolean length size'.split())
NOISE_FIELD = re.compile(r'TAG$|^(DEBUG|LOG|DBG|localLOGV|serialVersionUID)|TRANSACTION|_TRANSACT')


def null_subjects(cond):
    return set((a or b).replace('this.', '') for a, b in NULL_CMP.findall(cond))


def guard_is_noise(fk, om):
    """True for a newer-only condition that cannot be a missing guard here: it tests something
    our file does not have (new feature, renamed field), or we already null-check the same thing."""
    cond = fk[1]
    body = om['body']
    ids = set(WORD.findall(cond)) - JAVA_WORDS
    if any(i not in om['idents'] for i in ids):
        return True
    subj = null_subjects(cond)
    if fk[0] == 'NULLCHK' and subj:
        ours = null_subjects(body)
        # the subject must be used by our method, and at least one subject must be unchecked here
        return not any(v not in ours and re.search(r'(?<![\w])%s(?![\w])' % re.escape(v), body) for v in subj)
    return False


def norm_literal(v):
    return re.sub(r'<[\w,.?\[\] ]*>', '', re.sub(r'\s+', '', v)).replace('java.util.', '')


def parse_file(path, rel, tree_name, private=False):
    with open(path, encoding='utf-8', errors='replace') as f:
        src = f.read()
    s = strip_text(src)
    nl = [m.start() for m in re.finditer('\n', s)]

    def line_of(pos):
        return bisect.bisect_left(nl, pos) + 1

    classes = []  # (name, start, end)
    for m in CLASS_RE.finditer(s):
        ob = m.end() - 1
        classes.append((m.group(1), m.start(), match_brace(s, ob)))

    def enclosing_class(pos):
        best = None
        for name, a, b in classes:
            if a <= pos <= b and (best is None or a > best[1]):
                best = (name, a)
        if best is None:
            return None
        chain = [n for n, a, b in classes if a <= best[1] and best[1] <= b]
        return '.'.join(chain)

    methods = []  # dict per method
    for m in (ANY_METHOD_RE if private else METHOD_RE).finditer(s):
        ob = m.end() - 1
        cb = match_brace(s, ob)
        methods.append({'name': m.group(4), 'params': m.group(5), 'start': m.start(4),
                        'body': (ob, cb), 'cls': enclosing_class(m.start()),
                        'pub': bool(re.search(r'\b(public|protected)\b', m.group(2))), 'mods': m.group(2), 'ret': m.group(3)})
    for m in CTOR_RE.finditer(s):
        ob = m.end() - 1
        cb = match_brace(s, ob)
        methods.append({'name': '<init>', 'params': m.group(3), 'start': m.start(2),
                        'body': (ob, cb), 'cls': enclosing_class(m.start()), 'pub': True, 'mods': 'public', 'ret': ''})
    if private:  # keep what a public or protected method of the same file can reach, by name
        by_name = {}
        for md in methods:
            by_name.setdefault(md['name'], []).append(md)
        todo = [md for md in methods if md['pub']]
        reach = {id(md) for md in todo}
        while todo:
            ob, cb = todo.pop()['body']
            for name in set(CALL_RE.findall(s[ob:cb + 1])):
                for md in by_name.get(name, []):
                    if id(md) not in reach:
                        reach.add(id(md))
                        todo.append(md)
        methods = [md for md in methods if id(md) in reach]

    src_lines = src.split('\n')
    file_idents = set(re.findall(r'\b[A-Za-z_]\w*', s))
    results = {}
    dups = 0
    for md in methods:
        if not md['cls']:
            continue
        key = (rel, md['cls'], md['name'], norm_params(md['params']))
        if key in results:
            dups += 1
            continue
        ob, cb = md['body']
        body = s[ob:cb + 1]
        feats = {}
        for im in IF_RE.finditer(body):
            pos = ob + im.start()
            feats.setdefault(('EARLY', norm_cond(im.group(1))),
                             (line_of(ob + im.start()), im.group(3)))
        for im in IF_ANY_RE.finditer(body):
            c = im.group(1)
            if re.search(r'[!=]=\s*null|null\s*[!=]=', c):
                feats.setdefault(('NULLCHK', norm_cond(c)), (line_of(ob + im.start()), 'if'))
        for tm in THROW_RE.finditer(body):
            feats.setdefault(('THROW', tm.group(1).split('.')[-1]), (line_of(ob + tm.start()), 'throw'))
        for cm in CATCH_RE.finditer(body):
            for exc in cm.group(1).split('|'):
                exc = exc.strip().split('.')[-1]
                feats.setdefault(('CATCH', exc), (line_of(ob + cm.start()), 'catch'))
        hdr = line_of(md['start'])
        # jbr compat stubs are marked in a comment just above the header (see docs/04)
        stub = any('compat stub' in src_lines[i] for i in range(max(0, hdr - 6), hdr))
        head_at = max(s.rfind(c, 0, md['start']) for c in ';{}') + 1
        results[key] = {'head': COMMENT_OR_STRING.sub(blank, src[head_at:md['start']]), 'raw_params': md['params'],
                        'mods': md['mods'], 'ret': md['ret'], 'line': hdr, 'feats': feats, 'stub': stub, 'body': body,
                        'end': line_of(cb), 'idents': file_idents, 'pub': md['pub']}
    # class-level field initialisers
    fields = {}
    for fm in FIELD_RE.finditer(s):
        pos = fm.start(1)
        # a field sits at depth 1 of its class; deeper is a local of a method the regex does not parse
        body_of = [a for n, a, b in classes if a <= pos <= b]
        if not body_of or s.count('{', max(body_of), pos) - s.count('}', max(body_of), pos) != 1:
            continue
        key = (rel, enclosing_class(pos), '<field>' + fm.group(1))
        fields.setdefault(key, (line_of(pos), ' '.join(fm.group(2).split())))
    return results, fields, dups


def collect(tree_name, roots_rel, pkg_dirs, private=False):
    """Return {key: info}, {field_key: info} for the given tree and package dirs."""
    fw_root, lc_roots = TREES[tree_name]
    out_m, out_f, dup_total, files_total = {}, {}, 0, 0
    replaced = set(open(os.path.join(REPO, 'aosp-art/libcore/jbr-java8/overlap.list')).read().split())
    for pkg, kind, dirs in PACKAGES:
        if pkg_dirs and pkg not in pkg_dirs:
            continue
        base = fw_root[:-len('core/java')]
        roots = ([os.path.join(REPO, base + s) for s in ('core/java', 'graphics/java', 'media/java')] if kind == 'fw'
                 else [os.path.join(REPO, r) for r in lc_roots])
        for root in roots:
            for d in dirs:
                full = os.path.join(root, d)
                if not os.path.isdir(full):
                    continue
                for fn in sorted(os.listdir(full)):
                    if not fn.endswith('.java'):
                        continue
                    path = os.path.join(full, fn)
                    rel = os.path.relpath(path, REPO)
                    if tree_name == 'ours' and kind == 'lc' and '%s/%s.class' % (d, fn[:-5]) in replaced:
                        continue  # core.jar takes this class from java8.jar: this source does not run
                    files_total += 1
                    m, f, dups = parse_file(path, rel, tree_name, private)
                    dup_total += dups
                    for k, v in m.items():
                        out_m[(pkg,) + k] = dict(v, file=rel)
                    for k, v in f.items():
                        out_f[(pkg,) + k] = dict(line=v[0], literal=v[1], file=rel)
    return out_m, out_f, dup_total, files_total


def key_without_file(k):
    """(pkg, rel, cls, name[, params]) -> (pkg, cls, name, params); fields have no params."""
    return (k[0], k[2], k[3], k[4] if len(k) == 5 else '')


def run(newer, pkg_filter, out_path, private=False):
    print('collecting ours ...', file=sys.stderr)
    ours_m, ours_f, _, ours_files = collect('ours', None, pkg_filter, private)
    print('collecting %s ...' % newer, file=sys.stderr)
    new_m, new_f, _, new_files = collect(newer, None, pkg_filter, private)
    # map key with the newer file path ignored, since file paths differ across trees
    ours_by = {}
    for k, v in ours_m.items():
        ours_by.setdefault(key_without_file(k), v)
    newer_by = {}
    for k, v in new_m.items():
        newer_by.setdefault(key_without_file(k), v)

    # earlier trees for since_version
    chain_upto = CHAIN[:CHAIN.index(newer)] if newer in CHAIN else []
    earlier = {}
    for t in chain_upto:
        m, _, _, _ = collect(t, None, pkg_filter, private)
        earlier[t] = {}
        for k, v in m.items():
            earlier[t].setdefault(key_without_file(k), v)

    def since_for(key, feat):
        for t in chain_upto:
            mm = earlier[t].get(key)
            if mm and feat in mm['feats']:
                return t
        return newer

    matched = 0
    rows = []
    for key, om in ours_by.items():
        nm = newer_by.get(key)
        if nm is None:
            continue
        if private and om['pub']:
            continue  # the public ones are in the run without --private
        matched += 1
        pkg, cls, name, params = key
        o_feats, n_feats = om['feats'], nm['feats']
        for fk, (nline, kind) in n_feats.items():
            if fk[0] in ('EARLY', 'NULLCHK') and fk not in o_feats and not guard_is_noise(fk, om):
                rows.append(('guard_added', pkg, cls, name, '%s %s' % (fk[0], fk[1]),
                             om['file'], om['line'], nm['file'], nline, since_for(key, fk), om['stub']))
            if fk[0] == 'CATCH' and fk not in o_feats and not any(
                    ('CATCH', e) in o_feats for e in ('Exception', 'Throwable')):
                rows.append(('catch_added', pkg, cls, name, 'catch %s' % fk[1],
                             om['file'], om['line'], nm['file'], nline, since_for(key, fk), om['stub']))
            if fk[0] == 'THROW' and fk not in o_feats:
                rows.append(('throw_new_only', pkg, cls, name, 'throws %s' % fk[1],
                             om['file'], om['line'], nm['file'], nline, since_for(key, fk), om['stub']))
        for fk, (oline, kind) in o_feats.items():
            if fk[0] == 'THROW' and fk not in n_feats:
                rows.append(('throw_ours_only', pkg, cls, name, 'throws %s' % fk[1],
                             om['file'], oline, nm['file'], nm['line'], newer, om['stub']))

    # field literal changes
    fields_matched = 0
    ours_fb = {}
    for k, v in ours_f.items():
        ours_fb.setdefault(key_without_file(k), v)
    newer_fb = {}
    for k, v in new_f.items():
        newer_fb.setdefault(key_without_file(k), v)
    for key, ov in ours_fb.items():
        nv = newer_fb.get(key)
        if nv is None:
            continue
        fields_matched += 1
        if norm_literal(ov['literal']) != norm_literal(nv['literal']) and not NOISE_FIELD.search(key[2][len('<field>'):]):
            pkg, cls, name, _ = key
            rows.append(('default_changed', pkg, cls, name[len('<field>'):],
                         'ours=%s newer=%s' % (ov['literal'], nv['literal']),
                         ov['file'], ov['line'], nv['file'], nv['line'], newer, ''))

    with open(out_path, 'w', encoding='utf-8') as f:
        f.write('# methods compared: %d (ours methods with a same-key method in %s)\n' % (matched, newer))
        f.write('# fields compared: %d\n' % fields_matched)
        f.write('# ours files: %d, newer files: %d\n' % (ours_files, new_files))
        f.write('hit\tpackage\tclass\tmethod\tdetail\tours_file\tours_line\tnewer_file\tnewer_line\tsince\tours_stub\n')
        for r in rows:
            f.write('\t'.join(str(x) for x in r) + '\n')
    from collections import Counter
    c = Counter(r[0] for r in rows)
    print('methods compared: %d, fields compared: %d, hits: %d %s' % (matched, fields_matched, len(rows), dict(c)))
    print('written: ' + out_path)


# `stubs`: the other direction, which no text comparison shows. Our trivial answers against what Android 10 declares.
CALLBACKISH = re.compile(r'Callback|Listener|Consumer|Receiver|Runnable|Executor|OnResult|Promise')
PRIMITIVE = {'int', 'long', 'float', 'double', 'short', 'byte', 'char'}


def source_files(patterns):
    """package-relative path -> [absolute paths]"""
    out = {}
    for pat in patterns:
        for root in sorted(glob.glob(os.path.join(REPO, pat))):
            for d, _, files in os.walk(root):
                for fn in files:
                    if fn.endswith('.java'):
                        out.setdefault(os.path.relpath(os.path.join(d, fn), root), []).append(os.path.join(d, fn))
    return out


def trivial(body):
    """'null' / 'zero' / 'empty' when the method body can only give that answer, else None."""
    rets = [' '.join(r.split()) for r in re.findall(r'\breturn\b([^;]*);', body)]
    if not rets:
        inner = re.sub(r'\bif\s*\((?:[^()]|\([^()]*\))*\)\s*\{?\s*throw\b[^;]*;\s*\}?', '', body[1:-1])
        return 'empty' if not inner.strip() else None
    if all(r == 'null' for r in rets):
        return 'null'
    if all(re.fullmatch(r'0[LlFfDd]?|0\.0[fd]?|-1L?', r) for r in rets):
        return 'zero'
    return None


def stubs(out_path):
    ours = source_files(['aosp-art/frameworks/base/*/java', 'overlay/jbr-*src', 'overlay/jbr-saf',
                         'aosp-art/libcore/luni/src/main/java', 'aosp-art/libcore/libart/src/main/java'])
    newer = source_files(['ref/android-10/frameworks/base/*/java', 'ref/android-10/libcore/ojluni/src/main/java',
                          'ref/android-10/libcore/luni/src/main/java'])
    rows = []
    for rel in sorted(set(ours) & set(newer)):
        nm, nf = {}, {}
        for path in newer[rel]:
            m, f, _ = parse_file(path, os.path.relpath(path, REPO), '10')
            for k, v in m.items():
                nm.setdefault(k[1:], v)
            for k, v in f.items():
                nf.setdefault(k[1:], v)
        for path in ours[rel]:
            short = os.path.relpath(path, REPO)
            m, f, _ = parse_file(path, short, 'ours')
            for key, om in m.items():
                n = nm.get(key[1:])
                kind = trivial(om['body']) if n else None
                if not kind:
                    continue
                head, ret = n['head'], om['ret'].split()[-1] if om['ret'] else ''
                why = None
                if kind == 'null' and '@Nullable' not in head:
                    if '@NonNull' in head:
                        why = 'null, Android 10 says @NonNull'
                    elif trivial(n['body']) != 'null' and not re.search(r'\breturn\s+null\b|\?\s*null\b|:\s*null\b', n['body']):
                        why = 'null, Android 10 has no return null (check by reading)'
                elif kind == 'zero' and ret in PRIMITIVE:
                    r = re.search(r'@IntRange\s*\(\s*from\s*=\s*(-?\d+)', head)
                    if r and int(r.group(1)) > 0:
                        why = '0 or -1, Android 10 says @IntRange(from=%s)' % r.group(1)
                elif kind == 'empty' and CALLBACKISH.search(om['raw_params']) and trivial(n['body']) != 'empty':
                    why = 'does nothing with a callback'
                if why:
                    rows.append((why, key[1], key[2], key[3], short, om['line'], n['line'], 'stub' if om['stub'] else ''))
            for k, v in f.items():
                n = nf.get(k[1:])
                if n and v[1] == 'null' and n[1] != 'null':
                    rows.append(('field is null, Android 10 sets it', k[1], k[2][len('<field>'):], n[1][:60], short, v[0], n[0], ''))
    with open(out_path, 'w', encoding='utf-8') as fh:
        fh.write('wrong\tclass\tmethod\tparams\tours_file\tours_line\tnewer_line\tmarked_stub\n')
        for r in rows:
            fh.write('\t'.join(str(x) for x in r) + '\n')
    from collections import Counter
    print(dict(Counter(r[0] for r in rows)))
    print('written: ' + out_path)


def verify_csv(path):
    bad = 0
    total = 0
    with open(path, encoding='utf-8') as f:
        rdr = csv.DictReader(line for line in f if not line.startswith('#'))
        for row in rdr:
            for col in ('file_and_line_ours', 'file_and_line_newer', 'evidence_ours'):
                val = row.get(col) or ''
                for ref in re.findall(r'((?:aosp-art|ref|docs|patches|scripts)/[^\s;:,()\]]+?):(\d+)', val):
                    total += 1
                    fp = os.path.join(REPO, ref[0])
                    if not os.path.isfile(fp):
                        print('MISSING FILE  %s' % ref[0])
                        bad += 1
                        continue
                    n = sum(1 for _ in open(fp, encoding='utf-8', errors='replace'))
                    if int(ref[1]) > n or int(ref[1]) < 1:
                        print('BAD LINE      %s:%s (file has %d)' % (ref[0], ref[1], n))
                        bad += 1
    print('checked %d path:line refs, bad %d' % (total, bad))
    return bad


def check_urls(path):
    text = open(path, encoding='utf-8').read()
    urls = sorted(set(re.findall(r'https://[^\s,"\)\]]+', text)))
    bad = 0
    for u in urls:
        req = urllib.request.Request(u, headers={'User-Agent': 'research-check'})
        try:
            with urllib.request.urlopen(req, timeout=30) as r:
                code = r.status
        except urllib.error.HTTPError as e:
            code = e.code
        except Exception as e:  # network or DNS
            code = 'ERR %s' % e
        ok = code == 200
        bad += 0 if ok else 1
        print('%s %s' % (code, u))
    print('urls %d, not 200 %d' % (len(urls), bad))
    return bad


def main(argv):
    if len(argv) < 2:
        print(__doc__)
        return 2
    cmd = argv[1]
    if cmd == 'run':
        newer = '10'
        pkgs = []
        private = False
        out = os.path.join(REPO, 'docs/behaviour-tracker/raw-hits.tsv')
        i = 2
        while i < len(argv):
            if argv[i] == '--newer':
                newer = argv[i + 1]; i += 2
            elif argv[i] == '--pkg':
                pkgs.append(argv[i + 1]); i += 2
            elif argv[i] == '--private':
                private = True; i += 1
            elif argv[i] == '--out':
                out = argv[i + 1]; i += 2
            else:
                print('unknown arg ' + argv[i]); return 2
        run(newer, pkgs, out, private)
        return 0
    if cmd == 'stubs':
        stubs(argv[2] if len(argv) > 2 else os.path.join(REPO, 'docs/behaviour-tracker/stubs-10.tsv'))
        return 0
    if cmd == 'verify-csv':
        return 1 if verify_csv(argv[2]) else 0
    if cmd == 'check-urls':
        return 1 if check_urls(argv[2]) else 0
    print(__doc__)
    return 2


if __name__ == '__main__':
    sys.exit(main(sys.argv))
