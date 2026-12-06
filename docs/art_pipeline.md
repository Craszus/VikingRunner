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

## 2D-seksjonene (2,5D), fra 2026-12-06

Seksjonene bak portene tegnes som et malt bilde i lag, etter 2,5D-referansene i `docs/references/25d_*.jpg`.

- **Male:** `python tools/comfy/pf_paint.py` maler flater, utklipp og bakgrunner lokalt med ComfyUI/Qwen til `art/generated/pf/`. Alle ledetekstene står i skriptet.
- **Teksturer:** `python tools/make_pf_textures.py` lager `textures/pf/pf_tiles.png` (flater som gjentas, en teksturtabell), `pf_atlas.png` (utklipp og lys), `bg_<sted>.png` (fjerneste lag) og `scripts/platformer/pf_atlas.gd` (hvor hver bit ligger). Kjør `godot --headless --path . --import` etterpå.
- **I spillet:** `scripts/platformer/pf_batch.gd` samler alt i sju masker (ett tegnekall per lag): flater, bakgrunn, utklipp bak, lys bak, spilleplan, lys, forgrunn. Lyset fra ild er bakt inn i et lite lyskart per bane. Forgrunnen forsvinner i shaderen overalt der noen kan stå. `platform_art.gd` bygger banen per tema (`longhouse`, `roofs`, `fjord`, `barrow`, `ship`).
- **Sammenligne:** `godot --path . -s res://tools/pf_shots.gd -- <banenummer> <mappe> [x,x,x]` tar skjermbilder og skriver ut tegnekall og bildetid.
