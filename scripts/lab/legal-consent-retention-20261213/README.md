# Pravne saglasnosti — obnovljena source komponenta

Ova komponenta obuhvata izvršenje tri UTC kalendarske godine od stvarnog kanonskog CLOSED, postojeće hold/closure zaključavanje i zabranu nove acceptance komande nakon zatvaranja. Postojeća komanda ostaje replayable dok njena evidencija postoji. Politika i source readiness se ovim kodom ne aktiviraju.

Originalni component.json SHA256 je potvrđeno obnovljen:4a75ae95e715089a239b6be6e5e96eb3ca328e765440c99ed65d7c95668ec6c7. On pin-uje originalne runtime.sql, build.py i definitions.sql.

Zajednički apply owner je ../r10-retention-followup-20261213. Njegov RECOVERY.md razdvaja obnovljeni izvor, nedostajuće stare artefakte i potrebnu kasniju regeneraciju. Regression fixture/test izvori su sačuvani iz prethodnih tool sadržaja; izgubljeni lokalni logovi nisu izmišljeni.
