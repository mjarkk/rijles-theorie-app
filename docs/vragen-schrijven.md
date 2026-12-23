# Vragen schrijven

Elk hoofdstuk is één bestand: `assets/content/<hoofdstuk>.json`. Controleren: `mise run validate`
(of `mise exec -- dart run tool/validate.dart <hoofdstuk>`). Het formaat staat in `lib/models/`.

```json
{
  "id": "voorrang",
  "title": "Voorrang en voor laten gaan",
  "subtitle": "Wie mag er eerst?",
  "lessons": [
    {
      "id": "voorrang-1",
      "title": "Rechts gaat voor",
      "tips": [{ "title": "Gelijkwaardig kruispunt", "text": "…", "signs": ["B5"] }],
      "questions": [ … ]
    }
  ]
}
```

- Les-id = `<hoofdstuk>-<nr>`, vraag-id = `<les-id>-<nr>`. Id's nooit hergebruiken: voortgang hangt eraan.
- Vervallen id's komen in `tool/vervallen_ids.txt`. Een les heeft 8-12 vragen.
- `tips`: 2-4 korte uitlegkaarten die vóór de les getoond worden (max. ± 60 woorden per kaart).
  `signs` krijgen vanzelf hun korte naam als bijschrift, dus noem geen bordcodes in de tekst. Een tip mag ook een `scene` hebben.

## Examenvragen

`assets/content/examen_<hoofdstuk>.json` heeft vragen die alleen in het proefexamen komen: `{"questions": [ … ]}`,
met id `examen-<hoofdstuk>-<nr>`. Geen `koppel`. Ze toetsen dezelfde regels als de lessen in een nieuwe situatie.

## Borden en lampjes (`assets/signs/signs.json`)

| veld | betekenis |
|---|---|
| `name` | officiële tekst |
| `short` | korte gewone naam (max. ± 55 tekens), op knoppen en als bijschrift |
| `hint` | één zin: wat doe jij, of het verschil met het bord dat erop lijkt |
| `look` | hoe het eruitziet, zonder de betekenis te verklappen (schermlezer) |
| `category` | groep in de bordentrainer; `Dashboardlampje` voor lampjes |
| `core` | `false` = pas na de belangrijke borden |
| `trainer` | `false` = niet in de bordentrainer |
| `confusedWith` | codes die goede foute antwoorden zijn |
| `avoid` | codes waarvan de betekenis óók klopt, dus nooit als fout antwoord |

## Velden per vraag

Altijd: `id`, `type`, `prompt`, `explanation`. Optioneel: `source` ("RVV art. 15"),
`signs` (bordcodes uit `assets/signs/signs.json`, getoond boven de vraag), `scene` (tekening).

| type | extra velden |
|---|---|
| `keuze` | `options` (2-4), `answer` (index vanaf 0); met `"optionSigns": true` zijn de opties bordcodes |
| `janee` | `answer`: true = ja |
| `meerdere` | `options` (3-5), `answers`: [indexen] |
| `getal` | `answer`, `unit` ("km/u", "m", "%"…) |
| `volgorde` | `items` (2-5) in de JUISTE volgorde; de app schudt ze |
| `hotspot` | `scene` + `answer`: id van de actor die aangetikt moet worden |
| `koppel` | `pairs` (3-5): `{"sign": "B6", "right": "…"}` of `{"left": "…", "right": "…"}` |

## Scenes

Bovenaanzicht, noord boven. Takken: `n`, `o`, `z`, `w`.

```json
{ "type": "kruising", "arms": ["n","o","z","w"],
  "actors": [
    { "id": "jij", "kind": "auto", "from": "z", "to": "n" },
    { "id": "A", "kind": "fiets", "from": "o", "to": "w" } ],
  "signs": [{ "arm": "z", "code": "B6" }],
  "markings": [{ "arm": "z", "kind": "haaientanden" }],
  "lights": [{ "arm": "z", "color": "rood" }],
  "unpaved": ["o"], "cyclePaths": ["n"] }
```

- `from`/`to` zijn de tak waar iemand vandaan komt en heen gaat. Vanuit `z` is rechtsaf `o`, linksaf `w`.
  Vanuit `n`: rechtsaf `w`, linksaf `o`. Vanuit `o`: rechtsaf `n`, linksaf `z`. Vanuit `w`: rechtsaf `z`, linksaf `n`.
  Voor bestuurders uit `z` komt rechts dus van `o`; uit `n` van `w`; uit `o` van `n`; uit `w` van `z`.
- `signs` staan rechts van de tak en gelden voor verkeer dat over die tak nadert.
- `arms` weglaten = alle vier; drie takken = T-splitsing.
- `voetganger`: loopt op de stoep van tak `from` naar tak `to`, standaard aan de rechterkant; `"side": "links"` voor de andere kant.
- `rotonde`: actor heeft `from` (nadert) óf `ring` (rijdt al op de rotonde ter hoogte van die tak), plus `to`.
- `weg`: rechte weg, wij rijden van onder naar boven. `lanes` (1-4) in onze richting, `oncomingLanes` (0-2),
  `line` (tussen onze stroken), `centerLine` (tussen de rijrichtingen): `onderbroken`, `doorgetrokken`, `dubbel`,
  `linksDoorgetrokken`, `rechtsDoorgetrokken`. `shoulder` = vluchtstrook, `cycleLane` = fietsstrook.
  Actors: `lane` (0 = meest links in hun kolom, van onderaf gezien), `pos` (0 onder – 1 boven), `toLane`, `"oncoming": true`.
  Borden bij `weg`: `arm` `z` = rechterberm, `n` = linkerberm.
- `kind`: auto, bestelbus, vrachtwagen, bus, tram, motor, bromfiets, fiets, voetganger, ambulance, politie, tractor.
- Actor-id: max. 3 tekens, verschijnt als label. De leerling is altijd `jij`.

### Extra mogelijkheden

- Actor `"stil": true`: staat stil, geen pijl.
- `lights` met `"arrow"`: `links`, `rechtdoor` of `rechts`; meerdere lichten per tak mogen dan.
- `driveways`: takken die een uitrit zijn. `"erf": true`: verharding zonder lijnen of stoepranden.
- `weg`: `"laneEnds": "links"|"rechts"` (strook houdt verderop op), `"exit": true` (afrit rechts bovenin),
  `"cycleLane"` = fietsstrook met fietssymbolen, `"suggestionLane"` = suggestiestrook zonder symbolen.
- Een actor op de strook die ophoudt heeft `pos` hooguit 0.65. Wie de afrit neemt: `"to": "o"` op de rechterstrook, `pos` hooguit 0.3.
- `exit` gaat niet samen met een fietsstrook of `laneEnds: "rechts"`; een uitrit heeft geen markering of verkeerslicht.
- `"shoulder": true` zonder tegenliggers tekent een middenberm met vangrail: gebruik dat voor autosnelwegen.
- `"play": 0.4`: iedereen rijdt 40% van zijn route en dan staat het beeld stil, met een knop om opnieuw te kijken.
  Voor gevaarherkenning: "Wat gebeurt er zo meteen?" De vraag moet ook zonder beweging te begrijpen zijn.

### Wat de tekening wel en niet kan

- Kruising en rotonde: één rijstrook per richting, geen voorsorteervakken. Max. 4-5 actors, 2 borden en 2 brede voertuigen per tak.
- `voetganger` met `from` gelijk aan `to` steekt alleen die tak over.
- Een verkeerslicht krijgt vanzelf een stopstreep, ook als er haaientanden liggen.
- `ring` gelijk aan `to`: staat vlak voor die afslag.
- `bromfiets` rijdt rechts op de rijbaan; op het fietspad alleen als de tak er een heeft én er een bord `G12a` in de scene staat.
- `weg`: inhalen over de middenstreep is `"to": "w"` op een actor in onze linkerstrook (tegenligger: `"to": "o"`).
  `toLane` blijft binnen de eigen rijrichting.
- `weg`: houd `pos` in dezelfde strook minstens 0,3 uit elkaar (0,45 bij vrachtwagen, bus, tram).
- `weg`: geef bij `oncomingLanes` altijd `centerLine` op.
- `flutter test test/scene_layout_test.dart` controleert dat borden, lichten en voertuigen elkaar niet raken, ook na `play`.
- `weg` met `zebra`: vaste hoogte; een voetganger steekt daar over (`"side": "links"` = van links). `lane` blijft verplicht.

## Stijl

- Nederlands, je-vorm, korte zinnen op CBR-niveau. Eén eenduidig goed antwoord.
- Uitleg zegt *waarom*, ook waarom het verleidelijke foute antwoord niet klopt. Max. ± 45 woorden.
- Zelf geformuleerd; nooit vragen overnemen van CBR, oefensites of lesboeken.
- Getallen en regels alleen met een gecontroleerde bron.

## Afgesproken extra codes

Naast de RVV-borden:

- Dashboardlampjes: `DB-oliedruk`, `DB-koelvloeistof`, `DB-accu`, `DB-remsysteem`, `DB-airbag`, `DB-gordel`,
  `DB-motorstoring`, `DB-abs`, `DB-esp`, `DB-bandenspanning`, `DB-stuurbekrachtiging`, `DB-dimlicht`, `DB-grootlicht`,
  `DB-mistlicht-voor`, `DB-mistachterlicht`, `DB-achterruitverwarming`.
- Boven de rijstrook: `MTX-pijl-groen`, `MTX-kruis-rood`, `MTX-pijl-wit`, `MTX-50`.
- Verkeerslichten: `VL-pijl-links-groen`, `VL-pijl-links-rood`, `VL-rechtsaf-fietsers-vrij`, `VL-voetganger-rood`, `VL-bus`.
- Aanwijzingen (RVV bijlage 2): `AG-1` t/m `AG-8`, in de volgorde van de bijlage.
- Onderborden: `OB-uitgezonderd-fiets`, `OB-alleen-vrachtauto`, `OB-afstand`, `OB-tijden`.
- `E1-ZB`, `E1-ZE` (parkeerverbodszone), `FIETSSTRAAT`, `OMLEIDING`.
