CREATE OR REPLACE FUNCTION public.p6_discovery_unquote(value text)
 RETURNS text
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO 'pg_catalog'
AS $function$
declare t text:=public.p6_discovery_trim(value); inner_text text; a text; b text;
begin
 if length(t)>1 then
  a:=left(t,1); b:=right(t,1);
  if (a,b) in (('"','"'),('„','“'),('“','”'),('''','''')) then
   inner_text:=substr(t,2,length(t)-2);
   if inner_text !~ '["„“”]' and (a<>'''' or strpos(inner_text,'''')=0) then
    return nullif(public.p6_discovery_trim(inner_text),'');
   end if;
  end if;
 end if;
 return nullif(t,'');
end $function$
