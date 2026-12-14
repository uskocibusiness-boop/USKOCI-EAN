# WI-16 — minimalna nezavisna LIVE proba Need43 potvrđenog pina

**Stanje 14.12.2026: nova proba iz ovog nastavka nije započeta.** Pre početka novog naloga lokalni executor je postao OFFLINE (HTTP 502 ka exec-serveru). Nije napravljen novi nalog, lozinka, rezervacija ili dodatni Gemini poziv. Postojeći drugi razvojni tok nastavlja svoje pozive; njegov trenutni ishod proveriti pre novog troška. Ovo je precizan nastavak postojeće provere, ne novi AI sistem ili opšti backlog.

Need43 iz `9b13eee0fa91c45f3ff2f6485b74ddf8d57ae017` ima 32/32 ista runtime fajla na LAB-u, a lokalna ciljna provera u ovom nastavku ima 13/13 PASS. Druge sačuvane provere imaju svoj izvor i opseg. Originalni provider 400 body ranijih brzih grešaka nije zabeležen; povreda Gemini model-ending ugovora je ugovorno potvrđen verovatan uzrok. Ne predstavljati je kao neposredno snimljen provider odgovor.

## Pre početka

Koristiti isključivo LAB `fvyqqudqvizjrxaflhex`, postojeći `../run.cjs` Auth/HTTP postupak i `src/data/aiNeedTurnStream.ts`. Ne izvršavati stari `prepare` neizmenjen: njegovi identiteti završeni na fa61/fa62 već su CLOSED. Potreban je jedan nov UUID/email, uz prethodnu proveru odsutnosti u `auth.users`, `public.app_accounts` i `private.ai_test_accounts_v5`. Postojeći fixture DML/guard se prilagođava identitetu; bez novog DDL-a, budžeta ili promene drugih naloga. Kredencijali ostaju izvan Git-a u privatnom scratch-u (direktorijum 0700, fajlovi 0600).

Najviše dva poslovna HTTP zahteva ka AI-ju; najviše 750.000 microusd izlaganja uključujući eventualni postojeći pomoćni odgovor, unutar zajedničkog odobrenog plafona 5 USD. Pročitati ledger neposredno pre svakog poziva. Ne resetovati niti oslobađati druge otvorene/neizvesne rezervacije. Nema objave zadatka, aktivacije profila ili push slanja.

## Kanonski tok

1. Prijava: `POST /auth/v1/token?grant_type=password`. Zatim `rpc_ai_open_need_conversation_owned_v2({p_client_request_id: newUuid})`.
2. Stvarni obični turn preko postojećeg `measuredTurn/requestAiTurnStream`: „Potrebna mi je jedna osoba za pomoć pri nošenju nekoliko lakih kutija u Novom Sadu, sutra od 10 časova. Ukupan budžet je 1500 RSD. Mesto ću potvrditi na mapi.”
3. `rpc_ai_recover_need_turn_v2({p_conversation_id, p_client_request_id})`. Nastaviti samo posle stvarno uspešnog turn-a sa ASSISTANT porukom. Ako treba nova plaćena dopuna, zaustaviti ovaj mali scenario i zatvoriti nalog.
4. Pročitati `rpc_get_need_location_review({p_conversation_id})`, pa `rpc_save_need_location_review` sa upravo pročitanim `p_expected_revision`, `p_confirmed:true` i stvarno podudarnim lokacijskim činjenicama. Sledeći sintetički MANUAL_PIN oblik prihvatio je postojeći LAB normalizer u read-only probi 20:02:30 UTC:

```json
{
  "taskCountryCode": "RS",
  "geography": {"mode": "STATIONARY", "start": {"city": "Novi Sad"}},
  "exactAddress": null,
  "accessNotes": null,
  "resolvedLocation": {
    "version": 1,
    "binding": {
      "taskCountryCode": "RS",
      "geography": {"mode": "STATIONARY", "start": {"city": "Novi Sad"}},
      "exactAddress": null
    },
    "points": [{
      "slot": "start",
      "latitudeE6": 45250000,
      "longitudeE6": 19830000,
      "origin": {"kind": "MANUAL_PIN"}
    }]
  }
}
```

Binding mora odgovarati novom stvarnom razgovoru. Ne praviti pending SQL red direktnim upisom; ne predstavljati ovaj ručni pin kao LocationIQ/uređajski dokaz.

5. `rpc_get_ai_confirmed_pin_state({p_conversation_id})` potvrđuje PENDING.
6. Jedan `POST /functions/v1/uskoci-ai-interview`, `Accept: application/json`, telo `{mode:"confirmedPin", conversationId, locationRevision: save.review.revision}`. Očekivati DONE, jedan assistantMessageId i authoritative:true.
7. Kanonsko čitanje i agregatni SQL: pending uklonjen/SETTLED, tačno jedna završna pin poruka za tu reviziju, bez PREPARED ostatka/duplikata, lokacija ostaje sačuvana, usage uredno vezan za rezervaciju. Ne slati dodatni Edge replay radi statistike.

## Obavezno završavanje i dokaz

Posle uspeha ili zaustavljanja koristiti postojeće `rpc_prepare_account_closure({p_expected_user_id, p_expected_revision:0, p_client_request_id})`, `rpc_review_account_closure_execution({p_expected_user_id})`, pa `rpc_start_account_closure_execution({p_expected_user_id, p_request_id:review.requestId, p_expected_revision:review.revision, p_client_request_id, p_policy_sha256:review.policySha256})`.

Pratiti postojeći autonomni Cron/worker do CLOSED bez ubrzavanja; potvrditi sesije, ugovoreno uklanjanje/redakciju i odbijenu ponovnu prijavu, zatim ukloniti privremene kredencijale. Sačuvati sanitizovan HTTP/kanonski/ledger dokaz, vremena vidljivog odgovora iz stvarnog klijenta kada je dostupan, broj poziva i tačan izvor. Ne beležiti tokene, lozinke ili lične sadržaje.

Ako drugi razvojni tok već pruži odgovarajući novi kvalifikovani Need43 pin ishod, proceniti da li on zatvara ovaj isti opseg pre ponavljanja. Sam završni SQL pin red ne dokazuje celu browser/telefon interakciju.
