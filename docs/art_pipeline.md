# Grafikk-plan (fra Fable-gjennomgangen 2026-12-06)

Mål: gjøre spillet så likt referansebildene i `docs/references/` som mulig.

## Verktøy på maskinen

- **Skjermkort:** RTX 4090 med 24 GB.
- **Blender 5.3:** har Rigify, glTF, Quad Remesher og Blender MCP.
- **ComfyUI 0.45.4** på `127.0.0.1:8188`, med disse modellene installert:
  - Pixal3D og TRELLIS.2: bilde til ferdig teksturert GLB (malen `3d_pixal3d_trellis2_image_to_model.json`).
  - Hunyuan3D 2.0: bare form, ingen tekstur.
  - Qwen Image Edit: rydde konseptbilder, lage visninger fra flere sider.
  - Mangler: `pixal3d_multiview_int8_convrot.safetensors`, for modeller laget fra front-, side- og ryggbilde (omtrent 5–6 GB).
- **Meshy:** finnes som betalingsnoder i ComfyUI. Brukes bare når lokal modell feiler.

## Hvem lager hva

**Prosedyralt med Blender Python**, fordi bitene må passe filbredden og ha eksakte mål:
- Plankebroer, bukker og tau-rekkverk
- Gjerder, kasser, tønner og høyballer
- Torvtakhus, steiner, furuer og gruvevogner

**Bilde til 3D med AI**, så opprydding i Blender:
- Spilleren (vikingen), trollet og de fire fiendene
- Dyrene: hjort, villsvin og ravn

## Budsjett per figur (Android, 60 fps)

| Figur | Trekanter | Tekstur |
|---|---|---|
| Spiller | 6–8k | 1024 |
| Troll | 8–10k | 1024 |
| Fiender | 3–5k | 512 |
| Dyr | 2,5–4k | 512 |
| Rekvisitter | 150–800 | felles atlas |
| Banestykke | 1,5–3k | flislagt tre |

Til sammen under 100k trekanter på skjermen og under 150 tegnekall.

## Utseende i Godot (Mobile-renderer)

- **Toon-shader:**
  - To til tre lysbånd: varmt lys, kjølig fiolett skygge.
  - Kantlys på siden mot sola.
  - Ingen glans.
- **Konturer:**
  - Omvendt skall i mørk brun på figurer og ting du møter i spillet.
  - Bakgrunnen får konturene malt inn i teksturen.
- **Lys og luft:**
  - Lavt, varmt sollys.
  - Kjølig blålilla omgivelseslys.
  - Dybdetåke og høydetåke.
  - Himmel som går fra fersken til lyseblått.
- **Bakgrunn:** Malte lag med fjell og fjord på store flater, med parallakse.
- **Partikler:** tåke, støv, gnister fra runene og glør.
- **Etterbehandling:** Glød og fargejustering mot gyllen tone. Ingen SSAO, SSR eller volumetrisk tåke.

## Status (v0.13.0)

- **Ferdig:**
  - Steg 1–3: utseende, plankevei og hindre fra `tools/blender/make_props.py`.
  - Vikingen og trollet: Pixal3D fra ett frontbilde, omtrent 75 s per modell, og så `tools/blender/prep_character.py`.
- **Erfaring:**
  - Pixal3D med ett bilde holdt; multiview trengtes ikke.
  - Blenders bone heat-vekting feiler på AI-mesher, derfor vektes de etter avstand til beina.
- **Neste:** de fem fiendene på samme måte, øks i hånden, broer med stolper og rekkverk, og hus.

## Rekkefølge for første milepæl

1. Utseende først med dagens former: shader, konturer, himmel, lys, tåke og ett malt lag.
2. Et bro-stykke med Blender-skript, inkludert en variant med knekte planker.
3. Tre rekvisitter: tønne, kassestabel og piggstokk.
4. Rydde konseptbildet av vikingen: front, side og rygg uten tekst, i A-positur.
5. Lage vikingen i ComfyUI: Pixal3D fra flere vinkler mot TRELLIS.2, tre frø hver.
6. Vikingen i Blender: ned til omtrent 7k trekanter, bake teksturen, rigge med Rigify, og lage animasjoner for løp, hopp, skli og stillestående.
7. Trollet på samme måte.
8. Sammenligne skjermbilder med referansene. Det som ikke holder, går til Meshy.

## 2D-seksjonene (2,5D), fra 2026-12-06 (runde 2)

Seksjonene bak portene tegnes som et malt bilde i lag, etter 2,5D-referansene i `docs/references/25d_*.jpg`.

- **Male:** `python tools/comfy/pf_paint.py [navn ...]` maler alt lokalt med ComfyUI/Qwen til `art/generated/pf/`. Alle ledetekstene står i skriptet:
  - `mat_*`: store malerier av klippe, steinmur, husvegger og skipsside som bakken skjæres ut av.
  - `edge_*`: striper langs toppene (torv, torvtak, mosegrodde heller, rekke).
  - `cut_*`: utklipp (hus, graner, klipper med foss, mast, stavn, tauverk, steiner, røtter).
  - `bg_*`: det fjerneste laget.
- **Banens eget maleri:** `python tools/make_pf_levels.py [tema ...]` leser kartene i `scripts/platformer/levels.gd` og maler bakken i hver bane som ett bilde uten fliser, til `textures/pf/lv_<tema>.png` (2048 x 2048, 56 piksler per meter; bare cellene med maling i, pakket side om side) og `scripts/platformer/pf_levels.gd` (hvor hver celle ligger):
  - De faste cellene skjæres ut av `mat_*`-maleriene med ujevn kant og tusjstrek. Gulvlinja flyttes aldri.
  - Torv, mose eller rekke legges langs toppene og henger ut over kanten.
  - Morgenlyset er malt inn: varmt ovenfra til venstre, kjølig og mørkere i dypet.
  - Over takene blir de øverste to radene husvegger med dør og vinduer under torvtak.
  - Bildene lagres som tapsbasert WebP (0,1–0,8 MB per bane) og ligger ukomprimert i minnet (16,7 MB) bare mens banen spilles.
  - Må kjøres på nytt når et kart i `levels.gd` endres.
- **Teksturer:** `python tools/make_pf_textures.py` lager `pf_tiles.png` (flater som gjentas, nå 512 per flis; brukes på topper, sider og i langhuset), `pf_atlas.png` (utklipp og lys), `bg_<sted>.png` og `scripts/platformer/pf_atlas.gd`. Kjør `godot --headless --path . --import` etterpå.
- **I spillet:** `scripts/platformer/pf_batch.gd` samler alt i åtte masker (ett tegnekall per lag): flater, bakgrunn, banens maleri, utklipp bak, lys bak, spilleplan, lys, forgrunn. Lyset fra ild er bakt inn i et lite lyskart per bane. Forgrunnen forsvinner der noen kan stå; stolpene i langhuset blir stående, men viker midt på skjermen. `platform_art.gd` bygger banen per tema: taubroer med hengende planker, rekkverk, runesteiner, steiner og tønner på gulvene, malt sjø rundt skipene, røtter og ras i gravhaugen.
- **Sammenligne:** `godot --path . -s res://tools/pf_shots.gd -- <banenummer> <mappe> [x,x,x]` tar skjermbilder og skriver ut tegnekall og bildetid.

## Fiendene i 2D-seksjonene, fra 2026-12-06

Vetten, vikingen, draugen, volven og ulven er riggede modeller (`models/characters/enemy_<slag>.glb`): 3,6–4,7k trekanter, én 512-tekstur, to tegnekall hver (figur og kontur).

- **Kilder:** `python tools/comfy/enemy_gen.py` rydder konseptbildene med Qwen (figuren forfra i T-positur uten våpen, og øks, skjold, kappe og stav hver for seg) og lager råmodellene med Pixal3D i `art/generated/enemies/`.
- **Bygge:** `sh tools/make_enemies.sh [slag ...] [--sheets mappe]` kjører `tools/blender/enemy_build.py` (vette, viking, draug, volve) og `enemy_wolf.py`, og importerer i Godot. Skriptene lager lavpoly-kopi, baker teksturen inn i ett atlas, tilpasser et enkelt skjelett til modellens egne mål og vekter etter avstand til beina. Øks, skjold, kappe og stav følger bare sine egne bein, så de holder seg stive.
- **Animasjoner:** står som nøkkelpositurer med easing i `tools/blender/enemy_anim.py` (anslag, rask handling, overskyting og ro; hode, våpen, kappe, hale og ører henger litt etter). Beina plasseres med IK, så en fot i bakken glir ikke: hver gangart er laget for én fart (`SPEEDS` i skriptet, speilet i `PlatformEnemy.GAIT`), og byggingen skriver ut hvor mye føttene glir (`slip ...`, under 3 mm per bilde). Skjoldet sitter i venstre hånd (eget bein, som øksa), og ulven har ørebein.
  - Vette: `wait, run, flee, hop, land, pounce_windup, pounce, rest, hurt, stagger, death`.
  - Viking: `idle, walk, chop_windup, chop, chop_rest, jab_windup, jab, jab_rest, bash_windup, bash, bash_rest, block, block_up, block_hit, hurt, stagger, death`.
  - Draug: `idle, walk, run, swing_windup, swing, swing_rest, grab_windup, grab, grab_rest, bones, rise, hurt, stagger, death`.
  - Volve: `idle, walk, charge, cast, charge3, cast3, trap_windup, trap, rest, hurt, stagger, death`.
  - Ulv: `idle, walk, stalk, crouch, lunge, rest, snap_windup, snap, snap_rest, backhop, hurt, stagger, death`.
- **Se på positurene:** `sh tools/enemy_sheet.sh <slag> <ut.png> [anim,anim] [kolonner]` tegner ark rett fra Blender uten å eksportere.
- **Spilleren:** kombinasjonen bruker `attack`, `attack2` og `attack3` i `tools/blender/viking_anim.py` (bygges med `viking_rig.py`).
- **I spillet:** `EnemyArt.build(slag)` laster modellen, gir den toon-shader og kontur (to tegnekall) og snur den litt mot kamera. Shaderen har `flash` (treff og varsel) og `dissolve` (død) som instans-uniformer, så alle av et slag deler ett materiale. `PlatformEnemy` velger animasjon etter tilstand og trekk, og snur figuren gjennom kameraet i stedet for å speilvende brått.
- **Kamper:** reglene står i `scripts/platformer/pf_combat.gd` (øksekombinasjon, skjold og parering, treffstopp, sakte film, bolter og runefeller) og `platform_enemy.gd` (hvert slags trekk). Gnister, fliser, støv, runer og øksespor er to tegnekall i `combat_fx.gd` (én MultiMesh med 192 partikler og én bue).
- **Sammenligne:** `godot --path . --resolution 1280x720 -s res://tools/combat_shots.gd -- <mappe> moves|fight|perf [bane] [bare]` tar opp hvert trekk, dueller mot en enkel bot og måler kostnaden; `python tools/combat_sheet.py <mappe>` lager kontaktark og MP4 (trenger ffmpeg).
