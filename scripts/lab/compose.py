"""Apply reviewed SQL files on a disposable local lab, one transaction each.

SOURCE_ONLY fences are never stripped. A fenced candidate must be composed into
a separately reviewed final package before execution on any database.
Usage: python3 -I compose.py <dsn> <file>..."""
import re, sys
import psycopg

dsn, files = sys.argv[1], sys.argv[2:]
for path in files:
    sql = open(path).read()
    sql = re.sub(r'^\s*BEGIN\s*;\s*$', '', sql, count=1, flags=re.M)
    sql = re.sub(r'^\s*(COMMIT|ROLLBACK)\s*;\s*$', '', sql, flags=re.M)
    conn = psycopg.connect(dsn)
    try:
        with conn.transaction():
            conn.execute("SET LOCAL ROLE postgres")
            conn.execute(sql)
        print('OK  ', path.split('/')[-1])
    except Exception as e:  # noqa: BLE001
        diag = getattr(e, 'diag', None)
        where = (diag.context or '').split('\n')[0] if diag else ''
        pos = getattr(diag, 'statement_position', None) if diag else None
        print('FAIL', path.split('/')[-1], '::', str(e).split('\n')[0][:300], '::', where[:200])
        sys.exit(1)
    finally:
        conn.close()
