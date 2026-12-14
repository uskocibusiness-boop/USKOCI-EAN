# R53 — odobrena dopuna rokova za otkazane Dogovore

Vlasnik je 14.12.2026. odobrio: **„Odobravam jednu godinu od otkazivanja, uz postojeća pravila za sporove“.** Ovaj mali paket priprema tačnu dopunu postojeće politike privatnosti na srpskom i engleskom, uključujući njen ugrađeni prikaz na istom sajtu. Ne predstavlja novu opštu pravnu reviziju.

Izvor je nepromenjeni originalni R53 ZIP, potvrđen SHA-256 u `manifest.json`. Prethodni nacrti iz `docs/legal` nisu izvor ovog paketa. U §6 menja se samo rok poruka, fotografija i glasa u Dogovoru. Za grupu ostaje uslov zatvorenog zadatka; rok se računa od poslednjeg potvrđenog završetka ili otkazivanja saradnje stvarnih učesnika, a ne od datuma migracije ili zatvaranja zadatka. Postojeći opravdani izuzeci ostaju.

`website/` sadrži tri tačno pripremljene zamene za postojeći sajt: oba samostalna dokumenta privatnosti i `assets/site.js`. Samo politika privatnosti dobija oznaku **1.1**; drugih 14 ugrađenih pravnih sadržaja i njihove oznake ostaju isti. Generator proverava podudarnost svih 16 ugrađenih i samostalnih tekstova. Nema nove kopije kompletnog sajta.

```sh
python3 -B scripts/lab/legal-r53-20261213/amendment-20261214/build.py --check
```

**Status: pripremljeno, nije javno objavljeno.** Postojeći aktivni R53 1.0, njegov hash i istorijska prihvatanja nisu menjani. LAB c9 beleži vlasničko odobrenje odvojeno; ne tvrdi da je javna 1.1 već dostupna. Pre javnog izdanja treba proveriti da na sajtu nema novijih izmena, objaviti dopunu, potvrditi stvarni javni sadržaj i kroz postojeći ugovor upisati novu nepromenljivu PRIVACY verziju i odgovarajuće veze. Stari pravni redovi i korisnička prihvatanja ostaju istorijski tačni.
