"""Load the exported DEV public/private schema into the local supabase/postgres lab (no rows).
Usage: python3 -I lab_load.py <dev_schema.json> <dsn>"""
import json, re, sys
import psycopg

schema = json.load(open(sys.argv[1]))
dsn = sys.argv[2]
conn = psycopg.connect(dsn, autocommit=True)
log = []

def run(sql):
    try:
        conn.execute(sql)
        return None
    except Exception as e:  # noqa: BLE001
        return str(e).split('\n')[0]

def q(name):
    return '"' + name.replace('"', '""') + '"'

# Phase A: schema and extensions (superuser part)
for stmt in [
    "CREATE SCHEMA IF NOT EXISTS private AUTHORIZATION postgres",
    "CREATE EXTENSION IF NOT EXISTS postgis WITH SCHEMA extensions",
    "CREATE EXTENSION IF NOT EXISTS pg_net",
    "CREATE EXTENSION IF NOT EXISTS pg_cron",
    "CREATE EXTENSION IF NOT EXISTS pgcrypto WITH SCHEMA extensions",
    'CREATE EXTENSION IF NOT EXISTS "uuid-ossp" WITH SCHEMA extensions',
]:
    err = run(stmt)
    if err:
        log.append(('ext', stmt, err))

conn.execute("SET ROLE postgres")
conn.execute("SET check_function_bodies = off")

# Phase B: standalone sequences (identity sequences come with their columns)
for s in schema['sequences']:
    if s['identity']:
        continue
    stmt = (f"CREATE SEQUENCE IF NOT EXISTS {q(s['schema'])}.{q(s['name'])} AS {s['type']} INCREMENT {s['inc']} "
            f"MINVALUE {s['min']} MAXVALUE {s['max']} START {s['start']} CACHE {s['cache']}{' CYCLE' if s['cycle'] else ''}")
    err = run(stmt)
    if err:
        log.append(('seq', s['name'], err))

def table_sql(t):
    cols = []
    for c in t['columns']:
        part = f"{q(c['name'])} {c['type']}"
        if c.get('collation'):
            part += f' COLLATE {q(c["collation"])}'
        if c['identity'] in ('a', 'd'):
            part += ' GENERATED ' + ('ALWAYS' if c['identity'] == 'a' else 'BY DEFAULT') + ' AS IDENTITY'
        elif c['generated'] == 's':
            part += f" GENERATED ALWAYS AS ({c['default']}) STORED"
        elif c['default'] is not None:
            part += f" DEFAULT {c['default']}"
        if c['notnull']:
            part += ' NOT NULL'
        cols.append(part)
    return f"CREATE TABLE {q(t['schema'])}.{q(t['name'])} (\n  " + ',\n  '.join(cols) + '\n)'

# Phase C: tables and functions until no progress (row types / defaults depend on each other)
pending = [('table', t['schema'] + '.' + t['name'], table_sql(t)) for t in schema['tables']]
pending += [('function', f['sig'], f['def']) for f in schema['functions']]
while pending:
    failed = []
    for kind, name, sql in pending:
        err = run(sql)
        if err:
            failed.append((kind, name, sql, err))
    if len(failed) == len(pending):
        for kind, name, _, err in failed:
            log.append((kind, name, err))
        break
    pending = [(k, n, s) for k, n, s, _ in failed]

# Phase D: constraints, non-FK first, then FK
cons = [(t, c) for t in schema['tables'] for c in (t['constraints'] or [])]
for want in (('p', 'u', 'x', 'c', 't'), ('f',)):
    for t, c in cons:
        if c['type'] not in want:
            continue
        err = run(f"ALTER TABLE {q(t['schema'])}.{q(t['name'])} ADD CONSTRAINT {q(c['name'])} {c['def']}")
        if err:
            log.append(('constraint', t['name'] + '.' + c['name'], err))

# Phase E: owned sequences, indexes, views, triggers, RLS, policies
for s in schema['sequences']:
    if s['owned'] and not s['identity']:
        err = run(f"ALTER SEQUENCE {q(s['schema'])}.{q(s['name'])} OWNED BY {s['owned']['table']}.{q(s['owned']['column'])}")
        if err:
            log.append(('owned', s['name'], err))
for t in schema['tables']:
    for idx in t['indexes'] or []:
        err = run(idx)
        if err:
            log.append(('index', t['name'], err))
for v in schema['views']:
    kw = 'MATERIALIZED VIEW' if v['kind'] == 'm' else 'VIEW'
    err = run(f"CREATE {kw} {q(v['schema'])}.{q(v['name'])} AS {v['def']}")
    if err:
        log.append(('view', v['name'], err))
for t in schema['tables']:
    full = f"{q(t['schema'])}.{q(t['name'])}"
    for trg in t['triggers'] or []:
        err = run(trg)
        if err:
            log.append(('trigger', t['name'], err))
    if t['rls']:
        run(f"ALTER TABLE {full} ENABLE ROW LEVEL SECURITY")
    if t['forcerls']:
        run(f"ALTER TABLE {full} FORCE ROW LEVEL SECURITY")
    for p in t['policies'] or []:
        cmd = {'r': 'SELECT', 'a': 'INSERT', 'w': 'UPDATE', 'd': 'DELETE', '*': 'ALL'}[p['cmd']]
        roles = ', '.join('PUBLIC' if r == 'public' else q(r) for r in p['roles'])
        sql = (f"CREATE POLICY {q(p['name'])} ON {full} AS {'PERMISSIVE' if p['permissive'] else 'RESTRICTIVE'} "
               f"FOR {cmd} TO {roles}")
        if p['using']:
            sql += f" USING ({p['using']})"
        if p['check']:
            sql += f" WITH CHECK ({p['check']})"
        err = run(sql)
        if err:
            log.append(('policy', t['name'] + '.' + p['name'], err))

# Phase F: exact ACLs (the image's default privileges must not leak in)
PRIV = {'r': 'SELECT', 'a': 'INSERT', 'w': 'UPDATE', 'd': 'DELETE', 'D': 'TRUNCATE', 'x': 'REFERENCES', 't': 'TRIGGER',
        'm': 'MAINTAIN', 'X': 'EXECUTE', 'U': 'USAGE', 'C': 'CREATE'}
ROLES = 'PUBLIC, anon, authenticated, service_role'

def grants(acl, target):
    out = []
    if acl is None:
        return out
    for item in re.findall(r'([^,{}]*=[^,{}]*)', acl):
        grantee, rest = item.split('=', 1)
        privs = rest.split('/')[0].replace('*', '')
        grantee = 'PUBLIC' if grantee == '' else q(grantee.strip('"'))
        if grantee == q('postgres'):
            continue
        names = [PRIV[ch] for ch in privs if ch in PRIV]
        if names:
            out.append(f"GRANT {', '.join(names)} ON {target} TO {grantee}")
    return out

for t in schema['tables']:
    full = f"TABLE {q(t['schema'])}.{q(t['name'])}"
    run(f"REVOKE ALL ON {full} FROM {ROLES}")
    for g in grants(t['acl'], full):
        err = run(g)
        if err:
            log.append(('grant', t['name'], err))
    # Column privileges (R01: authenticated reads only named columns of needs and others). Without them every
    # SECURITY INVOKER reader fails in the lab with "permission denied" although DEV answers.
    for c in t['columns']:
        for g in grants(c.get('acl'), full):
            verb, rest = g.split(' ON ', 1)
            err = run(f"{verb} ({q(c['name'])}) ON {rest}")
            if err:
                log.append(('colgrant', t['name'] + '.' + c['name'], err))
for s in schema['sequences']:
    full = f"SEQUENCE {q(s['schema'])}.{q(s['name'])}"
    run(f"REVOKE ALL ON {full} FROM {ROLES}")
    for g in grants(s['acl'], full):
        run(g)
for f in schema['functions']:
    target = ('PROCEDURE ' if f['kind'] == 'p' else 'FUNCTION ') + f['sig']
    run(f"REVOKE ALL ON {target} FROM {ROLES}")
    if f['acl'] is None:
        run(f"GRANT EXECUTE ON {target} TO PUBLIC")
    for g in grants(f['acl'], target):
        err = run(g)
        if err:
            log.append(('fgrant', f['sig'], err))
for s in schema['schemas']:
    if s['name'] == 'private':
        run("REVOKE ALL ON SCHEMA private FROM PUBLIC")
        for g in grants(s['acl'], 'SCHEMA private'):
            run(g)

conn.execute('RESET ROLE')
# DEV keeps a NULL ACL (implicit PUBLIC EXECUTE) on some functions; candidates check proacl IS NULL literally.
conn.execute("SET search_path=pg_catalog")
for f in schema['functions']:
    if f['acl'] is None:
        conn.execute("UPDATE pg_proc SET proacl=NULL WHERE oid=to_regprocedure(%s)", (f['sig'],))
print(json.dumps({'problems': len(log)}, indent=None))
for item in log:
    print('\t'.join(str(x) for x in item)[:400])
