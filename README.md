# Viking Runner – fase 1 (greybox)

Spesifikasjon: https://claude.ai/artifact/GrKyANBh9DBeg7BXB4GK8k

Styring: A/D eller piler = fil, W/Space/Opp = hopp, S/Ned = skli, R = restart, F1 = debug. Sveip på mobil.
Tall justeres i `config/game_tuning.tres`.
Test: `godot --headless --path . -s res://tests/smoke_test.gd`

## Ferdig
Smal bro, ramper, hevet delt vei, sammenslåing (kan tvinges fra F1-panelet). Rette strekk og svinger (45°) med pooling og floating origin, 3 filer, hopp/skli/filbytte med inputbuffer,
barrel, hekk, tau, kasser, mynter, to-treffs-regelen med troll, HUD, restart, enkel debugpanel.

Vogn (løp opp rampen og over taket, eller bytt fil) og rullende tønne (ruller mot deg, pipelyd 1,5 s før). Tønner og vogner kommer ofte ut av sidegater på vanlig vei (ikke bro, gaffel, splitt eller innsnevring) og står i filen sin 1,2 s før du kommer. Store hindre (kasser) rett forfra = krasj; små = trollet. Veivalg (gaffel): så lenge det er én vei, avgjør filen grenen (midtfilen går til siden du sist kom fra). Når veiene begynner å skilles, er gaffelen seks filer side om side: hvert trykk flytter én fil, og fra den indre filen går du over til nærmeste fil på den andre grenen, helt til veiene slipper hverandre. Veien du ikke tar, svinger av til siden, og etter gaffelen kommer en rett strekning. Én gren har mynter og flere hindre.

Hindrene kommer fra håndlagde mønstre i `config/chunk_layouts/*.tres` (3–6 per banetype, vanskelighet 1–5, se forklaringen øverst i `scripts/track/chunk_layout.gd`). DifficultyDirector velger mønster etter tid: 0–30 s lett, deretter lese (≤2) → press (opp til maks) → pause (mynter og enkle hopp-/skli-hindre); maks øker med 1 hvert minutt opp til 5.

2D-port (cyan) til landsbyen: første etter ca. 3 min, så hvert 3.–5. min. En ytterfil svinger av som en egen vei (skilt «LANDSBY» der den tar av, mynter langs den, hus rundt porten). Vil du dit, må du være i den filen før veiene skilles; ellers fortsetter du på hovedveien. Gjennom porten: kort svart overgang, så er du i landsbyen (2D-rom, 20–40 s, i 85 % fart, 8–14 m/s). Kameraet svinger rundt fra bak spilleren til siden, så du løper mot høyre som i et 2D-spill; modellene er 3D, satt opp i lag som 2D (vei, hus med skrå tak, trær, fjell). Én fil: hopp over tønner, hekker og grøfter med vann, skli under tau. Mynter i rekker og buer. Trollet følger etter også her. Mot slutten svinger kameraet tilbake bak deg, og ved porten ut er du tilbake på hovedveien i midtfilen i 60 % fart opp til full over 3 s. Meterne i landsbyen telles med i resultatet. Innstillinger i `game_tuning.tres` (village_*). Mens du er i landsbyen er banen skjult og står stille.

Lyd: egne lyder for hopp, skli, mynt, skattemynt, treff, trollet, krasj, port, nedtelling og knapper, og to melodier som går i loop (en nordisk melodi med tromme til løpet, en lysere med lutt og fløyte i landsbyen, som glir over i hverandre). Alt lages av `tools/make_audio.py` (Python + numpy) til `audio/*.wav`. Lyd og musikk har hver sin glidebryter i innstillingene.

Spillet kan holdes både liggende og stående. Det er ett kamera: snur du telefonen, glir det over til den nye posisjonen og synsvinkelen på 0,8 s. Stående har kameraet smal synsvinkel (40°), står 3,4 m over og 9,2 m bak spilleren, sikter 14,2 m fram og følger spilleren helt sideveis. Når den hevede ruta går i midtfilen, er ytterfilene adskilt, så der står bare hindre du kan hoppe over, skli under eller klatre på.

Menyer og grensesnitt: spillet åpner på en startmeny (tittel, rekord og mynter totalt, «Spill» og «Innstillinger»). Under løpet står meter og mynter oppe til venstre og pauseknappen oppe til høyre (også Esc/P og tilbake-knappen på Android). Spillet pauser seg selv når du går ut av appen. Pausemenyen har «Fortsett», «Innstillinger» og «Til menyen». Når løpet er over, vises meter, mynter og rekord, med «Fortsett», «Spill igjen» (rett inn i et nytt løp) og «Menyen». Fortsett etter fall: koster 100 mynter første gang og dobles for hver gang i samme løp (100, 200, 400 …; et løp gir rundt 100 mynter i minuttet). Du fortsetter der du ble tatt: trollet faller tilbake, det telles ned 3-2-1, og i 3 s blinker du og kan ikke treffes eller falle. Har du for få mynter, er knappen grå og viser hvor mange du har. Pris, økning, skjold og nedtelling står i `game_tuning.tres` (continue_*). Innstillinger: lydstyrke for effekter og for musikk, hvor langt du må sveipe, vibrasjon når du blir truffet, vis FPS og tilbakestill kamera. Innstillinger, rekord og mynter totalt lagres på enheten (`user://settings.cfg`).

Debugpanel (F1 / tre fingre): FPS, draw calls, udødelig, lås fart, tving banetype/hinder/vanskelighet, «Port nå», frø-felt (samme frø = samme bane). Valgene beholdes ved restart. «Kamera stående» (åpnes i panelet) har glidebrytere for synsvinkel, høyde, avstand bak, hvor langt fram kameraet sikter, hvor mye bildet forskyves ned og hvor mye det følger sideveis. Spillet står stille mens seksjonen er åpen, og kameraet kan også stilles etter krasj. Verdiene lagres på enheten (`user://camera.cfg`) til du trykker «Tilbakestill kamera»; standardverdiene står i `game_tuning.tres` (portrait_*).

Variasjon: kolonnene i hvert mønster stokkes hver gang, så hindrene havner i alle filer. Tønner og vogner fra sidegater kan rulle over flere filer før de stopper. Vogn med vegg (mørke planker foran) kan ikke klatres; rett forfra = krasj. Forhøyningen i delt vei kan ligge i hvilken som helst fil. Ny banetype «gap»: en ytterfil skiller seg ut fra veien (1,5–6 m ut, flatt eller hevet 1–3 m på stolper, varierende lengde), har 2–3 hull (kortere ved lav fart) og flere og tettere hopp-/skli-hindre enn hovedveien, og kobler seg inn igjen. Belønningen: mynter hele veien (buer over hull og hopp) og en stor skattemynt verdt 10 før sporet går inn igjen. Sidesporet heves først når det har skilt seg helt ut, og er nede igjen før det svinger inn; over mellomrommet kan du ikke styre (du blir stående). Kanter under 1 m trår du opp på sidelengs; høyere kanter stopper deg uten treff, bare siden av en vogn er et treff. Etter et støt i siden sjangler du i 1,5 s (`stagger_time`), og filbytter går saktere imens. Vogner fra sidegater står sidelengs i én fil, uten rampe; rett forfra = krasj.

Fylde: før og gjennom sammenslåing kommer hopp-/skli-hindre i midtfilen, svinger er tomme bare 0,5 s i starten, og porter har 1,5 s tom vei på hver side. Under 5 % av løpet har ingenting de neste 2 sekundene (før: 16 %). Trollet følger filbytter på en myk fjær: det henger etter, svinger litt forbi og lener seg. Ytelse: bokser med varierende størrelse (hus, stolper, ramper, veistriper) deler én mesh, mynter gjenbrukes, og innholdet i nye bitene legges inn 12 noder per tick.

## Oppdatering
Spillet sjekker GitHub ved oppstart (siste release). Finnes det en nyere versjon, dukker knappen «Ny versjon … – oppdater» opp nederst ved start av et løp og når løpet er over. Trykk på den, så lastes den nye versjonen ned inne i spillet (med en grønn fremdriftslinje over knappen), og Androids installasjon åpnes av seg selv: ett trykk på «Installer», så er den lagt over den gamle (data beholdes). Første gang ber Android deg tillate at Viking Runner installerer apper. På Windows åpnes nedlastingssiden i stedet. Versjonen som kjører, står nederst til venstre. Ved ny versjon bumpes `config/version` i `project.godot` sammen med `version/code` og `version/name` i `export_presets.cfg`.

## Bygg
Android (APK, debug-signert): `godot --headless --path . --export-debug Android build/VikingRunner.apk`
Windows: `godot --headless --path . --export-release Windows build/VikingRunner.exe`

## Gjenstår
- Fps-test på en mellomklasse Android-telefon
