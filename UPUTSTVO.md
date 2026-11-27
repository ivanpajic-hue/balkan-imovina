# Balkan Imovina 2.0.0

Datum izdanja: 27.11.2026. Jezik: srpski, latinica. Vremenska zona: Europe/Belgrade.

Evidencija nekretnina Balkan grupe. Aplikacija je **jedan HTML fajl** (`index.html`) bez build koraka. Vercel ga isporučuje, a Supabase obezbeđuje prijavu, bazu i privatne priloge. Parametri baze se upisuju **jednom**, direktno u `index.html`; ekrana za povezivanje nema.

## Sadržaj paketa

| Fajl | Namena |
|---|---|
| `index.html` | Cela aplikacija: stilovi, kod, logo, demo podaci |
| `vercel.json` | Objava i bezbednosna zaglavlja (CSP sa hash-om koda, HSTS, zabrana uokviravanja) |
| `supabase/schema.sql` | Jedna skripta za novu instalaciju **i** za nadogradnju sa 1.1.0 |
| `tools/csp-hash.mjs` | Ponovno računanje CSP hash-a, samo ako menjate JavaScript u `index.html` |
| `favicon.svg`, `robots.txt` | Ikonica i zabrana indeksiranja |

## Nadogradnja postojeće instalacije 1.1.0 (redosled je bitan)

1. **Rezervna kopija.** Kopiju JSON od 27.11.2026. već imate. Pre koraka 2 napravite i backup baze u Supabase-u (Database → Backups) ako ga paket nudi.
2. **Baza.** Supabase → SQL Editor → nalepite ceo `supabase/schema.sql` → Run. Skripta:
   - dodaje nove tabele: podceline, imaoci prava, tereti i zabeležbe, napomene, dnevnik uvoza;
   - dodaje nove kolone (GPS, boja vlasnika, veza koraka/predmeta/dokumenata sa podcelinom, lična podešavanja);
   - uklanja ograničenje od 5 koraka po lokaciji;
   - Google Maps link SRBOLEK-a prebacuje iz polja „kompleks“ u novo polje „link ka mapi“;
   - vlasnicima dodeljuje različite boje pina.

   Ne briše podatke i bezbedno se pokreće ponovo. Provereno je dvostrukim pokretanjem nad vašom kopijom u PostgreSQL-u.
3. **Parametri.** U `index.html`, u bloku `bi-config` na početku `<body>`, upišite:
   ```json
   "supabaseUrl": "https://VAS-PROJEKAT.supabase.co",
   "supabaseKey": "sb_publishable_..."
   ```
   Vrednosti nalazite u Supabase → Project Settings → API. Koristi se **javni** publishable (ili legacy anon) ključ. Tajni `service_role` / `sb_secret_` ključ aplikacija odbija; ako je ikada bio u HTML-u, rotirajte ga. Izmena ovog bloka ne menja CSP hash.
4. **Repozitorijum.** Obrišite stare fajlove: `src/`, `public/`, `tests/`, `supabase/schema.template.sql`, `build.mjs`, `package.json`, `Balkan_Imovina.html`, `PROVERE.md`. Zatim kopirajte sadržaj ovog paketa u koren repozitorijuma i pošaljite izmene (commit, push).
5. **Vercel.** `vercel.json` sam podešava objavu: bez instalacije paketa, a kopira samo `index.html`, `robots.txt` i `favicon.svg` u `dist/`. Šema i uputstvo se zato ne objavljuju javno. Promenljive `SUPABASE_URL` i `SUPABASE_PUBLISHABLE_KEY` više nisu potrebne i mogu se obrisati.
6. **Supabase Auth.** Site URL i Redirect URL ostaju isti ako se domen ne menja. Samostalna registracija treba da ostane isključena.
7. **Provera posle objave** (5 minuta):
   - prijava kao administrator;
   - Administracija → Sistem → „Proveri vezu“ (verzija baze 2.0.0);
   - otvoriti SRBOLEK → kartica Struktura → „Uvezi izvod iz katastra“ → „Izaberi sve (14)“ → „Pročitaj izvode“ → pregled → „Upiši u evidenciju“;
   - preuzeti jedan prilog;
   - odštampati karticu lokacije u PDF.

### Nova instalacija
Pokrenite `schema.sql` i upišite parametre kao u koracima 2 i 3. U Authentication → Users pozovite prvog korisnika, pa u SQL Editor-u pokrenite:
```sql
update public.bg_profiles set active=true, role='admin' where lower(email)=lower('vas@email.rs');
```

## Model podataka: lokacija → podceline

- **Lokacija** je jedno mesto koje vodite kao celinu (npr. SRBOLEK). Ima naziv, vodećeg vlasnika (boja pina), adresu, GPS, statuse i vrednosti.
- **Podceline** su njena katastarska struktura:
  - parcela → delovi parcele (zemljišne celine) i objekti;
  - objekat → posebni delovi.

  Svaka podcelina ima svoje imaoce prava, terete i zabeležbe, korake, predmete, dokumenta, napomene, status korišćenja i upotrebne dozvole, kao i zakupca.
- **Imaoci prava** su stanje iz katastra (B lista i imaoci na objektu i posebnom delu). Povezuju se sa vlasnicima iz evidencije, a spoljni imaoci (npr. Republika Srbija) mogu ostati nepovezani.
- **Ekonomski udeli** (kartica Vlasništvo) služe samo za raspodelu vrednosti po vlasnicima. Bez njih se vrednost pripisuje vodećem vlasniku.

## Uvoz izvoda iz katastra

Podržan je zvanični „Izvod iz baze podataka katastra nepokretnosti“ (eKatastar i eKatastarPublic), na ćirilici i latinici. Prepoznaju se:
- zaglavlje: KO, opština, datum ažurnosti, služba;
- A lista: parcela i delovi parcele;
- B lista: imaoci, udeli, vrsta i oblik prava;
- V1 lista: objekti, pravni status, etaže, površine;
- V2 lista: posebni delovi, uključujući delove „bb“ razlikovane po evidencionom broju;
- G lista: tereti, zabeležbe, predbeležbe i napomene.

**Izvori za uvoz**
- PDF fajlovi, jedan ili više; jedan PDF može da sadrži više izvoda, kao vaš SRBOLEK.pdf sa 27 izvoda na 78 strana.
- PDF prilozi koji već stoje na lokaciji.
- Tekst kopiran sa eKatastra (Ctrl+A, Ctrl+C, nalepiti).

**Kako uvoz radi**
- Pre upisa vidite pregled: šta je novo, šta se menja (staro → novo), koji imaoci se povezuju sa kojim vlasnikom i koji upisi više nisu u izvodu.
- Uvoz je ponovljiv: postojeće podceline se prepoznaju po KO, parceli, broju objekta i broju ili evidencionom broju posebnog dela, pa duplikata nema.
- Ručni unosi (statusi, zakupci, koraci, napomene) se nikada ne prepisuju.
- Novim objektima i posebnim delovima status upotrebne dozvole se **predlaže** iz pravnog statusa u katastru:
  - „ima odobrenje za upotrebu“ i ozakonjeni objekti → Ima;
  - „bez odobrenja za gradnju“ → Nema;
  - „pre donošenja propisa“ → Nije primenljivo;
  - ostalo → Nepoznato.

  Ovo je pretpostavka i proverite je za objekte koji su važni.
- Isti upis koji se u katastru ponavlja na parceli, objektu i posebnim delovima prikazuje se jednom, sa spiskom podcelina.

**Ograničenje:** skenirani PDF bez tekstualnog sloja se ne može pročitati. Tada nalepite tekst sa eKatastra. Statusi CEOP i katastarskih predmeta i dalje se unose ručno; automatsko preuzimanje sa portala nije uključeno.

## GPS pozicija lokacije
U obrascu lokacije (ili na kartici Pregled → „Postavi GPS“) postoje četiri načina:
1. **Na mapi:** klik postavlja pin, a pin se može prevući.
2. **Po adresi:** pretraga OpenStreetMap Nominatim.
3. **Moja lokacija:** GPS uređaja, praktično kada ste na terenu.
4. **Nalepljene koordinate:** `44.80123, 20.45678`, stepeni sa minutima i sekundama, ili pun Google Maps link sa `@lat,lng`.

Kratki `maps.app.goo.gl` linkovi se ne mogu očitati u pregledaču: otvorite link i kopirajte koordinate.

Boju pina određuje vodeći vlasnik (Vlasnici → Uredi → Boja pina). Na mapi se vlasnici uključuju i isključuju klikom na legendu. Prikaz se može prebaciti na boje po statusu: kasni korak, teret ili uredno.

## Brz unos
- **Nova lokacija:** taster `N` ili dugme gore desno. Unosi se samo 6 polja, a tu je i „Sačuvaj i dodaj sledeću“.
- **Brza pretraga svega:** `Ctrl+K` ili `/` (lokacije, parcele, vlasnici, koraci, predmeti).
- **Koraci:** red za brz unos (Enter čuva). „Šablon“ dodaje ceo niz koraka sa rokovima na razmak; šablone uređuje administrator.
- **Struktura:**
  - „Izaberi više“ menja korišćenje, upotrebnu dozvolu ili upis za više podcelina odjednom i dodaje isti korak svima;
  - „Dupliraj“ pravi sledeći poseban deo sa narednim brojem.
- **Obrasci:** `Ctrl+Enter` čuva, `Esc` zatvara.

## Uloge
| Uloga | Prava |
|---|---|
| Pregled | Čitanje, izveštaji, štampa, izvoz, preuzimanje priloga |
| Urednik | Sve prethodno, plus unos, izmena, uvoz izvoda i otpremanje priloga. Imaoce prava sme da sinhronizuje pri uvozu. |
| Administrator | Sve prethodno, plus brisanje, korisnici, šifarnici, šabloni, organizacija, rezervne kopije, istorija i spajanje vlasnika |

Novi korisnik se poziva u Supabase-u (Authentication → Invite user). Lozinku postavlja na adresi aplikacije, a administrator mu zatim dodeljuje ulogu u Administracija → Korisnici. Poslednji aktivni administrator ne može biti uklonjen.

## Izveštaji
Ima 16 izveštaja, svaki sa pregledom, štampom u PDF (A4 uspravno ili položeno), Excel i CSV izvozom:
- **Portfelj:** pregled portfelja, kartica lokacije (jedna ili sve), imovina po vlasniku, površine;
- **Katastar i pravni status:** struktura podcelina, tereti i zabeležbe, upotrebne dozvole i ozakonjenje, imaoci prava i suvlasništvo;
- **Operativa:** koraci i rokovi, predmeti, dokumentacija;
- **Finansije:** vrednosti i prihodi (EUR i RSD odvojeno, bez kursne konverzije), zakupci;
- **Kontrola:** kvalitet podataka (šta nedostaje), evidencija uvoza i aktivnost korisnika.

Opcija „Margina za beleške“ ostavlja levu marginu za rukom pisane beleške. U dijalogu štampe izaberite „Sačuvaj kao PDF“ i isključite zaglavlja pregledača.

## Personalizacija (Podešavanja, važi po korisniku na svim uređajima)
- **Teme:** Katastar, Grafit, Šuma, Bordo i Noć (tamna), uz opciju automatskog prelaska u tamnu temu.
- **Izgled:** akcentna boja, veličina teksta, gustina tabela, početni ekran, broj redova po strani.
- **Mapa:** stil podloge, boja pinova po vlasniku ili statusu, grupisanje bliskih pinova.
- **Privatnost:** skrivanje finansijskih iznosa.
- **Početna strana:** izbor delova koji se prikazuju.

## Rezervna kopija
Administracija → Rezervna kopija:
- **Preuzimanje:** JSON sa svim poslovnim podacima (bez sadržaja priloga i naloga).
- **Vraćanje:** prihvata kopije 1.1 i 2.0 i dodaje samo zapise koji ne postoje. U demo režimu kopija zamenjuje demo podatke, pa aplikaciju možete bezbedno isprobati sa svojim podacima pre nadogradnje.

Za potpun oporavak i dalje su potrebni backup baze u Supabase-u i posebna kopija Storage priloga.

## Bezbednost i spoljne usluge
- **CSP:** dozvoljava samo kod iz `index.html` (po SHA-256 hash-u) i biblioteke sa jsDelivr. Sve biblioteke su zaključane na tačne verzije i, osim pdf.js, proveravaju se SRI potpisom.
- **Ako menjate JavaScript u `index.html`,** pokrenite `node tools/csp-hash.mjs`. U suprotnom pregledač blokira aplikaciju i ostaje prazan ekran.
- **Sopstveni domen za Supabase** (custom domain): dodajte ga u `connect-src` u `vercel.json`.
- **Druga podloga mape** (npr. satelitska sa ključem): dodajte njen domen u `img-src`.
- **OpenStreetMap i Nominatim:** besplatni, uz pravila korišćenja (umereni saobraćaj, navedeno autorstvo). Zato je `Referrer-Policy` sada `strict-origin-when-cross-origin`, a ne `no-referrer`.
- **Lokacija uređaja:** `Permissions-Policy` dozvoljava je samo ovoj aplikaciji, zbog dugmeta „Moja lokacija“.
- **Pristup podacima:** RLS u bazi važi i za direktne API pozive. Prilozi su privatni i preuzimaju se preko potpisanog linka koji važi 2 minuta.

## Izvršene provere
- **PostgreSQL (PGlite 0.5.16):** instalacija 1.1.0 sa vašom rezervnom kopijom, pa nadogradnja na 2.0.0 dva puta, plus 33 provere pristupa i pravila. Auth i Storage su u toj probi lokalne zamene.
- **Parser:** 34 provere, uključujući kompletan SRBOLEK.pdf (27 izvoda → 2 parcele, 8 delova parcela, 6 objekata, 15 posebnih delova, 56 upisa G liste).
- **Chromium sa produkcionim CSP-om i SRI-jem:** svi ekrani i 16 izveštaja bez grešaka; uvoz SRBOLEK.pdf u pregledaču i ponovljeni uvoz bez duplikata; 17 interakcija (brzi unos, GPS, šabloni, masovna izmena, spajanje vlasnika, teme, štampa, Excel); mobilni prikaz bez horizontalnog preliva.

**Nije izvršeno bez pristupa vašim projektima:** stvarni Vercel deployment, stvarna Supabase prijava i pozivnica, kao i Storage upload i preuzimanje. Zato je obavezna provera iz koraka 7.

## Izmene u 2.0.0
- Lokacije sa hijerarhijom podcelina umesto jednog reda po nepokretnosti.
- Uvoz izvoda iz katastra (PDF, prilozi, tekst) sa pregledom i povezivanjem vlasnika.
- Kontrolna tabla sa mapom pinova u boji vlasnika, rokovima i grafikonima.
- Koraci bez ograničenja broja, po podcelinama, sa šablonima.
- Tereti, zabeležbe i napomene kao zasebni zapisi sa statusom „brisano“.
- 16 izveštaja sa grafikonima, PDF štampom i Excel izvozom.
- Administracija: šabloni koraka, spajanje vlasnika, vraćanje iz kopije, istorija po lokaciji.
- Lična podešavanja (5 tema) i novi logo.
- Parametri baze u HTML-u, bez build koraka i bez ekrana za povezivanje.
