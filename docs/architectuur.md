# Architectuur

| Map | Inhoud |
|---|---|
| `lib/models/` | Vraag, les, scene. Zonder Flutter, want `tool/validate.dart` gebruikt ze ook. Strikt: onbekende velden zijn fouten. |
| `lib/data/content.dart` | Laadt JSON; borden en gegenereerde bordvragen. |
| `lib/state/` | `Progress` (opslag), `AppState` (alle acties), `Session` (ronde), `ExamDraft` (lopend examen), `streak.dart` en `plan.dart` (examenplan en -advies), beide puur. |
| `lib/scene/` | Verkeerstekening: geometrie los van schilderen. |
| `lib/services/` | Praten met Android en iOS via het kanaal `rijles/systeem`: herinnering en startscherm. De andere kant staat in `MainActivity.kt`, `Reminders.kt` en `AppDelegate.swift`. |
| `lib/screens/`, `lib/widgets/` | UI. |

## Afspraken

- Maak vragenrondes en examens vóór `Navigator.push`, nooit in de `builder`: die draait opnieuw bij elke `notifyListeners`.
- Elk veld in `Progress.fromJson` heeft een standaardwaarde. Nieuw veld? Zelfde patroon, plus een test met een oud bestand.
- Elk eerste antwoord wordt direct opgeslagen (`AppState.answer`); km en streak komen pas bij `finishSession`/`finishExam`.
- 2 km per vraag, 1 extra als de vraag aan herhaling toe was.
- `AppState.now` is de enige klok, zodat tests de datum kunnen zetten.
- Vaste termen in de UI: streak, pechhulp, km, dagdoel, Route, Oefenen, Examen, Profiel.
- `Reminder.sync` luistert in `main.dart` mee met elke wijziging; schermen hoeven alleen `reminderMinutes` te zetten en `requestPermission` te vragen.
