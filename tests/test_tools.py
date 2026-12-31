"""Runs the AutoLISP tools in a small simulator with a mocked AutoCAD.
It checks the logic and that script, dialogs, ribbon and icons fit together. It is not AutoCAD."""
import functools
import math
import pathlib
import re
import xml.etree.ElementTree as ET

TOOLS = pathlib.Path(__file__).resolve().parent.parent / 'Tools'
src = (TOOLS / 'Vsgn.CAD.lsp').read_text(encoding='ascii')

# ---------- AutoLISP reader and evaluator (dynamic scoping) ----------
class S(str): pass

def read_all(text):
    tok = [t for t in re.findall(r';[^\n]*|"(?:\\.|[^"\\])*"|[()\']|[^\s()\'";]+', text) if t[0] != ';']
    def rd(i):
        t = tok[i]
        if t == '(':
            l = []; i += 1
            while tok[i] != ')':
                v, i = rd(i); l.append(v)
            return l, i + 1
        if t == "'":
            v, i = rd(i + 1); return [S('quote'), v], i
        assert t != ')', 'extra )'
        if t[0] == '"': return re.sub(r'\\(.)', lambda m: {'n': '\n', 't': '\t'}.get(m[1], m[1]), t[1:-1]), i + 1
        for f in (int, float):
            try: return f(t), i + 1
            except ValueError: pass
        return None if t.lower() == 'nil' else S(t.lower()), i + 1
    forms, i = [], 0
    while i < len(tok):
        v, i = rd(i); forms.append(v)
    return forms

env, F = {}, {}
true = lambda x: x is not None and x is not False and x != []
B = lambda b: True if b else None
cdr = lambda l: None if not l else l[2] if len(l) == 3 and l[1] == '.' else l[1:]

def ev(x):
    if isinstance(x, S):
        return None if x == 'nil' else True if x == 't' else str(x) if x[0] == ':' else env.get(x)
    if not isinstance(x, list): return x
    if not x: return None
    h, a = x[0], x[1:]
    def body(forms):
        r = None
        for y in forms: r = ev(y)
        return r
    if h == 'quote': return a[0]
    if h == 'setq':
        for k in range(0, len(a), 2): r = env[a[k]] = ev(a[k + 1])
        return r
    if h == 'defun': env[a[0]] = ('fn', a[1], a[2:]); return a[0]
    if h == 'if': return ev(a[1]) if true(ev(a[0])) else ev(a[2]) if len(a) > 2 else None
    if h == 'progn': return body(a)
    if h == 'cond':
        for c in a:
            r = ev(c[0])
            if true(r): return body(c[1:]) if c[1:] else r
        return None
    if h == 'and': return B(all(true(ev(y)) for y in a))
    if h == 'or': return B(any(true(ev(y)) for y in a))
    if h == 'while':
        while true(ev(a[0])): body(a[1:])
        return None
    if h == 'repeat':
        for _ in range(ev(a[0])): body(a[1:])
        return None
    if h in ('foreach', 'vlax-for'):
        old = env.get(a[0])
        for v in ev(a[1]) or []:
            env[a[0]] = v; body(a[2:])
        env[a[0]] = old
        return None
    return call(h, [ev(y) for y in a])

def call(h, args):
    h = h.lower(); f = env.get(h)
    if isinstance(f, tuple):
        ps = f[1]; n = ps.index('/') if '/' in ps else len(ps)
        assert n == len(args), (h, args)
        names = ps[:n] + ps[n + 1:]; saved = {p: env.get(p) for p in names}
        env.update({p: None for p in names}); env.update(zip(ps[:n], args))
        r = None
        for y in f[2]: r = ev(y)
        env.update(saved)
        return r
    if h not in F: raise NameError('undefined function ' + h)
    return F[h](*args)

# ---------- Mocked AutoCAD ----------
T, N = ':vlax-true', ':vlax-false'
class Lay:
    def __init__(s, n, lock, fr, on): s.n, s.Lock, s.Freeze, s.LayerOn = n, lock, fr, on

dcl = (TOOLS / 'Vsgn.CAD.dcl').read_text(encoding='ascii')
assert dcl.count('{') == dcl.count('}') and dcl.count('"') % 2 == 0
dialogs = {m[1]: set(re.findall(r'key = "(\w+)"', m[2])) | {'accept', 'cancel'}
           for m in re.finditer(r'^(\w+) : dialog \{(.*?)^\}', dcl, re.S | re.M)}

DIMVARS = dict(DIMTXT=140, DIMASZ=41, DIMSCALE=40, DIMGAP=147, DIMDLE=46, DIMEXE=44, DIMTIH=73, DIMTOH=74, DIMTSZ=142, DIMSAH=173, DIMBLK=342, DIMDEC=271, DIMCLRD=176, DIMCLRE=177, DIMCLRT=178, DIMTXSTY=340)
class A: pass  # Current state of the mocked application
LINES = {'a': {0: 'LINE', 8: '0', 410: 'Model'}, 'b': {0: 'LINE', 8: 'K', 410: 'Model'}, 'c': {0: 'LINE', 8: 'Z', 410: 'Model'}}
def hatch(lay, tab='Model', solid=1, grad=0): return {0: 'HATCH', 8: lay, 410: tab, 70: solid, 450: grad}

FOLDERS = {'C:\\Work': [], 'C:\\Plans': ['B-2.pdf', 'A-101.pdf', 'x.dwg'], 'C:\\Plans\\Old': ['A-100.pdf']}
SHEETS = {}
PDF, PRESENT, STUCK, GRIPS_ONLY = {}, [], ((), ()), False
def reset(ins=6, q=(), pre=None, tile=1, ents=LINES, blocks=(), user=()):
    """q: answers to prompts. user: dialog actions in order, as (tile, value)."""
    A.sv = {'INSUNITS': ins, 'CMDECHO': 1, 'CMDACTIVE': 0, 'TILEMODE': tile, 'LUNITS': 4}
    A.inp, A.pre, A.press, A.ents, A.blocks = list(q), pre, list(user), ents, list(blocks)
    A.cmds, A.out, A.deleted, A.off, A.dlg = [], [], [], set(), None
    A.sv.update(DIMSTYLE='ISO-25', DIMTXT=2.5, DIMASZ=2.0, DIMSCALE=1.0, DIMLAYER='.', CLAYER='0', DIMDEC=2, DIMTXSTY='Romans', DIMANNO=0, DIMTSZ=0.0, DIMBLK='')
    A.dimstyles = {'ISO-25': {0: 'DIMSTYLE', 2: 'ISO-25', 40: 1.0, 41: 2.0, 140: 2.5, 142: 0.0, 73: 1, 176: 3, 271: 2, 340: ('STYLE', 'Romans')}}
    A.styles = {'Standard': {0: 'STYLE', 2: 'Standard', 40: 0.0, 5: 'AA'}, 'Romans': {0: 'STYLE', 2: 'Romans', 40: 0.0, 5: 'AB'}, 'Fixed': {0: 'STYLE', 2: 'Fixed', 40: 3.0, 5: 'AC'}}
    A.sv.update(FILEDIA=1, OSMODE=35, PDFIMPORTFILTER=8, PDFIMPORTMODE=6, MEASUREMENT=0, DWGPREFIX='C:\\Work\\')
    A.asked = []; A.grips_only = GRIPS_ONLY; A.sv['PICKADD'] = 0; A.stuck, A.hopeless = STUCK
    A.moved, A.files, A.opened, A.pdf = {}, set(PRESENT), [], PDF
    A.layers = [Lay('0', N, N, T), Lay('K', T, N, T), Lay('Z', N, T, N)]

state = lambda: [(l.Lock, l.Freeze, l.LayerOn) for l in A.layers]
layer = lambda n: next(l for l in A.layers if l.n == n)
def record(t, n):
    d = {'DIMSTYLE': A.dimstyles, 'STYLE': A.styles}[t]; return next(((t, k) for k in d if k.lower() == n.lower()), None)
data = lambda e: {'DIMSTYLE': A.dimstyles, 'STYLE': A.styles, 'BLOCK': {e[1]: {2: e[1]}}}[e[0]][e[1]] if isinstance(e, tuple) else A.ents.get(e) or next(b[2][e] for b in A.blocks if e in b[2])

def ssget(*a):
    if a and a[0] == '_I': return list(A.pre) if A.pre and not A.grips_only else None
    if a and isinstance(a[0], list): A.filter = a[0]
    if a and a[0] == '_X':
        return [e for e, d in A.ents.items() if all(d[f[0]] == f[2] for f in a[1])] or None
    return A.inp.pop(0)
def grow(e, base, f):
    if 'box' in data(e): A.ents = {**A.ents, e: {**data(e), 'box': tuple([b + (v - b) * f for v, b in zip(p, base)] for p in data(e)['box'])}}
def scale_entity(e, base, f):
    if e in A.hopeless: raise PermissionError('cannot scale')
    grow(e, base, f)
def get_box(e, a, b):
    if 'box' not in data(e): raise PermissionError('no box')
    env.update({a: data(e)['box'][0], b: data(e)['box'][1]})
def command(*a):
    if a and a[0] == '_.SCALE':
        A.cmds.append((a, state()))
        for e in a[1]:
            if e not in A.stuck: grow(e, a[4], a[5])
    elif a[0] == '_.-DIMSTYLE':
        A.cmds.append(a)
        if a[1] == '_Restore':
            A.sv['DIMSTYLE'] = a[2]
            for v, c in DIMVARS.items():
                if c in A.dimstyles[a[2]]: A.sv[v] = A.dimstyles[a[2]][c][1] if c in (340, 342) else A.dimstyles[a[2]][c]
        if a[1] == '_Save':
            assert a[2] == A.sv['DIMSTYLE'] and a[3] == '_Yes'
            A.dimstyles[a[2]].update({c: ({340: 'STYLE', 342: 'BLOCK'}[c], A.sv[v]) if c in (340, 342) else A.sv[v] for v, c in DIMVARS.items()})
            assert A.sv['DIMTXSTY'] in A.styles
    elif a and a[0] == '_.-PDFIMPORT':
        assert A.sv['FILEDIA'] == 0 and A.sv['PDFIMPORTFILTER'] == 4 and A.sv['OSMODE'] == 0
        A.cmds.append(a); A.kept = A.ents; A.ents = {**A.ents, **(SHEETS.get(a[2], A.pdf))}
    elif a and a[0] == '_.-WBLOCK': A.cmds.append(a); A.files.add(a[1]); A.saved_units = A.sv['INSUNITS']
    elif a and a[:2] == ('_.UNDO', '_Back'): A.cmds.append(a); A.ents = getattr(A, 'kept', A.ents)
    elif a and a[0] in ('_.UNDO', '_.UCS', '_.ISOLATEOBJECTS', '_.ZOOM'): A.cmds.append(a)
    else: raise AssertionError(a)
def ask(*a): A.out.append(a[-1]); return A.inp.pop(0)
def same(a, b, f):
    if isinstance(a, list) and isinstance(b, list): return len(a) == len(b) and all(same(x, y, f) for x, y in zip(a, b))
    return a == b or bool(f) and isinstance(a, (int, float)) and isinstance(b, (int, float)) and abs(a - b) <= f
def tblnext(t, *first):
    A.bi = 0 if first else A.bi + 1
    if A.bi < len(A.blocks):
        n, flags, es = A.blocks[A.bi]
        return [[2, '.', n], [70, '.', flags], [-2, '.', next(iter(es), None)]]
def entnext(e=None):
    main = list(A.ents)
    if e is None: return main[0] if main else None
    if e in main: return main[main.index(e) + 1] if e != main[-1] else None
    for b in A.blocks:
        k = list(b[2])
        if e in k: return k[k.index(e) + 1] if e != k[-1] else None
def delete(e):
    if layer(data(e)[8]).Lock == T: raise PermissionError('on locked layer')
    A.deleted.append(e)
def catch(f, args):
    try: return call(f, args)
    except PermissionError as e: return e
def wcmatch(s, p):
    one = lambda m: re.escape(m[1]) if m[1] else '.*' if m[2] else r'\d' if m[3] == '#' else re.escape(m[3])
    return B(any(re.fullmatch(re.sub(r'`(.)|(\*)|(.)', one, q), s) for q in p.split(',')))

def key(k): assert k in dialogs[A.dlg], (A.dlg, k); return k
def new_dialog(name, i):
    A.dlg, A.tiles, A.acts, A.off, A.res = name, {k: '0' for k in dialogs[name]}, {}, set(), None
    return True
def start_dialog():
    while A.press:
        k, v = A.press.pop(0)
        assert k not in A.off, k + ' is disabled'
        env['$reason'] = 1; env['$value'] = v
        if k == 'double': k = 'files'; env['$reason'] = 4
        if v is not None: A.tiles[key(k)] = v
        if k in A.acts:
            for form in read_all(A.acts[k]): ev(form)
        elif k == 'cancel': return 0
        elif k == 'accept': return 1
        if A.res is not None: return A.res
    raise AssertionError('dialog still open')
def load_dialog(p): assert p == 'X:/Tools/Vsgn.CAD.dcl'; return 7

F.update({
    'vl-load-com': lambda: None, 'vlax-get-acad-object': lambda: 1, 'vla-get-activedocument': lambda x: 1,
    'vla-get-layers': lambda d: A.layers, 'vla-startundomark': lambda d: setattr(A, 'pre', None), 'ssgetfirst': lambda: [None, list(A.pre) if A.pre else None], 'vla-endundomark': lambda d: None,
    'vla-regen': lambda d, n: None, 'vla-delete': delete, 'vlax-ename->vla-object': lambda e: e,
    'vl-catch-all-apply': catch, 'vl-catch-all-error-p': lambda x: B(isinstance(x, Exception)),
    '=': lambda a, b: B(a == b), '/=': lambda a, b: B(a != b), '<': lambda a, b: B(a < b), '>': lambda a, b: B(a > b),
    'not': lambda x: B(not true(x)), 'null': lambda x: B(not true(x)),
    'car': lambda l: l[0], 'cadr': lambda l: l[1], 'caddr': lambda l: l[2], 'cadddr': lambda l: l[3], 'cdr': cdr,
    'cons': lambda a, b: [a] + (b or []), 'list': lambda *a: list(a), 'length': lambda l: len(l or []),
    'nth': lambda i, l: l[i], 'member': lambda a, l: B(a in (l or [])), 'mapcar': lambda f, l: [call(f, [x]) for x in l or []],
    'assoc': lambda k, l: next((r for r in l or [] if r[0] == k), None),
    'strcat': lambda *a: ''.join(a), 'itoa': lambda x: str(int(x)), 'atoi': lambda s: int((re.match(r'\s*[+-]?\d+', s) or ['0'])[0]), 'strcase': str.upper, 'read': lambda t: read_all(t)[0], 'command-s': command, 'vl-string-trim': lambda c, t: t.strip(c), 'wcmatch': wcmatch,
    'rtos': lambda v, *a: '%.*f' % (a[1] if len(a) > 1 else 4, v),
    'princ': lambda *a: A.out.append(a[0]) if a else None, 'alert': lambda s: A.out.append('ALERT ' + s),
    'getvar': lambda k: A.sv[k], 'setvar': lambda k, v: A.sv.__setitem__(k, v),
    'initget': lambda *a: None, 'getpoint': ask, 'getdist': ask, 'command': command, 'ssget': ssget,
    'sssetfirst': lambda a, b: None, 'ssadd': lambda *a: a[1].append(a[0]) if a else [], 'sslength': len, 'ssname': lambda s, i: s[i],
    '1+': lambda x: x + 1, '1-': lambda x: x - 1, '-': lambda a, b: a - b, '/': lambda a, b: a / b, 'logand': lambda a, b: a & b,
    'equal': lambda a, b, f=0: B(same(a, b, f)), 'distance': math.dist, 'trans': lambda p, a, b: p,
    'entget': lambda e, *apps: [[k, *v] if isinstance(v, list) else [k, '.', v] for k, v in data(e).items() if k not in ('more', 'box')] + [[10, *v] for v in data(e).get('more', [])], 'entnext': entnext, 'tblnext': tblnext,
    'tblsearch': lambda t, n: next(([[70, '.', (4 if l.Lock == T else 0) + (1 if l.Freeze == T else 0)]] for l in A.layers if l.n == n), None),
    'load_dialog': load_dialog, 'unload_dialog': lambda i: None, 'new_dialog': new_dialog, 'start_dialog': start_dialog,
    'done_dialog': lambda n: setattr(A, 'res', n), 'set_tile': lambda k, v: A.tiles.__setitem__(key(k), v),
    'get_tile': lambda k: A.tiles[key(k)], 'mode_tile': lambda k, m: (A.off.add if m == 1 else A.off.discard)(key(k)),
    'action_tile': lambda k, a: A.acts.__setitem__(key(k), a),
    'start_list': lambda k: (key(k), A.tiles.__setitem__(k, ''), setattr(A, 'rows', [])), 'add_list': lambda s: A.rows.append(s), 'end_list': lambda: None})
class Dim:
    def __init__(s, style='ISO-25', **sizes): s.style, s.sizes = style, sizes
def size(name):
    def get(e):
        d = data(e)['dim']
        if name not in d.sizes: raise PermissionError('no such property')
        return d.sizes[name]
    return get
def add(kind, name):
    if kind == 'layers': A.layers.append(Lay(name, N, N, T)); return A.layers[-1]
    if kind == 'styles': A.styles.setdefault(name, {0: 'STYLE', 2: name, 40: 3.0}); return name
    A.dimstyles[name] = {}; return name
def copy_from(new, source):
    A.source = source; st = data(source)['dim'].style if source != 1 else A.sv['DIMSTYLE']
    A.dimstyles[new] = {**A.dimstyles[st], 2: new}
def entmod(rec):
    d = {r[0]: cdr(r) for r in rec}; A.dimstyles[d[2]] = d; return rec
def entmake(rec):
    d = {r[0]: cdr(r) for r in rec}; assert 5 not in d; A.styles[d[2]] = d; return rec
def distof(s, m):
    try: return float(s)
    except ValueError: return None
def set_color(l, c): l.color = c
F.update({
    'vla-get-dimstyles': lambda d: 'dimstyles', 'vla-get-layers': lambda d: Layers(), 'vla-add': lambda c, n: add('layers' if isinstance(c, Layers) else c, n),
    'vla-copyfrom': copy_from, 'vla-put-color': set_color, 'vla-get-stylename': lambda e: data(e)['dim'].style,
    'vla-get-textheight': size('text'), 'vla-get-arrowheadsize': size('arrow'), 'vla-get-scalefactor': size('scale'), 'vla-get-primaryunitsprecision': size('dec'), 'vla-get-arrowhead1type': size('mark'), 'vla-get-arrowheadtype': size('mark2'),
    'vla-get-textstyles': lambda d: 'styles', 'vla-setfont': lambda st, f, b, i, c, pf: A.styles[st].update(font=f), 'vla-put-height': lambda st, h: A.styles[st].update({40: h}),
    'vla-put-layer': lambda e, n: A.moved.__setitem__(e, n), 'tblobjname': record, 'entmod': entmod, 'entmake': entmake,
    'subst': lambda new, old, l: [new if x is old else x for x in l], 'append': lambda a, b: a + b, 'reverse': lambda l: (l or [])[::-1],
    'cons': lambda a, b: [a] + b if isinstance(b, list) else [a] if b is None else [a, '.', b],
    'substr': lambda s, i, *n: s[i - 1:i - 1 + n[0]] if n else s[i - 1:], 'strlen': len, 'distof': distof, '*': lambda *a: math.prod(a),
    'vl-string-subst': lambda n, o, s: s.replace(o, n, 1), 'snvalid': lambda n: B(n and not re.search(r'[<>/\\":;?*|,=`]', n)),
    'vlr-command-reactor': lambda d, c: setattr(A, 'reactor', {r[0]: r[2] for r in c}) or 9, 'vlr-remove': lambda r: None})
class Layers(list):
    def __init__(s): super().__init__(A.layers)
F.update({
    'getfiled': lambda *a: (A.asked.append(a[1]), A.inp.pop(0))[1], 'vl-file-directory-p': lambda p: B(p in FOLDERS), 'vl-file-systime': lambda p: [2026, 11, 5, 20, 9, 0, 0, 0],
    'vl-directory-files': lambda f, p, k: (['.', '..'] + [d.rsplit('\\', 1)[1] for d in FOLDERS if d.rsplit('\\', 1)[0] == f] if k == -1 else [n for n in FOLDERS[f] if n.endswith('.pdf')]) or None, 'vl-string-right-trim': lambda c, t: t.rstrip(c), 'getint': ask, 'abs': abs, 'float': float, 'eq': lambda a, b: B(a is b or a == b), 'last': lambda l: l[-1],
    '/': lambda a, *b: math.prod([a] + [1 / x for x in b]) if any(isinstance(x, float) for x in (a, *b)) else a // b[0],
    '<=': lambda *a: B(all(x <= y for x, y in zip(a, a[1:]))), '>=': lambda a, b: B(a >= b), 'vl-sort': lambda l, f: sorted(l or []) if f == '<' else sorted(l or [], key=functools.cmp_to_key(lambda a, b: -1 if true(call(f, [a, b])) else 1)),
    'vla-getboundingbox': get_box, 'vla-scaleentity': scale_entity, 'vlax-3d-point': lambda p: p, 'vlax-safearray->list': lambda a: a, 'entlast': lambda: list(A.ents)[-1] if A.ents else None, 'findfile': lambda p: p if p in A.files else None,
    'vl-filename-directory': lambda p: p.rsplit('\\', 1)[0] if '\\' in p else '', 'vl-filename-base': lambda p: p.rsplit('\\', 1)[1].rsplit('.', 1)[0],
    'vl-string-search': lambda f, s: s.index(f) if f in s else None, 'min': min, 'max': max, '+': lambda a, b: a + b,
    'vla-get-documents': lambda a: 'docs', 'vla-open': lambda d, p: p, 'vla-activate': lambda p: A.opened.append(p), 'vla-zoomextents': lambda a: None})
for p in ('Lock', 'Freeze', 'LayerOn'):
    F['vla-get-' + p.lower()] = lambda l, p=p: getattr(l, p)
    F['vla-put-' + p.lower()] = lambda l, v, p=p: setattr(l, p, v)

reset()
for form in read_all(src): ev(form)
env['*vsgn-dir*'] = 'X:/Tools/'
LAYERS = state()

def run(name, **k):
    reset(**k); ev([S('c:' + name.lower())])
    assert not A.inp and A.sv['CMDECHO'] == 1 and state()[:3] == LAYERS and env.get('*vsgn-dcl*') is None
    text = ''.join(A.out); print(f'{name:13}', text.replace('\n', ' / ')); return text
factor = lambda: A.cmds[0][0][-1]
OK = ('accept', None); CANCEL = ('cancel', None)

# ---------- Drawing Units ----------
run('QUICKUNITS', user=[('to', '0'), ('scale', '1'), OK])
assert factor() == 1000 and A.sv['INSUNITS'] == 4 and A.sv['LUNITS'] == 2 and set(A.cmds[0][1]) == {(N, N, T)}
run('QUICKUNITS', user=[('to', '3'), OK]); assert not A.cmds and A.sv['INSUNITS'] == 1 and A.sv['LUNITS'] == 4
run('QUICKUNITS', user=[CANCEL]); assert A.sv['INSUNITS'] == 6
# Unit not set: scaling waits until the source unit is chosen
run('QUICKUNITS', ins=0, user=[('to', '2'), ('scale', '1'), OK, ('from', '4'), OK])
assert abs(factor() - .0254) < 1e-12 and A.sv['INSUNITS'] == 6
run('QUICKUNITS', tile=0, user=[('to', '1'), OK]); assert 'scale' in A.off and A.sv['INSUNITS'] == 5

# ---------- Scale by 2 Points ----------
run('SCALE2P', q=[['a', 'b'], [0, 0, 0], [3, 4, 0], 1250.0]); assert A.cmds[0][0][1] == ['a'] and factor() == 250
run('SCALE2P', pre=['a', 'c'], q=[[1, 1, 0], [1, 3, 0], 1.0]); assert factor() == .5
for q in ([['a'], [1, 1, 0], [1, 1, 0]], [['b']], [None]):
    run('SCALE2P', q=q); assert not A.cmds

# Several objects keep their arrangement, also when the SCALE command skips some of them
def boxed(x): return {0: 'LINE', 8: '0', 410: 'Model', 'box': ([x, 0.0, 0.0], [x + 10.0, 5.0, 0.0])}
MANY = {'m%d' % i: boxed(20.0 * i) for i in range(5)}
for STUCK in ((), ()), (('m1', 'm3'), ()), (tuple(MANY), ()):
    run('SCALE2P', ents={**MANY, 'ray': {0: 'RAY', 8: '0', 410: 'Model'}}, q=[[*MANY, 'ray'], [0.0, 0.0, 0.0], [10.0, 0.0, 0.0], 25.0])
    assert [A.ents[k]['box'] for k in MANY] == [([50.0 * i, 0.0, 0.0], [50.0 * i + 25.0, 12.5, 0.0]) for i in range(5)] and A.sv['PICKADD'] == 0
STUCK = (('m1',), ('m1',)); assert 'ALERT 1 object could not' in run('SCALE2P', ents=MANY, q=[list(MANY), [0.0, 0.0, 0.0], [10.0, 0.0, 0.0], 25.0])
STUCK = ((), ())
# Selected before the command: no second selection, even when only the grips are left
for GRIPS_ONLY in (False, True):
    out = run('SCALE2P', ents=MANY, pre=list(MANY), q=[[0.0, 0.0, 0.0], [10.0, 0.0, 0.0], 25.0])
    assert 'Select objects' not in out and '5 objects scaled' in out
GRIPS_ONLY = False

# ---------- Remove Solids ----------
E = {'h1': hatch('0'), 'h2': hatch('K'), 'h3': hatch('0', 'Sheet 1'), 'g': hatch('0', grad=1), 'p': hatch('0', solid=0), **LINES}
BK = [('Door', 0, {'b1': hatch('0'), 'b2': hatch('0', solid=0), 'b3': hatch('Z')}), ('*U7', 1, {'b4': hatch('0')}),
      ('*D3', 1, {'d': hatch('0')}), ('Xref', 4, {'x': hatch('0')}), ('Xref|Door', 0, {'y': hatch('0')}), ('Empty', 0, {})]
run('REMOVESOLIDS', ents=E, blocks=BK, user=[OK]); assert sorted(A.deleted) == ['b1', 'b3', 'b4', 'h1', 'h3'], A.deleted
run('REMOVESOLIDS', ents=E, blocks=BK, user=[('block', '0'), ('locked', '1'), OK]); assert sorted(A.deleted) == ['h1', 'h2', 'h3']
run('REMOVESOLIDS', ents=E, blocks=BK, user=[CANCEL]); assert not A.deleted
run('REMOVESOLIDS', ents={'h2': hatch('K')}, user=[('locked', '1'), OK]); assert A.deleted == ['h2']
assert 'ALERT' in run('REMOVESOLIDS')

# ---------- Quick Dim Style ----------
def dim(lay='0', **k): return {0: 'DIMENSION', 8: lay, 410: 'Model', 'dim': Dim(**k)}
D = {'d1': dim(text=2.5, scale=5.0, mark=4, dec=2), 'd2': dim('K', text=2.5, scale=1.0)}
new = lambda: A.dimstyles[A.sv['DIMSTYLE']]
run('QUICKDIM', ents=D, q=[['d1', 'd2']], user=[OK])  # Same look with scale 1: 2.5 x 5
assert A.sv['DIMSTYLE'] == 'ISO-25_T12.5_P2_ArchTick' and new()[40] == 1
run('QUICKDIM', ents=D, q=[['d1', 'd2']], user=[('text', '3,5'), ('mark', '3'), ('precision', '0'), OK])
assert A.sv['DIMSTYLE'] == 'ISO-25_T3.5_P0_Dot', A.sv['DIMSTYLE']
assert {v: new()[c] for v, c in DIMVARS.items()} == dict(DIMTXT=3.5, DIMASZ=1.75, DIMSCALE=1, DIMGAP=1.75, DIMDLE=1.75, DIMEXE=1.75, DIMTIH=0, DIMTOH=0,
    DIMTSZ=0, DIMSAH=0, DIMBLK=('BLOCK', '_DOT'), DIMDEC=0, DIMCLRD=256, DIMCLRE=256, DIMCLRT=256, DIMTXSTY=('STYLE', 'VSGN-ARIAL'))
assert A.source == 'd1' and A.moved == {'d1': 'VSGN-DIM'} and A.cmds[-1] == ('_.-DIMSTYLE', '_Apply', ['d1'], '')
assert layer('VSGN-DIM').color == 1 and A.sv['DIMLAYER'] == 'VSGN-DIM' and A.dimstyles['ISO-25'][140] == 2.5
# New dimensions only; the older commands use the layer too
run('QUICKDIM', q=[None], user=[('text', '5'), OK])
assert A.sv['DIMSTYLE'] == 'ISO-25_T5_P2_Closed' and A.source == 1 and not A.moved
event = lambda n, c: call(A.reactor[n], [None, [c]])
A.reactor = {r: f for r, f in ((':vlr-commandwillstart', 'vsgn:dim-start'), (':vlr-commandended', 'vsgn:dim-end'))}
event(':vlr-commandwillstart', 'DIMLINEAR'); assert A.sv['CLAYER'] == 'VSGN-DIM'
event(':vlr-commandended', 'ZOOM'); assert A.sv['CLAYER'] == 'VSGN-DIM'
event(':vlr-commandended', 'DIMLINEAR'); assert A.sv['CLAYER'] == '0'
event(':vlr-commandwillstart', 'LINE'); assert A.sv['CLAYER'] == '0'
A.sv['DIMLAYER'] = '.'; event(':vlr-commandwillstart', 'DIMLINEAR'); assert A.sv['CLAYER'] == '0'
# Bad input keeps the dialog open; a taken name needs another one
run('QUICKDIM', q=[None], user=[('text', 'abc'), OK, ('text', '4'), ('name', 'ISO-25'), OK, ('name', 'a*b'), OK, ('name', 'My Dim'), OK])
assert A.sv['DIMSTYLE'] == 'My Dim' and A.dimstyles['ISO-25'][140] == 2.5
# Endings do not stack, also from older versions; annotative (scale 0) keeps its size; radius dimensions have another property
for old in ('ISO-25_T5_A2.5_P2_S5', 'ISO-25_T5_P2_Closed', 'ISO-25_T5_A2'):
    run('QUICKDIM', ents={'o': dim(style=old, text=5.0, scale=0.0, mark2=5)}, pre=['o'], user=[CANCEL])
    assert not A.cmds and A.tiles['name'] == 'ISO-25_T5_P2_Oblique'
# Drawing settings: oblique strokes, a text style with a fixed height
reset_old = reset
def reset(**k): reset_old(**k); A.sv['DIMTSZ'] = 1.0; A.styles['Standard'][40] = 3.0
run('QUICKDIM', q=[None], user=[('text', '6'), OK])
assert A.sv['DIMSTYLE'] == 'ISO-25_T6_P2_Oblique' and new()[142] == 0 and new()[342] == ('BLOCK', '_OBLIQUE')
assert A.styles['VSGN-ARIAL'] == {0: 'STYLE', 2: 'VSGN-ARIAL', 40: 0.0, 'font': 'Arial'} and A.styles['Standard'][40] == 3
# A style of this tool with the same proposed name is updated, or reused when nothing differs
def reset(**k): reset_old(**k); A.dimstyles['ISO-25_T5_P2_Closed'] = {**A.dimstyles['ISO-25'], 2: 'ISO-25_T5_P2_Closed', 140: 5.0}; A.source = None
run('QUICKDIM', q=[None], user=[('text', '5'), OK])
assert A.source is None and new()[340] == ('STYLE', 'VSGN-ARIAL') and new()[147] == 2.5
good = dict(new())
def reset(**k): reset_old(**k); A.dimstyles['ISO-25_T5_P2_Closed'] = dict(good); A.styles['VSGN-ARIAL'] = {2: 'VSGN-ARIAL'}
run('QUICKDIM', q=[None], user=[('text', '5'), OK]); assert [c[1] for c in A.cmds] == ['_Restore'], A.cmds
reset = reset_old
run('QUICKDIM', ents=D, q=[['d2']]); assert not A.cmds

# ---------- PDF to CAD ----------
def text(t): return {0: 'MTEXT', 1: t, 8: '0', 410: 'Model', 10: [30.0, 30.0, 0.0]}
def line(x, y): return {0: 'LWPOLYLINE', 8: '0', 410: 'Model', 10: [x, y]}
SHEET = {'p1': line(0.0, 0.0), 'p2': line(821.0, 574.0)}
PATH = 'C:\\Plans\\A-101.pdf'; PRESENT = [PATH]
names = lambda: [c[0] if isinstance(c[0], str) else c[0][0] for c in A.cmds]
untouched = lambda: A.sv['FILEDIA'] == 1 and A.sv['PDFIMPORTFILTER'] == 8 and A.sv['OSMODE'] == 35 and A.cmds[-1] == ('_.UNDO', '_Back')
PDF = {**SHEET, 't1': text('SCALE 1 : 100 @ A1'), 't2': text('1:20'), 't3': text('RAMP 1:12'), 't4': text('1:20'), 't5': text('11:30')}
run('PDF2CAD', user=[('path', PATH), OK, OK])
assert A.tiles['found'] == 'Scale written on the sheet: 1:20, 1:100' and A.tiles['size'].endswith('821 x 574 mm'), A.tiles
scale = next(c for c in A.cmds if isinstance(c[0], tuple))[0]
assert scale[-1] == 100 and scale[1] == list(PDF) and A.saved_units == 4 and untouched()
assert A.opened == ['C:\\Plans\\A-101.dwg'] and names() == ['_.UNDO', '_.UCS', '_.-PDFIMPORT', '_.SCALE', '_.-WBLOCK', '_.UNDO']
# Dimensions decide: strings and grids of 8400 / 7200 / 6000 on a sheet printed at half size
def number(t, x, y, vertical=False):
    w, h = len(t) * 1.8, 2.5
    if vertical: w, h = h, w
    return {**text(t), 'box': ([x - w / 2, y - h / 2, 0.0], [x + w / 2, y + h / 2, 0.0])}
def sheet(real, written, spans=(8400, 7200, 6000, 8400), noise=True, shift=0.0):
    d = {**SHEET}
    if written: d['s'] = text('SCALE 1:%d' % written)
    x = y = 50.0
    for i, v in enumerate(spans):
        length = v / real
        for k, at in ((0, x), (1, x + length)): d[f'v{i}{k}'] = line2(at, 40.0, at, 300.0)
        for k, at in ((0, y), (1, y + length)): d[f'h{i}{k}'] = {0: 'LINE', 8: '0', 410: 'Model', 10: [30.0, at, 0.0], 11: [300.0, at, 0.0]}
        d[f'n{i}'] = number('{\\fArial;%d,%03d}' % divmod(v, 1000), x + length / 2 + shift, 45.0)
        d[f'm{i}'] = number(str(v), 35.0, y + length / 2, True)
        x += length; y += length
    if noise:
        for i in range(6): d[f'z{i}'] = number(str(2026 + 977 * i), 400.0 + 31 * i, 500.0 - 17 * i)
        for i in range(40): d[f'w{i}'] = line2(60.0 + 7.3 * i, 20.0, 60.0 + 7.3 * i, 90.0)
    return d
def line2(x1, y1, x2, y2): return {0: 'LWPOLYLINE', 8: '0', 410: 'Model', 10: [x1, y1], 'more': [[x2, y2]]}
got = lambda: next(c for c in A.cmds if isinstance(c[0], tuple))[0][-1]
for real, written, kw in ((100, 100, {}), (200, 100, {}), (200.24, 100, {}), (50, 0, {}), (141.42, 100, {'shift': 1.0}), (75.3, 0, {})):
    PDF = sheet(real, written, **kw); run('PDF2CAD', user=[('path', PATH), OK, OK])
    assert abs(got() - real) < real * 1e-4, (real, got(), A.tiles)
    assert ('differ' in A.tiles['hint']) == (written not in (0, real)), A.tiles
# Random numbers without matching lines are not trusted
PDF = {k: v for k, v in sheet(100, 50).items() if k[0] not in 'nmhv'}; run('PDF2CAD', user=[('path', PATH), OK, OK])
assert got() == 50 and 'No readable' in A.tiles['real']
# Page 2, name taken, inches, no scale on the sheet
PDF = {'p1': line(0.0, 0.0), 'p2': line(33.0, 23.0)}; PRESENT = [PATH, 'C:\\Plans\\A-101_P2.dwg']
run('PDF2CAD', user=[('path', '"' + PATH + '"'), ('page', '2'), OK, ('scale', 'x'), OK, ('scale', '50'), OK])
assert abs(next(c for c in A.cmds if isinstance(c[0], tuple))[0][-1] - 1270) < 1e-9 and A.opened == ['C:\\Plans\\A-101_P2_2.dwg']
run('PDF2CAD', user=[('path', PATH), OK, CANCEL]); assert not A.opened and '_.-WBLOCK' not in names() and untouched()
PDF = {'i': {0: 'IMAGE', 10: [0.0, 0.0, 0.0]}}; assert 'scanned' in run('PDF2CAD', user=[('path', PATH), OK]) and untouched()
PDF = {}; assert 'Nothing' in run('PDF2CAD', user=[('path', PATH), OK]) and untouched()
run('PDF2CAD', user=[CANCEL]); assert not A.cmds
# The list: wrong path, Browse, filter, folders, double-click
PDF = {**SHEET}; PLANS = 'C:\\Plans'; env['*vsgn-pdf-dir*'] = None
run('PDF2CAD', q=[PATH], user=[('path', 'nothing'), OK, ('browse', None), OK]); assert A.opened and A.asked == ['C:\\Work\\'], A.asked
env['*vsgn-pdf-dir*'] = None
run('PDF2CAD', user=[('path', '"C:\\Plans\\"'), OK, OK, ('files', '2'), OK, OK]); assert A.opened == ['C:\\Plans\\A-101.dwg']
rows = []; keep = F['done_dialog']; F['done_dialog'] = lambda n: (rows.append(list(A.rows)), keep(n))[1]
run('PDF2CAD', user=[('double', '2'), OK])  # The folder is remembered
assert rows[0] == ['[ Up one folder ]', '[ Old ]', 'A-101.pdf\t2026-11-20', 'B-2.pdf\t2026-11-20'] and A.opened == ['C:\\Plans\\A-101.dwg'], rows
run('PDF2CAD', user=[('filter', 'b-2'), ('files', '2'), OK, OK]); assert A.opened == ['C:\\Plans\\B-2.dwg']
run('PDF2CAD', user=[('double', '1'), ('double', '1'), OK]); assert A.opened == ['C:\\Plans\\Old\\A-100.dwg']
run('PDF2CAD', user=[('double', '0'), ('page', '3'), ('double', '2'), OK]); assert A.opened == ['C:\\Plans\\A-101_P3.dwg']
F['done_dialog'] = keep
# Several files: sure ones first, then the unsure one is asked; a scan is reported
SHEETS = {'C:\\Plans\\A-101.pdf': {**SHEET, 's': text('SCALE 1:50')}, 'C:\\Plans\\B-2.pdf': sheet(200, 100)}
run('PDF2CAD', user=[('all', None), OK, ('scale', '50'), OK, OK])
imports = [c[2] for c in A.cmds if c[0] == '_.-PDFIMPORT']; saved = [c[1] for c in A.cmds if c[0] == '_.-WBLOCK']
assert [i[9:] for i in imports] == ['A-101.pdf', 'B-2.pdf', 'A-101.pdf'] and [i[9:] for i in saved] == ['B-2.dwg', 'A-101.dwg'] and not A.opened
assert A.rows == ['Saved\tB-2\t1:200, measured from 8 dimensions (sheet says 1:100)', 'Saved\tA-101\t1:50'] and list(A.ents) == list(LINES), A.rows
assert A.tiles['total'].startswith('2 of 2') and A.sv['OSMODE'] == 35
SHEETS['C:\\Plans\\A-101.pdf'] = {'i': {0: 'IMAGE', 10: [0.0, 0.0, 0.0]}}
run('PDF2CAD', user=[('files', '1 2 3'), OK, ('results', '1'), ('open', None)]); assert A.opened == ['C:\\Plans\\B-2.dwg']
assert A.rows[0].startswith('NOT SAVED\tA-101\tThis page is a scanned'); SHEETS = {}
# Two picked points give the exact scale; Esc while picking changes nothing
run('PDF2CAD', q=[[0.0, 0.0, 0.0], [86.0, 0.0, 0.0], 8601.0], user=[('path', PATH), OK, ('pick', None), OK])
assert abs(got() - 8601 / 86) < 1e-4 and 'by you' in A.tiles['real'] and A.sv['OSMODE'] == 35
run('PDF2CAD', q=[None], user=[('path', PATH), OK, ('pick', None), OK]); assert got() == 100
# The drawing from the site: 8600 and 9000 on a page that is 0.0113% too large
PDF = sheet(100 / 1.000113, 100, (8600, 9000, 9000, 4500)); run('PDF2CAD', user=[('path', PATH), OK, OK])
assert abs(got() * 86.0 * 1.000113 - 8600) < 0.02, got()
assert 'Model tab' in run('PDF2CAD', tile=0)

# ---------- Ribbon, script and icons fit together ----------
missing = []
for b in ET.parse(TOOLS / 'Ribbon.xml').getroot().iter('Button'):
    assert isinstance(env.get('c:' + b.get('command').lower()), tuple), 'no script for ' + b.get('command')
    names = [f"{b.get('icon')}_{t}_{p}_{s}.png" for t in ('dark', 'light') for p in (100, 125, 150, 200) for s in (32, 16)]
    missing += [n for n in names if not (TOOLS / 'Icons' / n).exists()]
assert not missing, 'missing icons: ' + ' '.join(missing)
print('ALL OK')
