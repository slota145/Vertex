# Vertex — Game Design Document

> Status: **wczesna wersja.** Rzeczy oznaczone ✅ są ustalone, 💡 to propozycje do zatwierdzenia,
> ❓ to pytania otwarte.

## 1. Wizja

✅ **Singleplayerowy FPS w otwartym, pionowym mieście przyszłości.** Gracz porusza się po nim
na **dwóch linkach z hakami** (grappling hookach), walczy z maszynami dystopijnej władzy i korporacji
oraz buduje ruch oporu.
Gra może trwać bez końca: zawsze jest coś do zrobienia.

💡 Pitch w jednym zdaniu: *„Huśtasz się między megawieżami, rozbierasz maszyny korporacji na części
i budujesz z nich rewolucję.”*

Nazwa **Vertex** pasuje: wierzchołek, pion, szczyt wież.

## 2. Filary designu

1. **Ruch to frajda.** Linki muszą sprawiać przyjemność same w sobie, nawet bez walki.
   Jeśli jakaś funkcja przeszkadza w ruchu, to przegrywa.
2. **Pion = treść.** Miasto ma warstwy: dno, ulice, poziom średni, korporacyjne szczyty.
   Im wyżej, tym groźniej i bogatszy łup.
3. **Twój arsenał rośnie z tobą.** Nie wymieniasz broni na „lepszą o 3%”. Ulepszasz te, które lubisz,
   surowcami i częściami zdobytymi w świecie.
4. **Wszystko jest z części.** Wrogowie, pojazdy i sprzęt to złożone moduły. Zniszczone można rozebrać,
   a rozebrane da się przerobić na ulepszenia.
5. **Miasto żyje i reaguje.** Twoje działania zmieniają dzielnice: wpływy oporu, obecność władzy
   i dostępne aktywności.

## 3. Pętla rozgrywki

- **Chwila (sekundy):** huśtanie się, wypatrzenie celu, walka (strzały, walka wręcz, atak z linki,
  psionika), zbieranie części.
- **Sesja (minuty):** misja z bazy **albo** swobodna eksploracja z zadaniami pojawiającymi się w mieście.
  Kończy się powrotem z łupem.
- **Meta (godziny):** ulepszanie arsenału i 4 drzew rozwoju, rozbudowa bazy, rozwój ruchu oporu,
  odbijanie dzielnic, kolekcja pojazdów.
- **Bez końca (💡):** systemowe treści generowane przez stan miasta. Losowe zlecenia,
  kontrataki władzy na odbite dzielnice, rosnący poziom zagrożenia, wydarzenia miejskie,
  wyzwania ruchowe (wyścigi na linkach), bossowie-maszyny składani z rzadkich części.

## 4. Świat i fabuła

✅ Dystopijne miasto rządzone przez władzę zrośniętą z korporacjami. Gracz staje się zalążkiem oporu.

✅ **Niemy protagonista** (bez dialogów bohatera, twarz zasłonięta maską).

✅ Baza gracza znajduje się w świecie i rozwija się razem z ruchem oporu.

Concept arty: `docs/concepts/` (indeks z uwagami w `docs/concepts/README.md`).

⚠️ Emblematy korporacji muszą być abstrakcyjne i **nie mogą przypominać symboli religijnych,
narodowych ani istniejących marek**.

💡 **Pionowy podział klasowy** to oś świata, fabuły i rozgrywki jednocześnie:
- **Dno / Undercity:** slumsy, opór, czarny rynek, mało wrogów, tani łup.
- **Ulice:** ruch uliczny, pojazdy, patrole, życie miasta.
- **Poziom średni:** kładki, estakady, dachy. Naturalne środowisko linek.
- **Szczyty:** czyste korporacyjne wieże, najgroźniejsze maszyny, najlepsze części.

💡 **Ruch oporu jako system zarządzania:** przeznaczasz surowce i kredyty na rekrutów, kryjówki,
sieć informacyjną (odkrywa zlecenia na mapie) i warsztaty (odblokowują ulepszenia).
Opór przejmuje dzielnice, a władza próbuje je odbić.

### Mapa świata i dzielnice 🚧

✅ **Jedna duża mapa** (ok. 1 km), układ wg konceptu J1 (`docs/concepts/districts/J1_city_map.jpg`).
Gra jest na PC; telefon służy tylko do testów, więc jego budżet nie ogranicza mapy.
- ✅ **Środek: Pustostany** (obecna dzielnica: dachy, węzły, kładki, baza oporu, posterunki).
- ✅ Wokół: NW neonowa, N korporacyjna, E przemysłowa z bocznicą kolejową, SE złomowisko i port,
  SW **slumsy z Górnym Miastem**.
- ✅ **Wiadukty wyznaczają granice dzielnic:** drogowa obwodnica na wiadukcie wokół Pustostanów
  z odnogami do dzielnic i wiadukt kolejowy (nad drogowym przy skrzyżowaniach, koncept J11) od
  przemysłowej, wzdłuż południa, między slumsy a port. Pociągiem można jechać.
- ✅ **Górne Miasto jest nad slumsami, nie nad Pustostanami**, i zajmuje **tyle samo miejsca co slumsy**:
  płyta na wysokości ok. 1/3 wież przykrywa całą dzielnicę (z dziurami, przez które widać slumsy),
  a nie tylko kilka placków jak na J1. Dolne piętra wież należą do slumsów, górne do Górnego Miasta
  (przekrój J2, widoki J3/J4).
- 📝 Kolejność: plan świata z pustymi dzielnicami i wiadukty, potem slumsy z Górnym Miastem,
  potem pozostałe dzielnice.
- ✅ **Etap 1 (plan świata i wiadukty):** mapa 1 km z murem na brzegu; dzielnice wokół Pustostanów
  mają na razie makiety (szklane wieże korporacji, gęste bloki neonów z listwami, hale i kominy
  przemysłowej, stosy kontenerów w porcie; slumsy już prawdziwe, etap 2), wszystko z kolizją. HUD
  pokazuje nazwę dzielnicy po wejściu do innej.
  - **Obwodnica** na wiadukcie 11 m nad zewnętrzną połową ulicy obwodowej Pustostanów: 4 pasy,
    bariery, latarnie, rury pod płytą, filary co 42 m (nigdy na skrzyżowaniu). **6 odnóg** (N, NE po
    przekątnej, E, S, SW po przekątnej, W) zjeżdża rampą 8% na ziemię, dalej droga do brzegu mapy.
  - **Wiadukt kolejowy** 19 m: tor na podsypce, chodnik służbowy z żółtymi barierkami, słupy trakcji;
    z przemysłowej wzdłuż południa Pustostanów, łukiem na południe między slumsy a port; nad odnogą S
    przechodzi górą (J11). **Pociąg** (3 wagony) jeździ tam i z powrotem z postojem na końcach;
    na dachu wagonu da się jechać, linka zaczepiona o wagon jedzie razem z nim.
  - **Bazar pod obwodnicą** (J11): stragany, budy i beczki z ogniem za rzędem filarów, girlandy
    żarówek pod płytą.
  - 📝 Ruch samochodów (J12) w osobnym kroku.
- ✅ **Etap 2 (slumsy z Górnym Miastem, J2–J4):** makiety slumsów zastąpiła dzielnica dwupoziomowa.
  - **Płyta Górnego Miasta** na wysokości 36 m nad całymi slumsami (L, ok. 380 × 430 m), siatka
    kwartałów co 48 m: ulice z chodnikami, krawężnikami, pasami, zebrami i latarniami; na krawędziach
    płyty szklana balustrada, promenada, ławki i cyjanowy neon pod krawędzią. Komórka to **wieża**
    (100–175 m; dolne piętra w slumsach z oknami, klimatyzatorami i balkonami, nad płytą podest ze
    sklepami, witrynami, daszkiem, billboardami i tarasem z zielenią, wyżej szklane piętra korporacji
    z neonem; bryła prosta, krzyż albo uskoki; na dachu lądowisko, ogród albo anteny), **plac** (park
    z drzewami albo skwer z fontanną, kioskiem i ławkami) albo **dziura** w płycie z barierką (widok
    na slumsy, smugi światła w dół). Między sąsiednimi wieżami **kładki** ze szklanym daszkiem.
  - **Pod płytą:** dźwigary pod ulicami na filarach z głowicami na skrzyżowaniach (graffiti, plakaty,
    lampy sodowe), cień i mgła (ciemniejsze światło otoczenia pod płytą, smugi słońca z dziur i spod
    krawędzi). **Slumsy** w alejkach pod ulicami Górnego Miasta: rzędy bud z blachy, piętrowe stosy
    bud z balkonami i drabinami, stragany, beczki z ogniem, girlandy żarówek i pranie nad alejkami,
    tylne uliczki przy ścianach wież, **targi pod dziurami**. Odnoga SW obwodnicy przechodzi pod płytą
    po przekątnej (bez wież, filarów i bud na jej drodze).
  - **Windy towarowe** (6): 2 przy krawędzi płyty od strony obwodnicy i 4 w dziurach; otwarta
    platforma jeździ sama w górę i w dół z postojem, da się na niej wjechać na płytę.
  - **Wrogowie:** strażnicy korporacji patrolują place (6), drony nad płytą (4); w slumsach na razie
    bez wrogów. **Łup:** 8 skrzynek na placach Górnego Miasta (kurierskie, amunicja, zaopatrzenie,
    sejf na przepustkę), 10 tańszych w slumsach (torby zbieracza, skrzynki z narzędziami, zrzuty oporu).
  - HUD: „GÓRNE MIASTO” na płycie i wyżej, „SLUMSY” pod nią.
  - 📝 Dalej: wnętrza sklepów i wież Górnego Miasta, życie w slumsach (gangi, NPC, czarny rynek),
    ruch na ulicach płyty.

### Ruch oporu — etap 1 ✅
- **Wpływy** (poziomy 1–8, progi 0/60/150/300/500/800/1200/1700): drugi licznik obok kredytów.
  Rosną za dostarczony łup (moduł 2/4/8/15 wg rzadkości, 1 za 10 złomu, 1 za 25 kr, 5 za przepustkę),
  wykonane zlecenie (+30) i zniszczonego ciężkiego mecha (+40, od razu). **Nie wydaje się ich i nie
  przepadają**: odblokowują kryjówki i poziomy projektów. Kredyty płacą, wpływy otwierają.
- **Przepustki korporacyjne** (przedmioty przejęte od korporacji): niesiony łup jak złom (przepadają
  po śmierci, trafiają do skrzynki), z ciężkiego mecha zawsze, z wieżyczki 10%, za polowanie na elitę
  i odzysk danych po 1. Potrzebne do otwarcia kryjówek.
- **Kryjówki** (4 na mapę, w pomieszczeniach wież, coraz dalej od bazy): zamknięta = czerwony terminal;
  [F] w środku otwiera ją za kredyty i przepustki ze schowka (300/600/1000/1500 kr, 1/1/2/3 przepustki,
  wpływy 1/2/3/5). Otwarta: **dostarcza łup**, **strefa bez wrogów**, **odrodzenie** (najbliższa otwarta
  kryjówka albo baza, liczone od miejsca śmierci), **mini-handlarz** (sama amunicja, apteczki, kanistry).
  Warsztat, zlecenia, ulepszenia i moduły — tylko w głównej bazie. Na HUD: otwarte jak baza, zamknięte
  szare do 150 m.
- **Zbieracz łupu** (wariant B): po śmierci z zakładki RUCH OPORU wysyłasz zbieracza po skrzynkę.
  Bez opłaty, ale bierze działkę 30% złomu i kredytów (moduły i przepustki oddaje), wraca po 60 s
  prosto do schowka. Projekt **Zbieracze**: 20% / 40 s, potem 10% / 20 s.
- **Sieć informatorów** (projekt, 4 poziomy): 4 oferty na tablicy, częstsze sygnały (×0,6 odstępu),
  znaczniki ciężkich mechów na HUD, nagrody za zlecenia o rzadkość wyżej.
- Zakładka **RUCH OPORU** w oknie bazy: wpływy, przepustki, zbieracz, stan kryjówek, projekty.
  Dane: `resources/resistance/resistance.tres`.

### Ruch oporu — na bardzo później 📝
- **Placówki** ruchu oporu jako kolejne budynki albo ulepszenia: fabryki, laboratoria, szpitale,
  koszary, magazyny… Otwarcie nowej placówki wymaga przedmiotów przejętych od korporacji.
- **Członkowie ruchu oporu**: zatrudniamy ludzi, a placówki dają im sprzęt.
- **Opór widoczny w świecie**: w miarę rozwoju widać w mieście, jak opór walczy z władzą — od pojedynczych
  członków, przez całe drużyny, po drużyny wspierane pojazdami naziemnymi i powietrznymi.
- Przejmowanie dzielnic i kontrataki władzy na kryjówki, szybka podróż między kryjówkami,
  rosnące ryzyko przy dużym niesionym łupie.

## 5. Styl wizualny 💡

**„Stylizowany neobrutalizm przyszłości”**: pomiędzy near future a cyberpunkiem.

- Bryły: brutalistyczny beton, megabloki, estakady, kable i rury między budynkami
  (dają punkty zaczepienia dla linek!). Proste, czytelne, twarde kształty.
- Materiały: **kafle tekstur bez szwów** (beton, fasady z oknami, kraty, blacha; prompty I1–I12)
  rzutowane w świecie, bez ręcznego UV, plus **trim sheety** na detale (taśmy ostrzegawcze, neony)
  i naklejki (graffiti, zacieki, plakaty, piktogramy). Szum makro i brud od dołu łamią powtarzalność.
  (Pierwotny plan „prawie bez tekstur”, czyli płaskie kolory z jednej palety, zastąpiło teksturowanie
  wg konceptów A1/A3/F4/G1/G2.)
- Klimat robi **światło, a nie detal geometrii**: gęsta mgła atmosferyczna, wolumetryczne światło,
  bloom, emisyjne neony i reklamy.
- Paleta: przygaszony beton (szarości, ciepła ochra) i dwa kolory akcentu:
  **cyjan** (korporacja/władza) oraz **pomarańcz** (opór/gracz). Kolor niesie informację:
  cyjan to wróg, a pomarańcz oznacza swojego albo coś interaktywnego.
- Maszyny: czysty przemysłowy design, panele z widocznymi szwami, świecące „oczy” i rdzenie.

Dlaczego ten styl: najmniejszy koszt modelowania w Blenderze w stosunku do efektu. Modularne kity
budynków, brak ręcznego malowania tekstur, nierealizm wybacza niedoskonałości. Dobrze skaluje się
na rendererze Mobile, dzięki czemu buildy testowe na S25 Ultra wyglądają przyzwoicie.

## 6. Ruch: dwie linki z hakami ✅

- ✅ Dwie niezależne linki: lewa i prawa ręka, każda pod swoim przyciskiem: **Q = lewa, E = prawa**
  (pad: LB / RB). Interakcja jest pod **F**.
- ✅ **Wyrzutnie linek na biodrach** (po obu stronach pasa), więc **obie ręce są wolne**: broń
  dwuręczna i katana działają w locie. W FPP linki wystrzeliwują spod dolnych krawędzi ekranu.
  Sterowanie wyrzutniami fabularnie odbywa się przez implant lub spust przy rękawicy.
- ✅ **Trzy celowniki na HUD:** główny celownik broni na środku oraz osobny celownik linki po lewej
  i po prawej. Celownik linki pokazuje, czy w jego linii jest punkt zaczepienia w zasięgu. 💡 Przy celowniku linki widać odległość
  do punktu zaczepienia (jak na `docs/concepts/city/A7_fpp_combat.jpg`).
- 💡 Mechaniki: wahadło (swing), przyciąganie (reel-in), napęd gazowy/odrzutowy (boost),
  zaczepianie o wrogów (przyciągnięcie siebie albo wroga), szarża z linki.
- 💡 Zasoby: gaz/energia napędu jako ograniczenie, które rozwijamy w drzewie linek.
- ❓ Ograniczenie zasięgu linki i wymagane powierzchnie (wszędzie czy tylko określone materiały?).
- 💡 Komfort w FPP: lekki wzrost FOV przy prędkości, efekt pędu, opcja redukcji kołysania kamery.

- ✅ **Wejście na krawędź:** linka zaczepiona do ~2,5 m pod gzymsem sama wciąga gracza na dach;
  bez linki — w powietrzu przy ścianie z „do przodu”, gdy krawędź jest w zasięgu rąk (~2 m).
- ✅ **Bieg po ścianie z linką:** linka zaczepiona wyżej na ścianie (albo na dachu za nią) + „do przodu” przy ścianie
  = bieg pionowo w górę (9 m/s, 12 m/s ze sprintem / pełnym wychyleniem), linka się skraca, A/D przesuwa w bok.
  Przy krawędzi kończy się wejściem na dach. Skok w trakcie biegu odbija od ściany (start wahadła).
- ✅ **Sterowanie w locie:** przy szybkim locie WASD skręca tor (bez utraty prędkości), „do tyłu” hamuje.
  Na lince WASD rozbuja wahadło (siła prostopadła do linki).
- ✅ **Mocniejsze przyciąganie bez gazu** (zwijanie 9 m/s, przyciąganie 34 m/s², było 5 i 16) — po teście na PC.
- 🧪 **Gaz + zaczepiona linka = lot po prostej do kotwicy** (40 m/s, bez grawitacji i wahadła; przy dwóch
  linkach do punktu między kotwicami). Na próbę — do oceny, jak się czuje. Gaz bez linki działa jak dotąd.

- ✅ **Tryb wahadła:** kucanie (Ctrl / przycisk KUC) z zaczepioną linką w powietrzu trzyma jej długość —
  bez zwijania i przyciągania, czyste bujanie (sterowanie „do przodu” rozbuja). Linka jaśnieje, HUD: „WAHADŁO”.
- ✅ **Linie prędkości** od 20 m/s (najmocniejsze przy 45 m/s): białe promienie przy brzegach ekranu,
  zbiegające się w punkcie, do którego lecimy.
- ✅ **Kucanie ze sprawdzaniem sufitu:** pod niskim stropem gracz nie wstaje, dopóki nie wyjdzie spod niego.

### Do zrobienia (ruch) 📝
- 💡 **Ulepszenie: bieg po ścianie w poziomie bez linki** (ścieżka mobilności).
- 💡 **Ulepszenie: jetpack z gazu.** Krótkotrwały ciąg pozwalający wznieść się kawałek w górę, utrzymać
  wysokość albo wyhamować w locie. Kandydat do drzewa rozwoju linek.

## 7. Walka i arsenał ✅

- ✅ Gracz **ulepsza broń, którą ma**, zamiast zmieniać ją na lepszą.
- 💡 **Łup = części i mody, nie bronie.** Z wrogów wypadają moduły (lufy, rdzenie, sensory, płytki)
  z losowymi cechami. Montujesz je w swojej broni. Zostaje emocja lootu, ale bez mielenia statystyk.
- 💡 Mały arsenał bazowy (np. pistolet, karabin, strzelba, broń ciężka i broń biała), a każda broń
  ma drzewko ulepszeń i sloty modów.
- ✅ **Strzelba SG-12 „Taran”** (slot 3): 10 śrucin po 9 obrażeń, pełne obrażenia do 8 m, potem spadek
  do 25% przy 30 m; 6 naboi, ładowanie po jednym naboju (strzał przerywa ładowanie), pompka po strzale.
  **Ruch:** strzał w powietrzu odpycha gracza do tyłu (7 m/s) — przedłużenie lotu, hamowanie przed
  krawędzią, mały „rocket jump” w bok. Osobny zapas **naboi do strzelby** (24 na start, limit 48,
  ulepszenie „Pas na naboje” +12), paczki u handlarza (8 za 24 kr) i z wrogów (czerwona skrzyneczka; mech zawsze).
  Zakładka **STRZELBA** w warsztacie, sloty **lufa / komora / dławik**; cechy: obrażenia śrutu, liczba śrucin,
  rozrzut, zasięg (próg spadku), szybkostrzelność, czas ładowania naboju, odrzut w locie, magazynek.
  HUD: okrąg celownika = stożek śrutu, jedna zbiorcza liczba obrażeń na strzał.
- ✅ **Arsenał i zestaw („2 główne + pistolet”).** Gracz nosi naraz **2 bronie główne** (klawisze 1 i 3),
  **katanę** (2) i **pistolet P-4** (4); kółko / poprzednia–następna przełącza wszystkie cztery.
  Bronie główne do wyboru: AR-7, SG-12, BR-4, DM-5, SR-9 — wybór w zakładce **ARSENAŁ** okna bazy, tylko w bazie
  albo w kryjówce (domyślnie AR-7 + SG-12). Wybrana broń z drugiego slotu zamienia się miejscami.
  - **Od startu:** AR-7, SG-12, P-4 i katana. **Kupno raz, na stałe, u handlarza:** BR-4 za 150 kr,
    DM-5 za 250 kr, SR-9 za 450 kr. Moduły BR-4/DM-5/SR-9 wypadają (z wrogów, w ofercie handlarza, w nagrodach) dopiero po zakupie.
  - **Amunicja:** P-4 ma **zapas bez limitu** (liczy się tylko magazynek; HUD „/ ∞”), BR-4 i DM-5 strzelają
    **amunicją karabinu**, SR-9 ma **osobne naboje** (10 na start, limit 25, paczka 5 za 30 kr u handlarza,
    z wrogów: mech 80%, wieżyczka 25%; niebieska skrzyneczka).
  - **P-4:** 26 obr., półautomat (min. 0,14 s między strzałami), 12 naboi, przeładowanie 1,3 s
    (z pustego ×1,25, zamek na zaczepie), lekki odrzut. Sloty **lufa / zamek / celownik**.
  - **BR-4** (karabin bojowy, między AR-7 a DM-5): 32 obr. (krytyk ×1,1), półautomat (do 360 strz./min),
    20 naboi, przeładowanie 1,7 s (z pustego ×1,35, zamek na zaczepie), umiarkowany odrzut, **kolimator** bez
    powiększenia lunety (celowanie ~×1,25, broń i ręce zostają na ekranie). Sloty **lufa / rdzeń / celownik**.
  - **DM-5:** 60 obr. (krytyk ×1,2), półautomat (0,3 s), 10 naboi, przeładowanie 2,2 s, mocny odrzut,
    luneta ~×3. Sloty **lufa / rdzeń / luneta**.
  - **SR-9:** 150 obr. (krytyk ×1,6), zamek ręczny (cykl ~1,2 s; strzał zablokowany, póki zamek jest
    w ruchu; po ostatnim naboju łuska zostaje w komorze), 5 naboi, przeładowanie 2,8 s, luneta ~×5,5
    (przy pełnym celowaniu znika model i ręce, zostaje maska z krzyżem, HUD chowa celownik), duży rozrzut z biodra.
    Sloty **lufa / zamek / luneta**.
  - Półautomaty strzelają raz na wciśnięcie. Perki broni palnej (przebicie, rykoszet, martwe oko,
    znakowanie celów, szybka ręka, oszczędny magazynek) działają ze wszystkimi.
- ✅ Kilka broni białych. Na pewno **katana** i **ostrza energetyczne**.
- ✅ **Tarcza energetyczna** (jak *energy shield* w Path of Exile): osobna pula przed zdrowiem (50 pkt),
  dopóki ma ładunek przejmuje 70% każdego trafienia (reszta w zdrowie), po 3 s bez trafień odnawia się
  (25 pkt/s). Pęknięcie i odnowa mają dźwięk, HUD: cyjanowy pasek nad zdrowiem i cyjanowy błysk.
  Zakładka **TARCZA** w warsztacie, 3 sloty: **emiter** (pojemność, pochłanianie, opóźnienie odnowy),
  **kondensator** (pojemność, szybkość odnowy), **regulator** (opóźnienie i szybkość odnowy).
  Moduły tarczy wypadają z wrogów, są u handlarza i w nagrodach; ulepszanie, przekucie i rozbiórka jak przy broni.
  Pochłanianie ma górną granicę 95%.

### Waluty: złom i kredyty ✅
- **Złom = sprzęt.** Wydawany w warsztacie na moduły (rozwój buildu, główny postęp).
- **Kredyty = ludzie i usługi.** Wydawane u handlarza (zapasy, moduły, stałe ulepszenia)
  i na ruch oporu (kryjówki, projekty: informatorzy, zbieracze).
- Wymiana tylko w jedną stronę: złom można sprzedać za kredyty, za kredyty nie kupisz złomu.
- ✅ **Warsztat (złom):**
  - **rozbiórka** modułu ze schowka: 5 / 12 / 30 / 70 złomu wg rzadkości + połowa złomu włożonego w moduł;
  - **ulepszanie** +1…+5: każdy poziom wzmacnia wszystkie cechy modułu o 8% ich wartości,
    koszt = baza rzadkości (8 / 15 / 30 / 60) × numer poziomu;
  - **przekucie cechy**: wybrana cecha zmienia się na losową inną z puli slotu (bez powtórek),
    pozostałe zostają; każde przekucie tego modułu podnosi cenę kolejnego o 50%;
  - **porównanie** przed montażem: zmiana premii broni po zamianie modułu (zielone = lepiej).
  - ❌ Odrzucone: strojenie wartości, podnoszenie rzadkości, wytwarzanie zapasów ze złomu.
  - Ceny w `resources/loot/crafting.tres`.
- ✅ Kryjówki w mieście i zbieracz łupu — patrz „Ruch oporu — etap 1”.
- ✅ ~~Ile broni na starcie i jak je odblokowujemy?~~ Od startu AR-7, SG-12, P-4 i katana; BR-4, DM-5 i SR-9
  kupuje się raz, na stałe, u handlarza (patrz „Arsenał i zestaw”).

### Śmierć i ekstrakcja ✅
- **Wyposażenie zostaje**: bronie, zamontowane mody i sprzęt.
- **Tracisz wszystko, co niesiesz**: surowce, kredyty, nowe moduły i modyfikatory.
- ✅ Zapas amunicji, apteczki i kanistry gazu **zostają** (to wyposażenie, nie łup).
- Łup liczy się dopiero po **dostarczeniu do bazy**. Każda wyprawa ma klimat extraction.
- ✅ **Odzyskanie łupu (jedna szansa):** po śmierci niesiony łup zostaje w skrzynce z czerwonym słupem
  w ostatnim miejscu, gdzie gracz stał (znacznik „TWÓJ ŁUP” na HUD). Podejście oddaje łup do niesionych;
  kolejna śmierć przed odzyskaniem kasuje starą skrzynkę. Skrzynka nie przetrwa wyjścia z gry.
- ✅ **Upadek pod miasto zabija** (poniżej −30 m); łup zostaje w ostatnim miejscu, gdzie gracz stał na podłodze.
- ✅ Kryjówki ruchu oporu: dodatkowe punkty zdania łupu i odrodzenia (otwierane za kredyty i przepustki).
- 💡 Rosnące ryzyko: im więcej niesiesz, tym bardziej polują na ciebie maszyny.

## 8. Rozwój postaci: 4 drzewka (nie wykluczają się) 🚧

**Ustalone (ankieta):**
- **Punkty z doświadczenia:** XP za zabicia (więcej za elity, wieżyczki i mechy), ukończone zlecenia i dostawy
  łupu do bazy → poziomy → **1 punkt na poziom**. XP nie przepada przy śmierci.
- **4 drzewka z progami:** głębsze węzły odblokowują się po wydaniu X punktów w danej ścieżce
  (próg I: od razu, II: 5 pkt, III: 10 pkt, ultimate: 15 pkt). Perki mają poziomy 1–3.
  **Reset punktów w bazie za kredyty** (cena rośnie z poziomem postaci).
- **Aktywne zdolności:** fioletowy **pasek psi-energii** (odnawia się, szybciej za zabicia), **2 sloty** na
  aktywne zdolności + **ultimate** ładowany walką (osobny przycisk). Mobilność korzysta z istniejących
  przycisków (gaz, kucanie, linki), więc nie zajmuje slotów.
- **Kolejność:** najpierw system (XP, poziomy, okno drzewka, zapis, reset) + po 2–3 perki z każdej ścieżki
  (⭐ = etap 1), potem kolejne etapy po jednej ścieżce.
- **Stan:** ✅ etap 1: system (XP, poziomy, zakładka ROZWÓJ w bazie, zapis, reset), pasek psi-energii,
  2 sloty aktywnych zdolności (Z/X, na padzie prawa gałka i „share”, na telefonie PSI 1/2) i wszystkie perki ⭐.
  Ultimate ma osobny przycisk (V, na padzie View/Back — Y zajmuje interakcja, na telefonie ULT).
  ✅ etap 2a: próg II broni palnej (Przebijające pociski, Rykoszet, Analiza słabych punktów).
  ✅ etap 2b: próg II walki wręcz (Ładowany cios, Egzekucja, Łańcuch).
  ✅ etap 2c: próg II psioniki (Telekineza, Wabik, Bariera kinetyczna).
  ✅ etap 2d: próg II mobilności (Proca, Podwójne linki, Parkour, Uderzenie z powietrza).
  ✅ etap 3a: próg III broni palnej i walki wręcz (Martwe oko, Rzut kataną).
  ✅ etap 3b: próg III psioniki (Czarna dziura, Przejęcie maszyny, Zakrzywienie grawitacji).
  ✅ etap 3c: próg III mobilności (Hak w wroga: przyciąganie i abordaż, Jazda na maszynie, Jetpack).
  ✅ etap 4: ultimate wszystkich ścieżek (Znakowanie celów, Tysiąc cięć, Spowolnienie czasu, Meteor).
  Dalej: strojenie liczb i synergie między ścieżkami.
- **Trzymane zdolności:** Telekineza i Bariera działają, dopóki trzymasz przycisk slotu (koszt na start
  + zużycie na sekundę, limit czasu); puszczenie = rzut / odesłanie pocisków. Wabik i reszta: jedno wciśnięcie.
- **Martwe oko (ankieta):** zwalnia **cały świat** razem z graczem (klasyczny bullet time), celowanie myszą
  zostaje szybkie, dźwięk lekko niższy.
- **Zakrzywienie grawitacji (ankieta):** **przyklejenie do ściany** — przez kilka sekund dotknięta ściana
  działa jak podłoga: WASD względem widoku (patrząc w ścianę = w górę), lekki przechył kamery, można strzelać,
  skok odbija od ściany, górna krawędź wybija na dach. Osobny tryb ruchu, reszta ruchu bez zmian.
- **Przejęcie maszyny (ankieta):** po czasie przejęta maszyna **przeciąża się i wybucha** (rani wrogów obok,
  łup i XP jak za zabicie). Tylko wieżyczki i drony; przejęta nigdy nie strzela do gracza.
- **Jetpack (ankieta):** z perkiem gaz w powietrzu bez linek **zastępuje** ciąg w kierunku wzroku: unosi w górę,
  a klawisze ruchu sterują lotem w poziomie. Zryw do przodu daje Dash gazem, z linką gaz działa jak dotąd.
- **Hak w wroga (ankieta):** linka łapie wroga tylko wtedy, gdy perk coś z nim zrobi (celownik linki pokazuje
  PRZYCIĄGNIJ / ABORDAŻ / JAZDA / HAK). Kolejność: katana + Abordaż → abordaż; dron albo mech + Jazda →
  jazda; Przyciąganie → z bronią palną lekki wróg leci pod nogi, ciężki (mech, wieżyczka, nadajnik) albo
  z kataną **tylko obrywa**. Abordaż kończy się **automatycznym cięciem** po dolocie (doskok goni cel).
- **Jazda na maszynie (ankieta):** maszyna **próbuje cię zrzucić** — dron szarpie i kręci się, mech obraca
  korpusem; wisząc na niej nie strzela do ciebie, a linka zrywa się po czasie z perku.
- **Ultimate (ankieta):** **jeden wybrany** ultimate (zakładka ROZWÓJ, pierwszy wykupiony wybiera się sam),
  **wspólny pasek** ładowany walką: obrażenia zadane maszynom i ich zniszczenie (wg XP, więc elity i mechy
  dają więcej). Pasek nie przepada po śmierci ani przy resecie punktów, nie ładuje się w trakcie ultimate,
  w bazie ultimate nie działa. Pełny pasek + przycisk = ultimate.
  - **Znakowanie celów** (broń palna): czas niemal staje, celownik znakuje części wrogów, nad którymi przejdzie,
    ogień dodaje kolejny znacznik na tę samą część; puszczenie przycisku (albo koniec czasu) = seria w każdy
    znacznik naraz, bez zużycia naboi. Znaczniki na już zniszczonym wrogu idą w innego oznaczonego.
  - **Tysiąc cięć** (katana): przeskoki do widocznych wrogów w zasięgu z cięciem w każdego (kolejne cięcie
    tego samego celu słabsze), w trakcie nic nie rani, na koniec powrót na miejsce startu.
  - **Spowolnienie czasu** (psionika): świat zwalnia, gracz porusza się, strzela i tnie w normalnym tempie.
  - **Meteor** (mobilność): wybicie w górę, celowanie w zwolnionym czasie (pierścień fali na ziemi), ogień albo
    ponownie przycisk = pikowanie w punkt i fala, która rani, odrzuca i zrzuca z dachów; w trakcie nic nie rani.
- **Rzut kataną (ankieta):** pod **przeładowaniem (R)** — katana nie przeładowuje; ponowne R przywołuje ostrze.
- **Ładowany cios (ankieta):** ładuje się **trzymaniem ognia** z kataną. Kombinacja cięć zawsze powstaje
  tylko z kolejnych kliknięć (kliknięcie = cięcie); z perkiem trzymanie po cięciu ładuje cios.
- **Liczby (start, do strojenia):** poziom L→L+1 = 100·L^1,25 XP; strażnik 20 XP, pies 15, dron 25, wieżyczka 30,
  mech 250, elita ×3, zlecenie 250, dostawa: moduł 5–40 wg rzadkości + 1 XP za 5 złomu.
  Reset: 100 kr + 30 kr × poziom postaci.
  Psi: 100 energii, odnowa 7/s po 1 s, +15 za zabicie; pchnięcie 35 (odnowienie 1,5 s), skok 30 (2 s).
  Dash gazem: 30 gazu, okno podwójnego kliknięcia 0,3 s. Wślizg: od 7,5 m/s.
  Przebicie: do 2 razy (część wroga albo osłona do 0,45 m), zostaje 50/65/80% obrażeń.
  Rykoszet: raz na strzał, ×0,7 obrażeń, wróg do 12/18/25 m od miejsca trafienia.
  Słabe punkty: odsłonięte wnętrze (60% rozmiaru części) = krytyk ×1,5/×2/×2,5 prosto w zdrowie.
  Ładowany cios: od 0,3 s trzymania, pełny po 1 s = ×2/×2,5/×3 obrażeń, pancerz części ×3, płyty bez osłabienia,
  ruch ×0,7 podczas ładowania. Egzekucja: ledwo żywy = poniżej 15/22/30% zdrowia (albo rozbrojony; mech
  i nadajnik tylko ledwo żywe), zwrot 25 gazu i 30% tarczy. Łańcuch: 1,5 s po zabiciu doskok do 10/13/16 m
  w stożku 75° z obrotem kamery.
  Telekineza: 20 psi + 12/s (do 4 s), cel do 25 m w stożku 12°, rzut 22/28/34 m/s, uderzenie 2,2 obrażeń
  za m/s; mech, wieżyczka i nadajnik za ciężkie. Wabik: 40 psi, odnowienie 8 s, do 18 m przed graczem,
  80 zdrowia, przyciąga wrogów do 35 m, trwa 5/7/9 s. Bariera: 15 psi + 10/s (do 5 s), półkula 1,9 m, łuk 150°,
  do 24 pocisków, odesłane ×1/×1,5/×2.
  Martwe oko: czas ×0,45/×0,35/×0,25, 14 gazu na sekundę czasu rzeczywistego (start od 10 gazu), na ziemi
  od poz. 2 przez 1,5/3 s na jedno celowanie, przejście 0,15 s.
  Rzut kataną: zasięg 16/20/25 m, lot 32 m/s, powrót 40 m/s (przez przeszkody), obrażenia ×1/×1,35/×1,7
  pełnego cięcia, części ×2,5 (łatwo odpadają), każda część raz na odcinek lotu; Egzekucja i Łańcuch działają.
  Czarna dziura: 45 psi, odnowienie 12 s, do 30 m pod celownikiem (najwyżej 3 m nad podłogą), 3 s, promień
  7/9/11 m, wciąga do 11 m/s i trzyma w powietrzu, 14 obrażeń/s, zapadnięcie 25 obrażeń + odrzut 12 m/s;
  wieżyczki tylko obrywają, mech wciągany w 25%. Przejęcie: 50 psi, odnowienie 15 s, wieżyczka albo dron do
  35 m w stożku 12°, 6/9/12 s, strzały ×3 obrażeń w najbliższego widocznego wroga, wybuch 60 obrażeń w 6 m.
  Zakrzywienie grawitacji: 40 psi, odnowienie 14 s, 6/9/12 s, chód 7 m/s (sprint 10).
  Hak w wroga: trafienie 20/35/50, przyciąganie 18 m/s do 2,4 m od gracza (najwyżej 1,5 s), potem 1,2 s
  oszołomienia; ciężki = odporność na odrzut > 0,6. Abordaż: lot 40 m/s (do 1,4 s), cięcie ×1,5/×2/×2,5
  z premią za prędkość lotu. Jazda: linka trzyma 4/6/8 s. Jetpack: ciąg 34 m/s² (netto ok. +12 m/s² w górę)
  do 10 m/s wznoszenia, sterowanie 22 m/s², × 1/1,25/1,5; gaz × 1/0,85/0,7.
  Ultimate: pasek 100, 0,04 za punkt obrażeń, zniszczenie = 0,4 × XP za maszynę (strażnik ok. 13 razem
  z obrażeniami, mech ok. 140 = pełny pasek). Znakowanie: 6/9/12 znaczników, 5 s, czas ×0,05, strzał ×4
  obrażeń (śrut: cały strzał), zasięg 80 m. Tysiąc cięć: 6/8/10 cięć, cele do 22 m, cięcie ×4 obrażeń katany
  (kolejne w ten sam cel ×2), przeskok co 0,16 s. Spowolnienie: świat ×0,3 przez 5/6,5/8 s. Meteor: wybicie
  32 m/s przez 0,6 s, celowanie do 3 s (czas ×0,25, zasięg 90 m), pikowanie 65 m/s, fala 10 m:
  90/120/150 obrażeń (na brzegu 40%), odrzut 18 m/s + 9 w górę, oszołomienie 1,6 s.

### Broń palna
| Próg | Perk |
|---|---|
| I | ⭐ **Oszczędny magazynek** — szansa, że strzał nie zużyje naboju (10/20/30%) |
| I | ⭐ **Szybka ręka** — zabicie od razu przeładowuje magazynek; poz. 2: ostatni nabój w magazynku ×2 obrażeń |
| I | ⭐ **Zmysł łowcy** — podświetlenie wrogów w pobliżu (przez ściany) podczas celowania |
| II | ✅ **Przebijające pociski** — kula przechodzi przez część wroga i cienką osłonę (słabnie) |
| II | ✅ **Rykoszet** — pocisk w ścianę odbija się raz w najbliższego wroga |
| II | ✅ **Analiza słabych punktów** — odstrzelona część odsłania wnętrze, trafienia w nie liczą się jak krytyk |
| III | ✅ **Martwe oko** — celowanie w locie zwalnia czas (kosztem gazu); poz. 2: krótko także na ziemi |
| Ult | ✅ **Znakowanie celów** — czas staje, znakujesz części wrogów, puszczenie = seria w każdy znacznik |

### Walka wręcz
| Próg | Perk |
|---|---|
| I | ⭐ **Dalszy doskok** — większy zasięg i prędkość doskoku do wroga |
| I | ⭐ **Ściana stali** — trzymany blok zatrzymuje prawie wszystkie pociski z przodu |
| I | ⭐ **Kontra** — po idealnej paradzie następne cięcie jest natychmiastowe i krytyczne ×2 |
| II | ✅ **Ładowany cios** — trzymanie ognia ładuje potężne cięcie, które przebija płyty pancerza |
| II | ✅ **Egzekucja** — rozbrojony albo ledwo żywy wróg ginie od jednego cięcia, zwrot gazu i tarczy |
| II | ✅ **Łańcuch** — zabicie cięciem daje darmowy doskok do następnego wroga w zasięgu |
| III | ✅ **Rzut kataną** — ostrze leci jak bumerang, odcina części po drodze i wraca |
| Ult | ✅ **Tysiąc cięć** — przeskakujesz między wrogami w zasięgu, tnąc każdego, i wracasz na miejsce |

### Psionika (neuroimplant)
| Próg | Perk |
|---|---|
| I | ⭐ **Psi-pchnięcie** (aktywna) — fala odpycha wrogów przed tobą; z krawędzi dachu prosto w przepaść |
| I | ⭐ **Skok antygrawitacyjny** (aktywna) — wybicie bardzo wysoko w górę |
| I | ⭐ **Zakrzywienie światła** (pasywna) — wrogowie dostrzegają cię z dużo mniejszej odległości |
| II | ✅ **Telekineza** (aktywna) — złap wroga, przenieś i rzuć w ścianę, przepaść albo w innego wroga |
| II | ✅ **Wabik** (aktywna) — iluzja gracza ściąga ogień wrogów |
| II | ✅ **Bariera kinetyczna** (aktywna) — zatrzymuje pociski w powietrzu, po puszczeniu lecą z powrotem |
| III | ✅ **Czarna dziura** (aktywna) — pole grawitacyjne wsysa wrogów, rani i wytrąca z równowagi |
| III | ✅ **Przejęcie maszyny** (aktywna) — wieżyczka albo dron walczy przez chwilę po twojej stronie |
| III | ✅ **Zakrzywienie grawitacji** (aktywna) — ściany budynków stają się podłogą |
| Ult | ✅ **Spowolnienie czasu** — świat zwalnia, ty nie |

### Linki i mobilność
| Próg | Perk |
|---|---|
| I | ⭐ **Dłuższe linki** — większy zasięg zaczepienia |
| I | ⭐ **Dash gazem** — podwójne szybkie kliknięcie gazu: zryw do przodu albo w wciśniętym kierunku |
| I | ⭐ **Wślizg** — kucanie w biegu albo przy lądowaniu = ślizg zachowujący pęd, można strzelać |
| II | ✅ **Proca** — puszczenie linki, gdy bujanie wynosi w górę po drugiej stronie kotwicy, daje doładowanie +6/+9/+12 m/s (napis „PROCA” przy celowniku) |
| II | ✅ **Podwójne linki** — bez perku nowy strzał czeka, aż hak wróci do biodra; z perkiem nowy hak wylatuje od razu i leci o 40/80/120% szybciej |
| II | ✅ **Parkour** — bez linki, raz na lot: bieg w górę ściany przed sobą albo wzdłuż ściany obok (szybki lot) przez 0,5/0,75/1 s; skok = odbicie |
| II | ✅ **Uderzenie z powietrza** — kucanie w locie bez linki (min. 2,5 m nad ziemią): pikowanie i fala przy lądowaniu w promieniu 4/5,5/7 m (obrażenia 2,5 za metr spadku, 15–80, odrzut i oszołomienie) |
| III | ✅ **Hak w wroga: przyciąganie** — linka rani wroga; z bronią palną przyciągasz go do siebie |
| III | ✅ **Hak w wroga: abordaż** — z bronią białą przyciągasz siebie do wroga |
| III | ✅ **Jazda na maszynie** — linka zaczepia się o drona albo mecha jak ruchoma kotwica |
| III | ✅ **Jetpack** — gaz bez linek unosi w górę, kierunek lotu sterowany klawiszami ruchu |
| Ult | ✅ **Meteor** — wybicie w górę, celowanie w zwolnionym czasie, pikowanie i fala, która zrzuca z dachów |

💡 Synergie między ścieżkami są najfajniejszą częścią buildów, np. telekineza i linka ciągną wroga
w powietrze, a strzał w locie go kończy; psi-pchnięcie z krawędzi dachu; kontra + łańcuch.

## 9. Przeciwnicy ✅

- ✅ Maszyny humanoidalne i niehumanoidalne.
- ✅ **Składane z modularnego zestawu części** (korpusy, nogi, ramiona, głowy/sensory, broń, pancerz).
- 💡 Części mają strefy trafień: można odstrzelić broń, nogi albo sensor. Odstrzelone części
  są łupem, więc sposób walki decyduje o tym, co zdobędziesz.
- ✅ Archetypy na start: dron latający, pies/czworonóg, humanoid-strażnik, ciężki mech, wieżyczka.
- ✅ **Wzrok:** spokojny wróg wykrywa gracza z 40 m (dron 45 m), zaalarmowany śledzi do 65 m (dron 70 m)
  i odpuszcza po 10 s bez kontaktu wzrokowego.
- ✅ **Baza oporu to bezpieczna strefa:** maszyny nie widzą gracza w bazie ani martwego, przerywają walkę.
  Po śmierci gracza wrogowie ze zlecenia znikają; po innym końcu zlecenia ci walczący obok znikają,
  gdy gracz odleci (70 m) albo wróci do bazy.

### Posterunki i skrzynki (dzielnica „Pustostany”) ✅

Obecna dzielnica to **Pustostany**: slumsy pod wieżami korporacji (nazwa na HUD na starcie).
- ✅ **Posterunki wrogów** (koncept J14): 4 dachy zamienione w ufortyfikowane punkty (wieża strażnicza,
  moduły, lądowisko dronów, maszt, kontener, zapory i worki z piaskiem). Załoga: 2 wieżyczki, 3–4 strażników,
  dron, czasem psy. Załoga się nie odradza.
- ✅ **Alarm:** gdy jedna maszyna zauważy gracza, alarmuje całą załogę; najbliższy niezdobyty posterunek
  wysyła 2 drony posiłków (najwyżej raz na 90 s).
- ✅ **Zdobycie:** zniszczenie całej załogi = 150 XP, 25 wpływów ruchu oporu, 60 kr i otwarte skrzynie
  korporacji (skrzynia i szafa na broń). Po 8 minutach, gdy gracz jest daleko, korporacja odbija posterunek
  (załoga i zamknięte, pełne skrzynie wracają).
- ✅ **Między posterunkami jest spokojniej:** mniej krążących strażników, bez wieżyczek poza posterunkami.
- ✅ **Skrzynki z łupem** (koncept J15), otwierane przytrzymaniem F: skrzynka z narzędziami, skrzynia
  zaopatrzenia, torba zbieracza, apteczka ścienna, zrzut ruchu oporu, skrzynia z amunicją, walizka kuriera,
  sejf (przepustka korporacyjna), sejf ścienny (włamanie: hałas alarmuje wrogów w pobliżu), skrzynia
  korporacji i szafa na broń (tylko na zdobytym posterunku). Część skrzynek w mieście się odnawia.

## 10. Żywe miasto i pojazdy ✅

- ✅ Ruch uliczny i przechodnie, kradzież pojazdów, garaż, sprzedaż i rozbiórka na części.
- 💡 Pojazdy są z modułów, tak jak wrogowie (wspólny system części).
- ✅ **Odłożone na później** (po vertical slice).
- ⚠️ Zakres: pojazdy są bardzo kosztowne (fizyka jazdy, AI ruchu, garaże). Linki dają tak dużą
  mobilność, że pojazdy muszą mieć inną rolę (transport łupu, pościgi, kolekcja).
  **Propozycja: odłożyć do późniejszego etapu.**

## 10a. Pora dnia i pogoda ✅
- Pełny **cykl dnia i nocy** oraz **pogoda** (deszcz, mgła, smog, burza).
- 💡 Wpływ na rozgrywkę: w nocy więcej patroli i lepszy łup, deszcz ogranicza widoczność sensorów maszyn.
- Technicznie: dynamiczne słońce i niebo, mgła wolumetryczna na PC; na telefonie wersja uproszczona.

## 11. Sterowanie

- PC: mysz i klawiatura, gamepad.
- Android (testy): dotyk, czyli wirtualny joystick oraz przyciski strzału i obu linek.

## 12. Plan etapów 💡

1. 🚧 **Prototyp ruchu (graybox)** (w toku, pierwsza wersja gotowa): kontroler FPP i dwie linki w szarym mieście z bloków.
   *Najważniejszy test projektu: czy latanie jest frajdą?*
2. 🚧 **Prototyp walki** (w toku): strzelanie, walka wręcz, jeden wróg z części, odstrzeliwanie części.
   - ✅ Karabin AR-7: hitscan, odrzut z częściowym powrotem, rozrzut rosnący w serii, celowanie przez kolimator,
     przeładowanie, błysk, smugi, iskry, dziury, łuski, liczby obrażeń, znaczniki trafień, hitstop przy zabiciu.
   - ✅ Strażnik z modułów: głowa (krytyk ×2,2, odstrzelenie = śmierć), ramię z bronią (odstrzelenie = rozbrojenie),
     drugie ramię, tułów, nogi. Ostrzega okiem przed serią; trafia gorzej, gdy gracz szybko leci.
   - ✅ Katana: kombinacja 3 cięć (trzecie ×1,5), cięcie trafia w część pod celownikiem (głowa = zabicie,
     ramiona odpadają od jednego cięcia), doskok do wroga do 8 m, premia za pęd (do ×2,5 przy ~37 m/s,
     więc cięcie z wahadła jest najmocniejsze), blok z przodu (−80% obrażeń). Przełączanie broni 1/2/kółko.
   - ✅ **Idealna parada**: przez 0,2 s od podniesienia bloku trafienie z przodu jest odbijane — zero obrażeń,
     pocisk wraca do strzelca (3× obrażenia strzału, trafia w część najbliższą środkowi), strzelec przerywa
     serię na 1,5 s. Sparowane ugryzienie psa odrzuca go i wytrąca z ataku. Wybuchów (rakiety, kamikaze,
     tupnięcie) nie da się sparować. Okno otwiera się najwyżej co 0,5 s; po nim zostaje zwykły blok.
     HUD: biały celownik w oknie, napis „PARADA!”, dźwięk dzwonu.
   - ✅ **Cięcie w locie**: w powietrzu z zaczepioną linką albo od 12 m/s „ogień” to szeroki poziomy zamach
     (0,35 s), który tnie każdego wroga w promieniu 2,6 m wokół gracza (każdego raz) — przelot przez grupę
     wrogów. ×1,4 obrażeń plus premia za prędkość, mały dopęd wzdłuż lotu, odnowienie 0,7 s.
     HUD: pomarańczowy okrąg celownika, gdy cięcie w locie jest gotowe.
     Cechy modułów katany: okno parady (rękojeść), siła odbitego pocisku i obrażenia cięcia w locie (ostrze, rdzeń).
   - 📝 Do zrobienia (walka wręcz): ostrza energetyczne, animacje zamachu zależne od kierunku ruchu kamery,
     parada rakiet mecha (odbicie pocisku fizycznego).
3. 🚧 **Pętla łupu:** surowce i części, ulepszanie broni, baza (na razie menu).
   - ✅ Moduły z maszyn: 4 rzadkości (zwykły, niepospolity, rzadki, legendarny; 1–3 cechy), słup światła
     w kolorze rzadkości, przyciąganie do gracza. Złom wydawany w warsztacie (rozbiórka, ulepszanie, przekucie).
   - ✅ **3 sloty na broń**: karabin — lufa, rdzeń, sensor; strzelba — lufa, komora, dławik; katana — ostrze, rękojeść, rdzeń.
   - ✅ Baza oporu **ukryta w dużym budynku** (koncepty G1–G3): kładka z rurami prowadzi do zabitej bramy,
     w środku hala z punktem kontrolnym, antresolą z pryczami, warsztatem, klatką na łup, tablicą zleceń
     i kontenerem handlarza; na dachu punkt obserwacyjny. Wejście do hali dostarcza łup, warsztat [F].
     Śmierć = utrata niesionego łupu. Schowek i zamontowane moduły zapisywane na dysk.
   - ✅ Warsztat za złom: rozbiórka, ulepszanie modułów +1…+5, przekucie cechy, porównanie przed montażem
     (szczegóły w „Waluty: złom i kredyty”).
   - ✅ Znacznik bazy na HUD (jaśniejszy, gdy niesiesz łup) i odzyskanie łupu z miejsca śmierci.
4. 🚧 **Więcej wrogów i zadania:**
   - ✅ Dron latający: patroluje między budynkami, krąży 14 m od gracza i ~6 m nad nim, strzela seriami z góry.
     Części: sensor (krytyk ×2, zniszczenie = śmierć), działko (zniszczenie = atak kamikaze z narastającym piskiem),
     4 wirniki (odstrzelenie jednego = dron spada, kręcąc się, i wybucha przy uderzeniu), kadłub. Własny łup
     (więcej złomu). 5 dronów w pierścieniu 60–120 m od bazy.
   - ✅ **Zlecenia:** tablica w bazie (zakładka ZLECENIA w warsztacie, 3 oferty różnych rodzajów)
     + sygnały w mieście (co 60–120 s, 20 s na przyjęcie klawiszem F). Jedno aktywne zlecenie naraz.
     Rodzaje: **polowanie na elitę** (złota, wzmocniona maszyna ×3 zdrowia, ×1,5 obrażeń + eskorta dronów),
     **sabotaż nadajnika** (cel z części, strażnicy i dron), **odzysk danych** (zabierz rdzeń i dowieź do bazy;
     w tym czasie co 12 s nadlatuje dron łowca, maks. 3), **wyścig na linkach** (6 pierścieni nad dachami,
     limit czasu od długości trasy, start w pierwszym pierścieniu).
     Nagroda: moduł o rzadkości wylosowanej z góry (elita min. rzadki, reszta min. niepospolity) + złom
     + **kredyty** (wydawane u handlarza). Nagroda trafia do niesionego łupu (trzeba ją dowieźć).
     Śmierć = zlecenie przepada. Złoty słup światła nad celem i znacznik na HUD.
   - ✅ **Handlarz** na dachu bazy (zakładka HANDLARZ w oknie bazy, [F] przy nim). Kupno za kredyty:
     amunicja (paczka 30 szt. za 20 kr albo uzupełnienie do pełna), apteczka (+50 HP, klawisz H, 40 kr),
     kanister gazu (pełny zbiornik, klawisz G, 30 kr), maks. 3 sztuki każdego; stałe ulepszenia, każde 3 poziomy
     z ceną ×2 za poziom: pancerz (+20 zdrowia), zbiornik gazu (+25), ładownice (+120 limitu amunicji);
     4 moduły co najmniej niepospolite (cena wg rzadkości, nowa dostawa po każdym dostarczeniu łupu).
     Sprzedaż: złom (2 kr/szt.) i moduły ze schowka.
   - ✅ **Amunicja ograniczona i zapisywana:** zapas 180 na start, limit 360. Wrogowie: 40% szansy na paczkę
     15–30 naboi (magnes jak złom, trafia od razu do zapasu, nie przepada po śmierci).
   - ✅ **Wieżyczka:** stoi w narożnikach dachów, głowica obraca się powoli (szybki ruch ją wyprzedza),
     przed serią celuje laserem. Tarcza chroni sensor od frontu — trzeba zajść z boku albo z góry; odstrzelona
     lufa rozbraja.
   - ✅ **Czworonóg (pies):** stada po 2, biegają po dachach, kładkach i schodach, z bliska przysiadają i skaczą
     z ugryzieniem. Odstrzelone nogi spowalniają (bez dwóch nie skacze), głowa to krytyk.
   - ✅ **Ciężki mech:** dwunożny kolos (~3,2 m) pilnujący jednego dużego dachu, 2 na mapę, daleko od bazy.
     Korpus obraca się powoli (da się go obejść). Ciężki karabin w ramieniu (długie serie w stożku przed sobą),
     wyrzutnia rakiet na barku: czerwone kręgi na ziemi pokazują, gdzie spadną 3 rakiety (wybuch obszarowy),
     tupnięcie z odrzutem, gdy gracz podejdzie. Przednie płyty pancerza (30% obrażeń) zasłaniają rdzeń
     (krytyk, zabija); radiator z tyłu to krytyk ×2 dla flankujących; zniszczony sensor = mech prawie ślepy;
     wyrzutnia trafiona podczas ładowania wybucha i rani mecha; bez nogi mech klęka i stoi.
     Łup: moduł co najmniej rzadki (60% szans na drugi), 25–45 złomu, amunicja. Pasek zdrowia na HUD.
   - ✅ Ruch oporu, etap 1: wpływy, przepustki korporacyjne, kryjówki, zbieracz, sieć informatorów.
   - 📝 Do zrobienia: więcej rodzajów zleceń (eskorta, obrona kryjówki),
     poziomy trudności.
   - ✅ **Przed teksturowaniem: bardziej złożone płaskie przestrzenie**, żeby dało się chwilę pograć
     jak w zwykłego FPS-a (jeśli gracz chce):
     - ✅ Pierścienie dachów „średniego poziomu” wokół bazy (koncept A3), wysokości od 18 do 75 m, kilka
       **dużych dachów** scalonych nad zaułkiem. Wysokości sąsiadów zwykle różnią się o 0 albo 6 m.
     - ✅ **Kładki zawsze poziome** (koncepty F1/F3): różnicę do 6 m pokonują **schody** na niższym dachu,
       większą — wejście drzwiami w fasadę wyższego budynku. 5 stylów: kratownica, kryty korytarz
       z szybami, kratownica z wiązką rur, wisząca na pylonach z linami, wysięgnik dźwigu.
     - ✅ **Moduły dachów** (koncept F2): nadbudówka ze schodami na dach, taras, billboard z pomostem,
       chłodnie, anteny satelitarne, szklarnia, rusztowanie, lądowisko. Rezerwacja miejsca (`RoofArea`):
       środek dachu wolny dla zleceń, lądowania kładek wolne. Drabiny tylko jako ozdoba.
     - ✅ Portale drzwi w fasadach z cyjanowym paskiem światła.
     - ✅ **Dachy w kształcie L/T/U** (koncept F6): wycięcia w koronie to tarasy 3–6 m niżej ze schodami
       z korony; **ścięte narożniki** brył na całej wysokości (także we wnętrzach).
     - ✅ **Attyki** (murki 1 m) na krawędziach dachów z przerwami na kładki: zasłona i krawędź do wejścia.
     - ✅ **Zasłony na dachach** w narożnikach: zbiorniki na wodę na nóżkach, klimatyzatory, wyjścia z klatek
       schodowych, rury, skrzynie, anteny. Wystające dwuteowniki nad ulicę, zwisające kable, 2 dźwigi
       z wiszącą platformą (punkty zaczepienia).
     - ✅ **Wnętrza:** przy dużej różnicy wysokości kładka z niższego dachu wchodzi drzwiami do wyższego
       budynku; niższe **przybudówki** przyklejone do wysokich brył mają drzwi z dachu do środka.
       W środku **pomieszczenia** (okna, rdzeń do obejścia, zasłony w kątach) albo **tunele na wylot**
       (skrzynie przy ścianach) z wyjściem na kolejną kładkę, dach sąsiada albo balkon. Kilka pomieszczeń
       z balkonami w wysokich budynkach (wejście z linki). Mostki w połowie wysokości łączą drzwi z drzwiami.
     - ✅ **Węzły (wieże ze skrzydłami):** w pierścieniach wokół bazy część budynków to wysoka wieża
       z 2–4 niższymi skrzydłami na różnych wysokościach i piętrami na skrzydłach. Warstwy łączą schody,
       z dachów skrzydeł drzwi prowadzą do wieży (tunel na wylot do kładki albo balkonu), kładki z różnych
       skrzydeł do sąsiadów — każdy węzeł to mini‑poziom FPS z kilkoma piętrami walki.
     - ✅ **Strażnicy korzystają z dachów:** patrolują po sieci punktów (kładki, schody między poziomami),
       w walce biegną do osłony od strony gracza, kucają za attyką/skrzyniami i wstają do serii, zza wyższych
       przeszkód wychylają się w bok. Wokół bazy strefa bez wrogów (~55 m i dach przed bramą).
     - ✅ **Strażnicy we wnętrzach wież:** sieć obejmuje pomieszczenia i tunele (łącza przez drzwi
       i kładki do drzwi). Część strażników pilnuje swojego pomieszczenia, kuca pod oknami i strzela
       na zewnątrz; w walce może wyjść drzwiami, a strażnicy z dachów potrafią wejść do środka.
   - ✅ **Teksturowanie i światło** (koncepty A1/A3/F4/G1/G2): fasady trzech rodzajów (biurowiec, blok,
     szklana wieża korporacji) z oknami świecącymi nocą, beton z zaciekami, wnętrza i tunele z okładzinami,
     **baza oporu** w betonie z wystrojem (kontener handlarza, warsztat z podnośnikiem, tablica zleceń,
     graffiti ruchu oporu, banery, zasłony w oknach, linie na podłodze, ciepłe lampy), na dachach zacieki,
     graffiti i oznaczenia lądowisk kładek. Złota godzina: chłodne cienie, mgła z perspektywą powietrzną.
   - ✅ **Klimat miasta** (A1/A3/A5): na PC mgła wolumetryczna ze smugami słońca i kłębami nisko nad
     ulicami; cyjanowe neony i emblematy na wieżach korporacji; kable, rury i girlandy żarówek między
     budynkami; **dno miasta** jak w A5: budy z blachy (część piętrowych), stragany z plandekami, beczki
     z ogniem, graffiti i ciepłe światła przy ścianach. Napis bazy na plandece nad bramą.
   - ✅ **Kwartały i ulice** (jak mapa na tablicy zleceń, I6f): jezdnie biegną tylko między kwartałami
     2–3 × 2–3 budynków — szerokie aleje (podwójna żółta linia, 4 pasy) i węższe ulice, czasem ślepe uliczki
     i skrzyżowania w kształcie T. W kwartale budynki stoją ciasno: wąskie zaułki (4–6 m) i podwórka
     (9–12 m) z budami, straganami i ogniem, zawsze z przejściem. Jezdnie z oznakowaniem (pasy, zebry, linie
     zatrzymania), chodniki z krawężnikiem 10 cm (wchodzi się bez skoku), latarnie, studzienki i kratki.
5. **Vertical slice:** jedna dzielnica w docelowym stylu, 3–4 typy wrogów, misje i zlecenia w świecie,
   pierwsze poziomy 4 ścieżek.
6. **Rozbudowa:** więcej dzielnic, ruch oporu, kontrola terenu, żywe miasto, potem pojazdy.

## 13. Otwarte pytania ❓

- Jak duże miasto na start i czy streamowane w kawałkach?
- Pozostałe bronie białe poza kataną i ostrzami energetycznymi?
