CREATE OR REPLACE FUNCTION private.worker_region_label_v1(code text)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'pg_catalog'
AS $function$
 select case code
  when 'RS-VO' then 'Cela Vojvodina' when 'RS-BG' then 'Ceo Beograd'
  when 'RS-SZ' then 'Šumadija i Zapadna Srbija' when 'RS-JI' then 'Južna i Istočna Srbija'
  when 'RS-BACKA' then 'Bačka' when 'RS-BANAT' then 'Banat' when 'RS-SREM' then 'Srem'
  when 'RS-01' then 'Severnobački okrug' when 'RS-02' then 'Srednjobanatski okrug' when 'RS-03' then 'Severnobanatski okrug'
  when 'RS-04' then 'Južnobanatski okrug' when 'RS-05' then 'Zapadnobački okrug' when 'RS-06' then 'Južnobački okrug'
  when 'RS-07' then 'Sremski okrug' when 'RS-08' then 'Mačvanski okrug' when 'RS-09' then 'Kolubarski okrug'
  when 'RS-10' then 'Podunavski okrug' when 'RS-11' then 'Braničevski okrug' when 'RS-12' then 'Šumadijski okrug'
  when 'RS-13' then 'Pomoravski okrug' when 'RS-14' then 'Borski okrug' when 'RS-15' then 'Zaječarski okrug'
  when 'RS-16' then 'Zlatiborski okrug' when 'RS-17' then 'Moravički okrug' when 'RS-18' then 'Raški okrug'
  when 'RS-19' then 'Rasinski okrug' when 'RS-20' then 'Nišavski okrug' when 'RS-21' then 'Toplički okrug'
  when 'RS-22' then 'Pirotski okrug' when 'RS-23' then 'Jablanički okrug' when 'RS-24' then 'Pčinjski okrug'
 end;
$function$
