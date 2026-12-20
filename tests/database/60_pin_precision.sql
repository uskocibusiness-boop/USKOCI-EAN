do $$
declare
  p extensions.geography; q extensions.geography; a extensions.geography; b extensions.geography;
  author uuid:=pg_temp.person('Jasna'); job uuid:=pg_temp.task(author); point jsonb;
begin
  perform pg_temp.expect(not exists(
    select from private.places c cross join (values(0),(0.00025),(-0.00031)) v(delta)
      where c.market='RS' and extensions.st_distance(private.geo(c.latitude+v.delta,c.longitude),
        private.approximate(private.geo(c.latitude+v.delta,c.longitude))) not between 0.099 and 50
  ),'all Serbian anchors have a stable public pin within 50 metres');
  p:=private.geo(45.25483,19.8319);
  q:=extensions.st_project(p,400,pi()/2);
  a:=private.approximate(p);
  b:=private.approximate(q);
  perform pg_temp.expect(extensions.st_distance(a,b)>=300 and extensions.st_distance(a,b)<=500,
    '400 metres of separation never collapse into the same public location');
  perform pg_temp.expect(extensions.st_distance(a,private.approximate(a)) between 33 and 35
    and extensions.st_distance(a,private.approximate(p))<0.00001,'stability and centre protection');
  point:=private.job_locations(job,false)->0;
  perform pg_temp.expect((select extensions.st_distance(j.public_point,a)<0.0001 from private.jobs j where j.id=job)
    and extensions.st_distance(private.geo((point->>'latitude')::float8,(point->>'longitude')::float8),a)<0.001
    and not point?'note' and private.job_locations(job,true)#>>'{0,note}'='Ulaz u dvorištu',
    'preview, discovery and restricted details use the right version');
end $$;
