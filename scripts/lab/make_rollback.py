"""Generate a rollback SQL from two lab snapshots (before/after). Usage: make_rollback.py base.json post.json out.sql"""
import json, sys

base, post = (json.load(open(p)) for p in sys.argv[1:3])
out = []
q = lambda n: '"' + n.replace('"', '""') + '"'

def by(items, key):
    return {key(i): i for i in items}

PRIV = {'r': 'SELECT', 'a': 'INSERT', 'w': 'UPDATE', 'd': 'DELETE', 'D': 'TRUNCATE', 'x': 'REFERENCES', 't': 'TRIGGER',
        'm': 'MAINTAIN', 'X': 'EXECUTE', 'U': 'USAGE', 'C': 'CREATE'}

def acl_sql(acl, target):
    import re
    lines = [f"REVOKE ALL ON {target} FROM PUBLIC, anon, authenticated, service_role;"]
    if acl is None:
        if target.startswith(('FUNCTION', 'PROCEDURE')):
            lines.append(f"GRANT EXECUTE ON {target} TO PUBLIC;")
        return lines
    for item in re.findall(r'([^,{}]*=[^,{}]*)', acl):
        grantee, rest = item.split('=', 1)
        privs = ''.join(PRIV[c] + ',' for c in rest.split('/')[0].replace('*', '') if c in PRIV).rstrip(',')
        grantee = 'PUBLIC' if grantee == '' else q(grantee.strip('"'))
        if privs and grantee != q('postgres'):
            lines.append(f"GRANT {privs} ON {target} TO {grantee};")
    return lines

# 1) data first: catalog back to the exact previous rows (seed rows deleted), control version back.
bc = by(base['catalog'], lambda r: r['id'])
pc = by(post['catalog'], lambda r: r['id'])
new_ids = [i for i in pc if i not in bc]
out.append('-- catalog data')
if new_ids:
    ids = ','.join(f"'{i}'" for i in new_ids)
    out.append(f"DELETE FROM private.work_taxonomy_category_modes WHERE category_id IN ({ids});")
    # children before parents
    out.append(f"DELETE FROM private.work_taxonomy_categories WHERE id IN ({ids}) AND node_kind='SERVICE';")
    out.append(f"DELETE FROM private.work_taxonomy_categories WHERE id IN ({ids}) AND node_kind='GROUP' AND parent_id<>'a1300000-0000-4000-8000-000000000001';")
    out.append(f"DELETE FROM private.work_taxonomy_categories WHERE id IN ({ids}) AND node_kind='GROUP';")
    out.append(f"DELETE FROM private.work_taxonomy_categories WHERE id IN ({ids});")
for i, row in bc.items():
    now = pc.get(i)
    if now and any(now.get(k) != row.get(k) for k in ('label', 'canonical_key', 'state')):
        out.append("UPDATE private.work_taxonomy_categories SET label=%s, canonical_key=%s, state=%s, updated_at=%s WHERE id='%s';" % (
            "'" + row['label'].replace("'", "''") + "'", "'" + row['canonical_key'].replace("'", "''") + "'",
            "'" + row['state'] + "'", "'" + row['updated_at'] + "'", i))
out.append(f"UPDATE private.work_taxonomy_control SET catalog_version={base['control']['catalog_version']}, updated_at='{base['control']['updated_at']}' WHERE singleton;")

# 2) tables: triggers/policies/indexes/constraints/columns/tables added by the package are dropped; changed ones restored
bt = by(base['tables'], lambda t: t['schema'] + '.' + t['name'])
pt = by(post['tables'], lambda t: t['schema'] + '.' + t['name'])
out.append('-- tables')
for name, t in pt.items():
    full = '.'.join(q(x) for x in name.split('.'))
    if name not in bt:
        out.append(f"DROP TABLE {full};")
        continue
    b = bt[name]
    for trg in set(t['triggers'] or []) - set(b['triggers'] or []):
        out.append(f"DROP TRIGGER {q(trg.split(' TRIGGER ')[1].split(' ')[0])} ON {full};")
    for trg in set(b['triggers'] or []) - set(t['triggers'] or []):
        out.append(trg + ';')
    bp = by(b['policies'] or [], lambda p: p['name']); pp = by(t['policies'] or [], lambda p: p['name'])
    for p in pp:
        if p not in bp or pp[p] != bp[p]:
            out.append(f"DROP POLICY {q(p)} ON {full};")
    for p in bp:
        if p not in pp or pp[p] != bp[p]:
            x = bp[p]; cmd = {'r': 'SELECT', 'a': 'INSERT', 'w': 'UPDATE', 'd': 'DELETE', '*': 'ALL'}[x['cmd']]
            roles = ', '.join('PUBLIC' if r == 'public' else q(r) for r in x['roles'])
            s = f"CREATE POLICY {q(p)} ON {full} AS {'PERMISSIVE' if x['permissive'] else 'RESTRICTIVE'} FOR {cmd} TO {roles}"
            s += f" USING ({x['using']})" if x['using'] else ''
            s += f" WITH CHECK ({x['check']})" if x['check'] else ''
            out.append(s + ';')
    for idx in set(t['indexes'] or []) - set(b['indexes'] or []):
        out.append(f"DROP INDEX {q(t['schema'])}.{q(idx.split(' INDEX ')[1].split(' ON ')[0].replace('IF NOT EXISTS ', '').strip())};")
    for idx in set(b['indexes'] or []) - set(t['indexes'] or []):
        out.append(idx + ';')
    bk = by(b['constraints'] or [], lambda c: c['name']); pk = by(t['constraints'] or [], lambda c: c['name'])
    for c in pk:
        if c not in bk or pk[c]['def'] != bk[c]['def']:
            if pk[c]['type'] != 't':
                out.append(f"ALTER TABLE {full} DROP CONSTRAINT {q(c)};")
    for c in bk:
        if (c not in pk or pk[c]['def'] != bk[c]['def']) and bk[c]['type'] != 't':
            out.append(f"ALTER TABLE {full} ADD CONSTRAINT {q(c)} {bk[c]['def']};")
    bcols = by(b['columns'], lambda c: c['name']); pcols = by(t['columns'], lambda c: c['name'])
    for c in pcols:
        if c not in bcols:
            out.append(f"ALTER TABLE {full} DROP COLUMN {q(c)};")
    for c in bcols:
        if c in pcols and pcols[c] != bcols[c]:
            out.append(f"-- REVIEW column changed: {name}.{c}")
    if t['acl'] != b['acl']:
        out.extend(acl_sql(b['acl'], 'TABLE ' + full))
for name in bt:
    if name not in pt:
        out.append(f"-- REVIEW table removed by package: {name}")

# 3) functions: restore changed/removed exactly, drop added ones
bf = by(base['functions'], lambda f: f['sig']); pf = by(post['functions'], lambda f: f['sig'])
out.append('-- functions')
added = [s for s in pf if s not in bf]
for s in added:
    out.append(f"DROP {'PROCEDURE' if pf[s]['kind'] == 'p' else 'FUNCTION'} {s};")
for s, f in bf.items():
    if s not in pf or pf[s]['def'] != f['def']:
        out.append(f['def'].rstrip() + ';')
    if s not in pf or pf[s]['acl'] != f['acl']:
        out.extend(acl_sql(f['acl'], ('PROCEDURE ' if f['kind'] == 'p' else 'FUNCTION ') + s))

sql = ['-- GENERATED rollback of the AI12-AI16 V2 integral package + catalog cutover (lab-verified).',
       'BEGIN;', "SET LOCAL lock_timeout='5s';", 'SET LOCAL check_function_bodies=off;']
sql += [line for line in out if line]
sql += ['COMMIT;']
open(sys.argv[3], 'w').write('\n'.join(sql) + '\n')
print('statements', len([l for l in out if l and not l.startswith('--')]), 'review notes', len([l for l in out if l.startswith('-- REVIEW')]),
      'functions added', len(added), 'restored', sum(1 for s in bf if s not in pf or pf[s]['def'] != bf[s]['def']))
for l in out:
    if l.startswith('-- REVIEW'):
        print(l)
