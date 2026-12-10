CREATE OR REPLACE FUNCTION public.discovery_fold_v1(value text)
 RETURNS text
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO 'pg_catalog'
AS $function$
begin
  -- DISCOVERY-GRAD (owner 2026-10-07): the one fold that FINDING words and places uses, never what is shown or stored.
  -- Lower case (Serbian ICU), then Serbian Latin and Serbian Cyrillic letters to plain Latin, letter by letter: c with caron
  -- and c with acute -> c, s with caron -> s, z with caron -> z, d with stroke -> dj (so the dj spelling and the d-with-stroke
  -- spelling are one word), Cyrillic dje -> dj, lje -> lj, nje -> nj, dzhe -> dz, tshe -> c and every other Serbian Cyrillic
  -- letter to its Latin letter. Every other character stays as it is: the fold maps letters and never removes one, so a
  -- text that contained a word before still contains it afterwards.
  return translate(replace(replace(replace(replace(replace(lower(value collate pg_catalog."sr-Latn-RS-x-icu"),chr(273),'dj'),chr(1106),'dj'),chr(1113),'lj'),chr(1114),'nj'),chr(1119),'dz'),
    chr(269)||chr(263)||chr(353)||chr(382)||chr(1072)||chr(1073)||chr(1074)||chr(1075)||chr(1076)||chr(1077)||chr(1078)||chr(1079)||chr(1080)||chr(1112)||chr(1082)||chr(1083)||chr(1084)||chr(1085)||chr(1086)||chr(1087)||chr(1088)||chr(1089)||chr(1090)||chr(1115)||chr(1091)||chr(1092)||chr(1093)||chr(1094)||chr(1095)||chr(1096),
    'ccszabvgdezzijklmnoprstcufhccs');
end
$function$
