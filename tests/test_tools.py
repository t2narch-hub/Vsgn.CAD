"""Runs the AutoLISP tools in a small simulator with a mocked AutoCAD.
It checks the logic and that script, dialogs, ribbon and icons fit together. It is not AutoCAD."""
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
        if t[0] == '"': return t[1:-1].replace('\\n', '\n'), i + 1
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

class A: pass  # Current state of the mocked application
LINES = {'a': {0: 'LINE', 8: '0', 410: 'Model'}, 'b': {0: 'LINE', 8: 'K', 410: 'Model'}, 'c': {0: 'LINE', 8: 'Z', 410: 'Model'}}
def hatch(lay, tab='Model', solid=1, grad=0): return {0: 'HATCH', 8: lay, 410: tab, 70: solid, 450: grad}

def reset(ins=6, q=(), pre=None, tile=1, ents=LINES, blocks=(), user=()):
    """q: answers to prompts. user: dialog actions in order, as (tile, value)."""
    A.sv = {'INSUNITS': ins, 'CMDECHO': 1, 'CMDACTIVE': 0, 'TILEMODE': tile, 'LUNITS': 4}
    A.inp, A.pre, A.press, A.ents, A.blocks = list(q), pre, list(user), ents, list(blocks)
    A.cmds, A.out, A.deleted, A.off, A.dlg = [], [], [], set(), None
    A.layers = [Lay('0', N, N, T), Lay('K', T, N, T), Lay('Z', N, T, N)]

state = lambda: [(l.Lock, l.Freeze, l.LayerOn) for l in A.layers]
layer = lambda n: next(l for l in A.layers if l.n == n)
data = lambda e: A.ents.get(e) or next(b[2][e] for b in A.blocks if e in b[2])

def ssget(*a):
    if a and a[0] == '_I': return list(A.pre) if A.pre else None
    if a and a[0] == '_X':
        return [e for e, d in A.ents.items() if all(d[f[0]] == f[2] for f in a[1])] or None
    return A.inp.pop(0)
def command(*a):
    if a[0] == '_.SCALE': A.cmds.append((a, state()))
def ask(*a): A.out.append(a[-1]); return A.inp.pop(0)
def tblnext(t, *first):
    A.bi = 0 if first else A.bi + 1
    if A.bi < len(A.blocks):
        n, flags, es = A.blocks[A.bi]
        return [[2, '.', n], [70, '.', flags], [-2, '.', next(iter(es), None)]]
def entnext(e):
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
    one = lambda m: re.escape(m[1]) if m[1] else '.*' if m[2] else re.escape(m[3])
    return B(any(re.fullmatch(re.sub(r'`(.)|(\*)|(.)', one, q), s) for q in p.split(',')))

def key(k): assert k in dialogs[A.dlg], (A.dlg, k); return k
def new_dialog(name, i):
    A.dlg, A.tiles, A.acts, A.off, A.res = name, {k: '0' for k in dialogs[name]}, {}, set(), None
    return True
def start_dialog():
    for k, v in A.press:
        assert k not in A.off, k + ' is disabled'
        if v is not None: A.tiles[key(k)] = v
        if k in A.acts: ev(read_all(A.acts[k])[0])
        elif k == 'cancel': return 0
        if A.res is not None: return A.res
    raise AssertionError('dialog still open')
def load_dialog(p): assert p == 'X:/Tools/Vsgn.CAD.dcl'; return 7

F.update({
    'vl-load-com': lambda: None, 'vlax-get-acad-object': lambda: 1, 'vla-get-activedocument': lambda x: 1,
    'vla-get-layers': lambda d: A.layers, 'vla-startundomark': lambda d: None, 'vla-endundomark': lambda d: None,
    'vla-regen': lambda d, n: None, 'vla-delete': delete, 'vlax-ename->vla-object': lambda e: e,
    'vl-catch-all-apply': catch, 'vl-catch-all-error-p': lambda x: B(isinstance(x, Exception)),
    '=': lambda a, b: B(a == b), '/=': lambda a, b: B(a != b), '<': lambda a, b: B(a < b), '>': lambda a, b: B(a > b),
    'not': lambda x: B(not true(x)), 'null': lambda x: B(not true(x)),
    'car': lambda l: l[0], 'cadr': lambda l: l[1], 'caddr': lambda l: l[2], 'cadddr': lambda l: l[3], 'cdr': cdr,
    'cons': lambda a, b: [a] + (b or []), 'list': lambda *a: list(a), 'length': lambda l: len(l or []),
    'nth': lambda i, l: l[i], 'member': lambda a, l: B(a in (l or [])), 'mapcar': lambda f, l: [call(f, [x]) for x in l],
    'assoc': lambda k, l: next((r for r in l or [] if r[0] == k), None),
    'strcat': lambda *a: ''.join(a), 'itoa': lambda x: str(int(x)), 'atoi': int, 'strcase': str.upper, 'wcmatch': wcmatch,
    'rtos': lambda v, *a: '%.*f' % (a[1] if len(a) > 1 else 4, v),
    'princ': lambda *a: A.out.append(a[0]) if a else None, 'alert': lambda s: A.out.append('ALERT ' + s),
    'getvar': lambda k: A.sv[k], 'setvar': lambda k, v: A.sv.__setitem__(k, v),
    'initget': lambda *a: None, 'getpoint': ask, 'getdist': ask, 'command': command, 'ssget': ssget,
    'sssetfirst': lambda a, b: None, 'ssadd': lambda *a: a[1].append(a[0]) if a else [], 'sslength': len, 'ssname': lambda s, i: s[i],
    '1+': lambda x: x + 1, '1-': lambda x: x - 1, '-': lambda a, b: a - b, '/': lambda a, b: a / b, 'logand': lambda a, b: a & b,
    'equal': lambda a, b, f=0: B(abs(a - b) <= f if f else a == b), 'distance': math.dist, 'trans': lambda p, a, b: p,
    'entget': lambda e: [[k, '.', v] for k, v in data(e).items()], 'entnext': entnext, 'tblnext': tblnext,
    'tblsearch': lambda t, n: [[70, '.', 4 if layer(n).Lock == T else 0]],
    'load_dialog': load_dialog, 'unload_dialog': lambda i: None, 'new_dialog': new_dialog, 'start_dialog': start_dialog,
    'done_dialog': lambda n: setattr(A, 'res', n), 'set_tile': lambda k, v: A.tiles.__setitem__(key(k), v),
    'get_tile': lambda k: A.tiles[key(k)], 'mode_tile': lambda k, m: (A.off.add if m == 1 else A.off.discard)(key(k)),
    'action_tile': lambda k, a: A.acts.__setitem__(key(k), a),
    'start_list': key, 'add_list': lambda s: None, 'end_list': lambda: None})
for p in ('Lock', 'Freeze', 'LayerOn'):
    F['vla-get-' + p.lower()] = lambda l, p=p: getattr(l, p)
    F['vla-put-' + p.lower()] = lambda l, v, p=p: setattr(l, p, v)

reset()
for form in read_all(src): ev(form)
env['*vsgn-dir*'] = 'X:/Tools/'
LAYERS = state()

def run(name, **k):
    reset(**k); ev([S('c:' + name.lower())])
    assert not A.inp and A.sv['CMDECHO'] == 1 and state() == LAYERS and env.get('*vsgn-dcl*') is None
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

# ---------- Remove Solids ----------
E = {'h1': hatch('0'), 'h2': hatch('K'), 'h3': hatch('0', 'Sheet 1'), 'g': hatch('0', grad=1), 'p': hatch('0', solid=0), **LINES}
BK = [('Door', 0, {'b1': hatch('0'), 'b2': hatch('0', solid=0), 'b3': hatch('Z')}), ('*U7', 1, {'b4': hatch('0')}),
      ('*D3', 1, {'d': hatch('0')}), ('Xref', 4, {'x': hatch('0')}), ('Xref|Door', 0, {'y': hatch('0')}), ('Empty', 0, {})]
run('REMOVESOLIDS', ents=E, blocks=BK, user=[OK]); assert sorted(A.deleted) == ['b1', 'b3', 'b4', 'h1', 'h3'], A.deleted
run('REMOVESOLIDS', ents=E, blocks=BK, user=[('block', '0'), ('locked', '1'), OK]); assert sorted(A.deleted) == ['h1', 'h2', 'h3']
run('REMOVESOLIDS', ents=E, blocks=BK, user=[CANCEL]); assert not A.deleted
run('REMOVESOLIDS', ents={'h2': hatch('K')}, user=[('locked', '1'), OK]); assert A.deleted == ['h2']
assert 'ALERT' in run('REMOVESOLIDS')

# ---------- Ribbon, script and icons fit together ----------
missing = []
for b in ET.parse(TOOLS / 'Ribbon.xml').getroot().iter('Button'):
    assert isinstance(env.get('c:' + b.get('command').lower()), tuple), 'no script for ' + b.get('command')
    names = [f"{b.get('icon')}_{t}_{p}_{s}.png" for t in ('dark', 'light') for p in (100, 125, 150, 200) for s in (32, 16)]
    missing += [n for n in names if not (TOOLS / 'Icons' / n).exists()]
assert not missing, 'missing icons: ' + ' '.join(missing)
print('ALL OK')
