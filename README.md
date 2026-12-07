# Viking Run – fase 1 (greybox)

Spesifikasjon: https://claude.ai/artifact/GrKyANBh9DBeg7BXB4GK8k

Styring: A/D eller piler = fil, W/Space/Opp = hopp, S/Ned = skli, R = restart, F1 = debug. Sveip på mobil.
Tall justeres i `config/game_tuning.tres`.
Test: `godot --headless --path . -s res://tests/smoke_test.gd`

## Ferdig
Smal bro, ramper, hevet delt vei, sammenslåing (kan tvinges fra F1-panelet). Rette strekk og svinger (45°) med pooling og floating origin, 3 filer, hopp/skli/filbytte med inputbuffer,
barrel, hekk, tau, kasser, mynter, to-treffs-regelen med troll, HUD, restart, enkel debugpanel.

Vogn (løp opp rampen og over taket, eller bytt fil) og rullende tønne (ruller mot deg, pipelyd 1,5 s før). Tønner og vogner kommer ofte ut av sidegater på vanlig vei (ikke bro, gaffel, splitt eller innsnevring) og står i filen sin 1,2 s før du kommer. Store hindre (kasser) rett forfra = krasj; små = trollet. Veivalg (gaffel): så lenge det er én vei, avgjør filen grenen (midtfilen går til siden du sist kom fra). Når veiene begynner å skilles, er gaffelen seks filer side om side: hvert trykk flytter én fil, og fra den indre filen går du over til nærmeste fil på den andre grenen, helt til veiene slipper hverandre. Veien du ikke tar, svinger av til siden, og etter gaffelen kommer en rett strekning. Én gren har mynter og flere hindre.

Hindrene kommer fra håndlagde mønstre i `config/chunk_layouts/*.tres` (3–6 per banetype, vanskelighet 1–5, se forklaringen øverst i `scripts/track/chunk_layout.gd`). Fart: starter på 10 m/s og øker jevnt, raskt i starten og så flatere mot 28 m/s (ca. 15 m/s etter 1 min, 21 etter 3, 24 etter 5, 26 etter 8; `speed_curve_time` = 200 s). DifficultyDirector velger mønster: 0–30 s lett, deretter lese (≤2) → press (opp til maks) → pause (mynter og enkle hopp-/skli-hindre). Maks vanskelighet følger farten: +1 for hver femtedel av veien fra startfart til toppfart (`difficulty_speed_step` = 0,2), så 2 etter 1 min, 3 etter 2–3 min, 4 etter 4–5 min og 5 fra ca. 6 min.

Innganger til 2D-plattformbaner: første etter ca. 1 min, så hvert 1,5.–2,5. min. Hver inngang leder til banen du er kommet til; den neste åpner seg først når du har klart den (lagres mellom løp). En ytterfil svinger av som en egen vei (skilt med banens navn der den tar av, mynter langs den, hus rundt inngangen). Inngangen passer til banen: et langhus med åpen dør, en gravhaug med steinportal eller to runesteiner med en lysende portal. Vil du dit, må du være i den filen før veiene skilles. Gjennom inngangen er det ingen svart overgang og ikke noe klipp: du løper videre mens kameraet svinger rundt fra bak deg til siden, veien løser seg opp og banen kommer fram der du er, og spillet blir en klassisk 2D-plattformer (modellene er 3D, satt opp i lag som 2D). Her styrer du selv: gå, hopp (hold for høyere hopp), klatre i stiger og tau, dytt kasser, trekk i spaker som åpner porter, slåss mot fiender, unngå pigger, og finn tre runer per bane. Fem fiender, hver med sin oppførsel (bygd etter referansebildene i `docs/references`): gråulven patruljerer, ser deg, krøker seg sammen et øyeblikk og bykser mot deg; vetten er liten og hopper rampete rundt, mot deg når du er nær; den rivaliserende vikingen går mot deg bak skjoldet (øksa preller av forfra), løfter øksa og hugger, og er åpen mens han hugger og like etter (to treff); draugen sjangler sakte, faller sammen til en beinhaug når den er slått (to treff) og reiser seg igjen etter 4 s. Vølven (seersken) holder avstand: krystallen på staven lyser opp, så sender hun en langsom runebolt mot deg (øksa kan knuse den), og kommer du for nær, blinker hun unna (to treff). Hopp på dem eller bruk øksa (kort sving før hugget treffer, og en kort pause mellom hugg). Blir du truffet, slenges du bakover og mister styringen et kort øyeblikk. Tre hjerter, ett til per 9 runer du har funnet (høyst fem), og hjerter å plukke opp i banene. Fall i stup koster ett hjerte og setter deg tilbake til siste flagg. Mister du alle, blir du kastet ut på hovedveien igjen med trollet rett bak deg (var det der allerede, tar det deg). Klokka står stille mens du er i en bane, så farten øker ikke av at du utforsker. Første gang vises et hint om styringen. Ved utgangen svinger kameraet tilbake bak deg mens banen løser seg opp og veien kommer fram igjen, og du er tilbake på hovedveien i midtfilen i 60 % fart opp til full over 3 s. Mynter du finner, telles med. Ved utgangen: 25 mynter per rune, 100 ekstra for alle tre, og 200 m til resultatet; en oppsummering viser hvor mange runer som ble liggende igjen. Runer samles opp på tvers av løp og vises på startmenyen. Tre baner (110–120 ruter lange) som går på rundgang, hver med to valgfrie runer på sidespor (bak en kasse, opp et tau, ned gjennom en planke) og spaken et annet sted enn porten den åpner: Langhuset (to etasjer, bjelker, skjold, ildsteder, høyloft), Takene (hopp fra tak til tak i solnedgang, tau over gata, spaken oppe på en pipe) og Fjordstien (klipper, hengebroer og tau over fjorden, et hulrom under en bro, med furuer og fjell bak). Banene er tegnet som tekst i `scripts/platformer/levels.gd`. Styring på telefon: styrespak til venstre (gå, klatre, ned gjennom planker med ned + hopp), hopp, øks og skjold til høyre. Knappene holder seg innenfor skjermens trygge område. På PC: piltaster/WASD, mellomrom og E. Innstillinger i `game_tuning.tres` (pf_*).

Lyd: egne lyder for hopp, skli, mynt, skattemynt, treff, trollet, krasj, port, nedtelling og knapper, og to melodier som går i loop (en nordisk melodi med tromme til løpet, en lysere med lutt og fløyte i 2D-banene, som glir over i hverandre). Alt lages av `tools/make_audio.py` (Python + numpy) til `audio/*.wav`. Lyd og musikk har hver sin glidebryter i innstillingene.

Spillet kan holdes både liggende og stående. Det er ett kamera: snur du telefonen, glir det over til den nye posisjonen og synsvinkelen på 0,8 s. Stående har kameraet smal synsvinkel (40°), står 3,4 m over og 9,2 m bak spilleren, sikter 14,2 m fram og følger spilleren helt sideveis. Når den hevede ruta går i midtfilen, er ytterfilene adskilt, så der står bare hindre du kan hoppe over, skli under eller klatre på.

Menyer og grensesnitt: spillet åpner på en startmeny (tittel, rekord, mynter og runer totalt, «Spill», «Oppgraderinger» og «Innstillinger»). Oppgraderinger kjøpes med mynter: startskjold (4/8/12 s skjold i starten av hvert løp; 300, 900, 2000 mynter) og billigere fortsett (25 %/50 %; 500, 1500 mynter). Under løpet står meter og mynter oppe til venstre og pauseknappen oppe til høyre (også Esc/P og tilbake-knappen på Android). Spillet pauser seg selv når du går ut av appen. Pausemenyen har «Fortsett» (med 3-2-1 før det går igjen), «Innstillinger» og «Til menyen». Sveip virker med hvilken som helst finger. Et sveip som svinger (til siden, så opp) teller igjen, men aldri to ganger langs samme akse: ett langt sveip til siden er én fil, og det lille draget tilbake på slutten teller ikke. Hver ny berøring teller på nytt, så raske sveip etter hverandre bytter fil hver gang. Når løpet er over, vises meter, mynter og rekord, med «Fortsett», «Spill igjen» (rett inn i et nytt løp) og «Menyen». Fortsett etter fall: koster 100 mynter første gang og dobles for hver gang i samme løp (100, 200, 400 …; et løp gir rundt 100 mynter i minuttet). Du fortsetter der du ble tatt: trollet faller tilbake, det telles ned 3-2-1, og i 3 s blinker du og kan ikke treffes eller falle. Har du for få mynter, er knappen grå og viser hvor mange du har. Pris, økning, skjold og nedtelling står i `game_tuning.tres` (continue_*). Innstillinger: lydstyrke for effekter og for musikk, hvor langt du må sveipe, vibrasjon når du blir truffet, vis FPS og tilbakestill kamera. Innstillinger, rekord og mynter totalt lagres på enheten (`user://settings.cfg`).

Debugpanel (F1 / tre fingre): FPS, draw calls, udødelig, lås fart, tving banetype/hinder/vanskelighet, «Port nå», frø-felt (samme frø = samme bane). Valgene beholdes ved restart. «Kamera stående» (åpnes i panelet) har glidebrytere for synsvinkel, høyde, avstand bak, hvor langt fram kameraet sikter, hvor mye bildet forskyves ned og hvor mye det følger sideveis. Spillet står stille mens seksjonen er åpen, og kameraet kan også stilles etter krasj. Verdiene lagres på enheten (`user://camera.cfg`) til du trykker «Tilbakestill kamera»; standardverdiene står i `game_tuning.tres` (portrait_*).

Variasjon: kolonnene i hvert mønster stokkes hver gang, så hindrene havner i alle filer. Tønner og vogner fra sidegater kan rulle over flere filer før de stopper. Vogn med vegg (mørke planker foran) kan ikke klatres; rett forfra = krasj. Forhøyningen i delt vei kan ligge i hvilken som helst fil. Ny banetype «gap»: en ytterfil skiller seg ut fra veien (1,5–6 m ut, flatt eller hevet 1–3 m på stolper, varierende lengde), har 2–3 hull (kortere ved lav fart) og flere og tettere hopp-/skli-hindre enn hovedveien, og kobler seg inn igjen. Belønningen: mynter hele veien (buer over hull og hopp) og en stor skattemynt verdt 10 før sporet går inn igjen. Sidesporet heves først når det har skilt seg helt ut, og er nede igjen før det svinger inn; over mellomrommet kan du ikke styre (du blir stående). Kanter under 1 m trår du opp på sidelengs; høyere kanter stopper deg uten treff, bare siden av en vogn er et treff. Etter et støt i siden sjangler du i 1,5 s (`stagger_time`), og filbytter går saktere imens. Vogner fra sidegater står sidelengs i én fil, uten rampe; rett forfra = krasj.

Fylde: før og gjennom sammenslåing kommer hopp-/skli-hindre i midtfilen, svinger er tomme bare 0,5 s i starten, og etter en port er det 2,5 s tom vei. Under 5 % av løpet har ingenting de neste 2 sekundene (før: 16 %). Trollet følger filbytter på en myk fjær: det henger etter, svinger litt forbi og lener seg. Ytelse: bokser med varierende størrelse (hus, stolper, ramper, veistriper) deler én mesh, mynter gjenbrukes, og innholdet i nye bitene legges inn 12 noder per tick.

Grafikk (første steg mot referansebildene, plan i `docs/art_pipeline.md`): tegneserieskygge (hard overgang mellom lys og skygge, ingen glans, kantlys), himmel fra fersken til lyseblått, lav varm sol, kjølig fiolett omgivelseslys, dis langt borte og fargejustering mot gyllen tone. Rundt løpet ligger en fjord langt nede med klipper og furuer, blå fjell og snøtopper i horisonten. Banen er bygd av modellerte deler fra `tools/blender/make_track.py` (`models/track`, plassert av `scripts/track/track_art.gd` som MultiMesh): tykke planker på tvers med slitte kanter og glipper mellom filene, bjelker under, bukker av krysstavet tømmer ned mot fjorden, rekkverk med stolper og tau på åpne kanter, smale bukkebroer under sidesporet, og klipper med torvtakhus, furuer og steiner langs veien og ved landsbyene. Sola kaster skygge. Hindrene er laget i Blender (`tools/blender/make_props.py`, kjøres med `blender -b --python tools/blender/make_props.py`): tønne, stokk, gjerde, banner mellom to stolper å skli under, kassestabel med tønne, høyvogn med plankerampe, vogn med plankevegg og høyvogn på tvers. De har nøyaktig samme mål som før og en mørk kontur. Hver del av modellen beholder plassen sin fra Blender, så hindrene står midt i filen med bunnen på plankene. På ramper følger de helningen, og på broer kommer ingen hindre der dekket blir bredere i endene. Modellene ligger i `models/props`, plankene i `textures/road_planks.png`. Vikingen er bygd av deler: rene bilder laget med Qwen Image Edit fra konseptet (`tools/comfy/qwen_edit.py`, `art/source/viking_*.png`), kroppen og øksa gjort til 3D med Pixal3D, og så satt sammen i Blender (`tools/blender/viking_build.py`): 11 400 trekanter, ett 2048-atlas, plisset kappe og skjold med ravnen malt på. Rigg med 36 bein (hode og hjelm stive, skjegg, kappe med ni bein, skjold og øks) og animasjoner i 30 fps fra `viking_rig.py` og `viking_anim.py`: løp, gå, stå, hopp, skli, klatre, hugg og treff. I 2D-banene går, klatrer, hugger og rykker han til når han blir truffet. Egen tegneserieskygge med varmt kantlys og tynn kontur (`Props.dress_hero`). Kantutjevning (MSAA 2×) er på. Trollet er laget fra konseptbildet med Pixal3D og ryddet med `tools/blender/prep_character.py` (2,6 m, 9000 trekanter, enkel rigg vektet etter avstand, løpeanimasjon), og løper etter deg. Malen fra ComfyUI ligger i `tools/comfy`, gjort om til API-format med `ui_to_api.py`.

Miljøer og stemning (v0.16.0, stilfasit i `docs/art_style.md`): løpet går gjennom strekk på 200–360 m med ulike miljøer, valgt fra frøet (samme frø = samme rekkefølge). Det er fire miljøer: høy trebro over juv (tårn, portaler, heisekraner), brygge over fjorden på påler (galger og runebannere på stolper), sti langs fjorden og skog med lysstråler. På stien skifter underlaget mykt mellom grus, gjørme med pytter og mosegrodde heller. Spillet er det samme i alle miljøene. På bakken blir smal bro til en plankebro over en bekk, sidesporet til en plankegang på påler, innsnevringen til steinblokker, og gaffelen til to stier der den du ikke tar, ender i et steinras. Hvert miljø har egne farger, tåke, himmel og lys (`scripts/track/environments.gd`), og de glir over i hverandre over 70 m. Bakgrunnen er malt (`textures/env`, laget lokalt med Qwen fra referansene): blågrå fjell og skog i 360°, med tre lag tåke over mørkt, blågrønt vann som speiler. Omgivelsene er kalde, banen varm. Terreng og pynt lages i `scripts/track/ground_art.gd`, modellene med `tools/blender/make_env.py`, teksturene med `tools/make_env_textures.py`. I debugpanelet kan du tvinge fram et miljø. Hindrene er laget på nytt i mørkt, slitt treverk med jernbånd og mose, med runebanner og piggstokk. De deler én malt tekstur (`textures/props_atlas.png`) og har halvparten så mange trekanter som før. Plankene varierer i bredde, lengde, farge og vinkel, noen er todelt, og spikerhodene synes.

Nytt i v0.17.0:
- **Skogen:** malte furuer i flere størrelser. En smal, svingete sti går gjennom skogen. Langs banen står bregner, tuer, potter, trillebårer, ildfat og våpenstativ, og dyr lever i omgivelsene (`scripts/track/fauna.gd`).
- **Runer:** i løpet samler du gylne runekort i stedet for mynter. De telles fortsatt som mynter.
- **2D-styring på telefon:**
  - En flytende styrespak på venstre halvdel gir gå, klatre og ned.
  - Hopp, øks og skjold ligger til høyre. På PC er skjoldet L eller Shift.
- **Skjoldet:** når du holder det oppe, flyttes det fram foran brystet, og du går saktere.
  - Det stopper vikingens hugg, ulvens byks forfra og vølvens runebolter.
  - Fienden dyttes tilbake.
  - Du kan ikke hugge mens skjoldet er oppe.
- **Skilt:** skiltene ved langhus og andre innganger er treskilt med kant og pil, og teksten står på selve brettet.
- **Tønner og vogner fra sidegater** ruller inn i farten og bremser jevnt ned over 2,5 m. De stopper ikke lenger brått.
- **Ny bane etter sporvalg:** banen tones mykt inn med en oppløsning (0,45 s) i stedet for å dukke opp på én gang.
- **Mindre hakking:** arbeidet med å bygge nye banebiter fordeles på flere bilder med en fast tidsramme per bilde. Det verste bildet på PC gikk fra 21,8 til 4,0 ms.

Nytt i v0.18.0:
- **Malte 2D-baner** (referanser `docs/references/25d_*.jpg`):
  - Banene er malte lag i stedet for flate bokser: forgrunn, spilleplan, utklipp, lys og malt bakgrunn med dis.
  - Fakkel- og bållys er bakt inn i et lyskart.
  - Spilleplanet har blekkstreker langs kantene og kontaktskygge under figurene.
  - Forgrunnen viskes bort der den ville dekket noe du kan stå på.
  - Laget med `tools/comfy/pf_paint.py` og `tools/make_pf_textures.py`. Koden er i `scripts/platformer/pf_batch.gd` og `platform_art.gd`.
- **To nye baner:** Gravhaugen (stein, fakler, runesteiner) og Langskipene (dekk, seil og skjold på ripa). Det er nå fem 2D-baner.
- **Nye menyer** i treskilt-stil med jernbånd, runer, tauknapper med bronsemedaljonger og egen utskåret skrift (`tools/make_ui_font.py`). Bak menyene ligger et langhus, eller spillet uskarpt.
  - Pausemenyen har Fortsett, Kontroller, Innstillinger og Til hovedmeny.
  - Kontroller er en ny side som viser styringen i løpet og i 2D.
- **Grafikk: Lav / Middels / Høy** i innstillingene (`scripts/game/graphics.gd`):
  - Lav slår av kantutjevning, skygger og glød, tegner i 75 % oppløsning og har mindre pynt og færre dyr.
  - Middels er som før.
  - Høy har 4× kantutjevning og lengre, mykere skygger.
- **Kapittelvalg:** Spill åpner et kart.
  - Fjordlandet er alltid åpent.
  - Den mørke skogen åpnes første gang du når skogen i et løp.
  - Tåkeheim, Jutehavet og Valhalls port kommer senere.
  - Løpet starter i valgt kapittel og fortsetter så som vanlig.
- **Testene** skriver ikke lenger til den ekte lagringsfilen.

Nytt i v0.19.0:
- **2D-banene, runde 2:**
  - Hver bane er klippet ut av ett stort malt bilde (`tools/make_pf_levels.py`), med ujevne kanter, blekkstrek og gress som henger over.
  - Takene og Fjordstien har husvegger med dører og vinduer, klipper med fossefall og taubroer. Gravhaugen har malt mur med runebånd. Langskipene har malt sjø.
  - Hus og trær står på terrasser, og hyller står på stolper, så ingenting svever lenger.
- **Sømløs overgang:**
  - 2D-banen bygges litt om gangen mens du løper mot porten, og legges der porten står.
  - Kameraet svinger i én bevegelse fra løpet til siden og tilbake.
  - Veien og banen løses opp i hverandre, og himmel og lys glir over. Ingen svart skjerm.
- **Fiender og kamp:**
  - Vetten, vikingen, draugen, vølven og ulven er riggede 3D-modeller med nye animasjoner (`tools/blender/enemy_anim.py`).
  - Hver fiende har flere angrep med forvarsel og åpninger. Bare én angriper deg om gangen.
  - Hver fiende har sin egen død.
  - Øksa har en kombo på tre slag. Skjoldet kan parere hvis du løfter det akkurat i tide.
  - Treff gir et lite frys, risting og partikler (`scripts/platformer/pf_combat.gd`, `combat_fx.gd`).
- **Løpet:**
  - Overgangene mellom grus, gjørme og heller er ujevne og myke. Gjørma er mørk og våt, og gresstuer står langs stien.
  - Fjellveggen er en varm gråbrun klippe i to trinn, med nye steiner, busker og gressflekker.
  - Hullene i klippene ved trebroen er tettet.
- **Musikk** (ACE-Step, `tools/comfy/make_music.py`):
  - egen menymusikk, ny løpsmusikk
  - en mystisk låt i Gravhaugen og en episk låt i de andre 2D-banene
- **Lyd:** 25 lydeffekter fra Stable Audio Open (`tools/comfy/make_sfx.py`), blant annet øks (fire varianter som byttes på), skjold, fiender, fottrinn og spak.

Nytt i v0.20.0:
- **Nye menyer i stilen «Fjordglass»** (laget med ComfyUI, `tools/comfy/ui_paint.py` og `tools/make_ui_textures.py`):
  - **Startmenyen:** et malt bilde av vikingen på brygga, en stor gul SPILL-knapp som glinser, brikker for rekord, mynter og runer, og fliser for Oppgraderinger, Kontroller og Innstillinger.
  - **Resten av menyene:** kapittelkartet fyller hele skjermen. Pause, innstillinger, oppgraderinger, kontroller og «slutt på løpet» har mørke glasspaneler.
  - **HUD:** glassbrikker med ikoner.
  - **Skrift:** Nunito (OFL, `fonts/`).
  - Spillverdenen tegnes ikke bak startmenyen.
- **App-ikon:** vikinghodet på fjordblå bakgrunn, med adaptive lag for Android (`tools/make_app_icon.py`).
- **Oppstartskjerm:** et malt fjordbilde med logoen, som glir over i startmenyen.

Nytt i v0.21.0:
- **Torvtak med tekstur:** husene har gress og mose på taket i stedet for flat grønnfarge, mørkere ved takskjegget og lysere mot mønet.
- **Mykere kryss:** der stien deler seg, glir teksturen jevnt over, og gresset vokser gradvis inn mellom stiene. Ingen harde trekanter lenger.
- **Dis og himmel:** den malte horisonten går mykt over i himmelen, uten synlig kant.
- **Start i løp:** det er vei bak startpunktet, så du ser ikke under banen. Løpet tones inn fra svart.
- **Kortere immunitet:** skjoldet etter å fortsette varer 1,5 s, startskjoldet 2/4/6 s, og blinkingen etter treff i 2D-delene 0,8 s.

Nytt i v0.22.0:
- **Nytt navn: Viking Run**, med ny logo og oppstartskjerm.
- **Innganger og portaler:** nye modeller for gravhauger og langhus (`tools/blender/make_entrances.py`) som står i terrenget og passer med resten av verden.
- **Husene står på bakken:** mosegrodd steinfot med gress nederst i stedet for en grå kant som stikker ut.
- **Lange planker på broene:** plankene går over flere filer og overlapper, uten klare skiller mellom filene.
- **Færre runer:** kortere rekker med større mellomrom.
- **Sidespor:** vikingen vrir kroppen med banen når den svinger ut og inn igjen.
- **2D-delene:** mer dybde og liv i bakgrunnen (parallaks i flere lag), solid hopp og dobbelthopp, klatring i stiger og tau, skyving av kasser, hopp på og skyving av fiender, veggskli, enkle miljøpuzzles, og vikingen kan bøye seg.
- **Nytt troll:** bedre modell og bevegelser. Av og til løper små troll forbi og krasjer i skilt og tønner, og det store trollet snubler også. Støv og grus spruter fra føttene.
- **Støv fra vikingen:** malte støvskyer og grus fra føttene, en større sky ved landing og en stripe når han sklir. På broene er det treflis.

## Oppdatering
Spillet sjekker GitHub ved oppstart (siste release). Finnes det en nyere versjon, dukker knappen «Ny versjon … – oppdater» opp nederst ved start av et løp og når løpet er over. Trykk på den, så lastes den nye versjonen ned inne i spillet (med en grønn fremdriftslinje over knappen), og Androids installasjon åpnes av seg selv: ett trykk på «Installer», så er den lagt over den gamle (data beholdes). Første gang ber Android deg tillate at Viking Run installerer apper. På Windows åpnes nedlastingssiden i stedet. Versjonen som kjører, står nederst til venstre. Ved ny versjon bumpes `config/version` i `project.godot` sammen med `version/code` og `version/name` i `export_presets.cfg`.

## Bygg
Android (APK, debug-signert): `godot --headless --path . --export-debug Android build/VikingRunner.apk`
Windows: `godot --headless --path . --export-release Windows build/VikingRunner.exe`

## Gjenstår
- Fps-test på en mellomklasse Android-telefon
- Bevegelige plattformer i 2D-banene
- Grafikk etter referansebildene (plan i `docs/art_pipeline.md`): de fem fiendene fra ComfyUI, øks i hånden, broer med stolper og rekkverk, hus
