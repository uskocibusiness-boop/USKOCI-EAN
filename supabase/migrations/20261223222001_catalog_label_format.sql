-- A service label names a catalogue node. It is not a post, an answer or
-- a chat message. Use the same structural contract as interview/text.ts.
-- The model chooses the name. resolve_service still checks parent, modes,
-- exact aliases, uniqueness and ownership of the catalogue write lock.
create or replace function private.valid_service_label(label text)
returns boolean language sql immutable strict parallel safe set search_path = '' as $$
  select char_length(label) between 3 and 84
    and label ~ '^[A-Za-zČĆŠŽĐčćšžđËÇëçА-Яа-яЀ-џ0-9][A-Za-zČĆŠŽĐčćšžđËÇëçА-Яа-яЀ-џ0-9 /,–-]*[A-Za-zČĆŠŽĐčćšžđËÇëçА-Яа-яЀ-џ0-9]$'
    and label !~ '  |//|([0-9][ /,–-]*){5}[0-9]'
    and char_length(private.service_key(label)) >= 3
    and private.service_key(label) ~ '[a-z]'
$$;

-- A direct change to a discovered label must satisfy the very same contract.
-- Keep the existing trigger, privileges and SQLSTATE for invalid names.
create or replace function private.check_service_text() returns trigger
language plpgsql set search_path = '' as $$
begin
  if new.source='DISCOVERED' and not private.valid_service_label(new.label) then
    raise exception 'INVALID_SERVICE_NAME' using errcode = '22023';
  end if;
  return new;
end $$;
