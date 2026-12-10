CREATE OR REPLACE FUNCTION private.review_comment_input_v1(p_comment jsonb)
 RETURNS text
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
declare v text; n text;
begin
 -- Absent: SQL NULL, JSON null, or a string with nothing but white space. Nothing is stored for an absent comment and a later comment can never be added (the review is immutable).
 if p_comment is null or jsonb_typeof(p_comment)='null' then return null; end if;
 if jsonb_typeof(p_comment)<>'string' then raise exception 'REVIEW_COMMENT_INVALID' using errcode='22023'; end if;
 if octet_length(p_comment::text)>8192 then raise exception 'REVIEW_COMMENT_TOO_LONG' using errcode='22023'; end if;
 v:=p_comment#>>'{}';
 -- "No comment": white space (an EXPLICIT class: ASCII white space U+0009..U+000D and U+0020, U+0085 and the Unicode separators; never the locale dependent POSIX class, so U+001C..U+001F are not blank and a lone one is INVALID in every
 -- locale), characters that render as nothing but are tolerated inside a sentence (soft hyphen, combining grapheme joiner, braille blank), the two joiners and ALL sixteen variation selectors ONLY. Every class below is built from chr() pieces:
 -- no escape text, no invisible character in this source. The forbidden class below is every default-ignorable code point of Unicode 17.0 except those allowed-inside groups, plus the controls (see README_D12_CANDIDATE.md, Text rules).
 if btrim(v,E' \n')='' or v ~ ('^[' || chr(9) || '-' || chr(13) || chr(32) || chr(133) || chr(160) || chr(173) || chr(847) || chr(5760) || chr(8192) || '-' || chr(8202) || chr(8204) || '-' || chr(8205) || chr(8232) || '-' || chr(8233) || chr(8239) || chr(8287) || chr(10240) || chr(12288) || chr(65024) || '-' || chr(65039) || ']*$') then return null; end if;
 -- The length is counted in code points of the text as sent; the octet cap is defence in depth (500 code points are at most 2000 octets, so it can never fire first). The server REJECTS, it never normalises (the client compares the echoed text).
 if char_length(v)>500 or octet_length(v)>2000 then raise exception 'REVIEW_COMMENT_TOO_LONG' using errcode='22023'; end if;
 if v<>btrim(v,E' \n') or v ~ ('[' || chr(1) || '-' || chr(9) || chr(11) || '-' || chr(31) || chr(127) || '-' || chr(159) || chr(1564) || chr(4447) || '-' || chr(4448) || chr(6068) || '-' || chr(6069) || chr(6155) || '-' || chr(6159) || chr(8203) || chr(8206) || '-' || chr(8207) || chr(8232) || '-' || chr(8238) || chr(8288) || '-' || chr(8303) || chr(12644) || chr(65279) || chr(65440) || chr(65520) || '-' || chr(65531) || chr(78896) || '-' || chr(78911) || chr(113824) || '-' || chr(113827) || chr(119155) || '-' || chr(119162) || chr(917504) || '-' || chr(921599) || ']') then raise exception 'REVIEW_COMMENT_INVALID' using errcode='22023'; end if;
 -- Deterministic contact floor (no AI, no provider): e-mail, link, @handle and a phone number that starts with 0, 00, + or 381 (8 to 13 digits, not a date shape) are refused with ONE plain code (the live PKG-029c floor). It runs on the text as sent
 -- AND on an NFKC-normalised copy without invisible characters and with Arabic-Indic and Persian digits mapped to ASCII, so full-width digits or '@', a soft hyphen or a zero-width joiner inside a number do not hide it; the STORED text is the original.
 -- It is a screen against careless contact details, NOT privacy protection: a number without its leading 0 or 381, 7-digit runs, digits split by letters or by combining marks, digits of other numeral systems (for example Devanagari),
 -- spelled-out numbers, bare domains, short links and handles without @ pass.
 n:=translate(regexp_replace(normalize(v,NFKC),('[' || chr(173) || chr(847) || chr(8204) || '-' || chr(8205) || chr(10240) || chr(65024) || '-' || chr(65039) || ']'),'','g'),chr(1632) || chr(1633) || chr(1634) || chr(1635) || chr(1636) || chr(1637) || chr(1638) || chr(1639) || chr(1640) || chr(1641) || chr(1776) || chr(1777) || chr(1778) || chr(1779) || chr(1780) || chr(1781) || chr(1782) || chr(1783) || chr(1784) || chr(1785),'01234567890123456789');
 if private.ru4b_public_floor_reason(v) is not null or private.ru4b_public_floor_reason(n) is not null then raise exception 'REVIEW_COMMENT_CONTACT_NOT_PUBLIC' using errcode='22023'; end if;
 return v;
end;
$function$
