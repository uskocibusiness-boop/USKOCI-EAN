# Postojeći AI limit — konkretan neizvršeni predlog prenosa

`proposal.json` čuva tačne, odvojene SQL operacije i preimage uslove. **Nijedna operacija nije izvršena.** Važeća vlasnička komanda ostavlja DEV samo za čitanje; za prvi korak potrebna je izričita, uska dozvola vlasnika. Ne izvršavati ga na osnovu opšteg naloga za LAB razvoj.

Očitano 13.12.2026. u 15:59 UTC: DEV limit je 100 USD, u aplikacionom ledger-u rezervisano je 87,797216 USD; razlika je 12,202784 USD. Ovo nije tvrdnja o stvarnoj Google fakturi. LAB u 16:02 UTC nema budget, reservation ili usage redove.

Predlog prvo isključuje nove DEV AI rezervacije i smanjuje njegov limit na već rezervisani iznos. Tek nakon zasebnog potvrđenog DEV readback-a LAB dobija preostalih 12,202784 USD. Zbir dva limita ostaje tačno 100 USD; ne uvodi se novih 100 USD za LAB. Existing reservations, usage, price expiry and enforced accounting are preserved. Project IDs in the two tool calls must match the proposal exactly; absence of a LAB marker is only an additional DEV guard, not an independent proof of project identity.

Ako drugi korak ne uspe, novi DEV pozivi ostaju isključeni dok se tačno ne utvrdi stanje oba projekta. Ne vraćati automatski stari DEV limit uz moguć aktivan LAB limit. Novi model pozivi, pravni pečati, provider tajne i datumi nisu deo ovih SQL operacija.

Ako vlasnik zadrži apsolutno DEV read-only pravilo, ovaj kandidat ostaje neizvršen i stvarna Gemini kvalifikacija nastavlja da čeka jedan usaglašen finansijski obuhvat. Ne zaobilaziti postojeći admission mehanizam.
