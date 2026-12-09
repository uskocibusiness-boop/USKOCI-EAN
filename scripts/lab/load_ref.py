import json,sys,psycopg
d=json.load(open(sys.argv[1]));c=psycopg.connect(sys.argv[2],autocommit=True)
c.execute("set session_replication_role=replica")
for t,rows in d.items():
  if not rows: continue
  cols=[r[0] for r in c.execute("select quote_ident(attname) from pg_attribute where attrelid=%s::regclass and attnum>0 and not attisdropped and attgenerated='' order by attnum",(t,))]
  cl=','.join(cols)
  c.execute(f"delete from {t}")
  c.execute(f"insert into {t}({cl}) overriding system value select {cl} from jsonb_populate_recordset(null::{t}, %s::jsonb)",(json.dumps(rows),))
  print(t,len(rows))
