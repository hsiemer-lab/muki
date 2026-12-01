# MUKI – Recherche & begründete Entscheidungen

Stand: 28.11.2026. Ziel: Jede Annahme in MUKI ist mit Studien begründet oder als Schätzung gekennzeichnet.
Die Evidenz ist an mehreren Stellen dünn oder widersprüchlich. Das steht dann ausdrücklich dabei.

---

## 1. Akzentfarbe

**Befund:** Kein Farbton verbessert nachweislich die sportliche Leistung. Die meisten Studien sind klein, und ihre Ergebnisse hängen von der Aufgabe ab.

- Grün: geringere Stimmungsstörung und niedrigere wahrgenommene Anstrengung beim Training mit grünem Video im Vergleich zu Grau und Rot ([Akers et al. 2012](https://pubmed.ncbi.nlm.nih.gov/22857379/)). In einer Laufband-Studie von 2019 sank in grüner Umgebung die Herzfrequenz beim Gehen, die Anstrengung beim Laufen wurde aber *höher* empfunden ([Frontiers in Psychology 2019](https://www.frontiersin.org/articles/10.3389/fpsyg.2019.00252/full)).
- Rot: kein Leistungsunterschied im Yo-Yo-Test mit farbigen Brillen ([PubMed 30539117](https://pubmed.ncbi.nlm.nih.gov/30539117/)). Rot half eher bei Grobkraft, Blau bei Feinmotorik ([PMC8770271](https://pmc.ncbi.nlm.nih.gov/articles/PMC8770271)).

**Entscheidung:** Grün. Es hat die konsistentesten Befunde für Stimmung und Anstrengung, ist nicht wertend und passt zu „im Plan“.

- Für „über dem Ziel“ nimmt MUKI **Orange statt Rot**. Rot-Grün ist bei Deuteranopie (ca. 8 % der Männer) schlecht unterscheidbar.
- Zustände werden immer auch über Text oder Symbol vermittelt, nie nur über Farbe.
- Kontrast nach WCAG: Hell #0B7F45 auf Weiß 5,1 : 1, Dunkel #3DD68C auf Schwarz 11,2 : 1.

## 2. Verbrauch vom Wearable (Polar)

- Polar-Geräte schätzen den Energieverbrauch nur mäßig genau, und die Genauigkeit hängt von der Aktivität ab. Polar Vantage: nur 59,5 % der Werte lagen innerhalb ± 20 % ([JMIR mHealth 2019](https://mhealth.jmir.org/2019/10/e14534)). Polar Vantage V: Variationskoeffizient 16,5–25,8 % ([PMC10690511](https://pmc.ncbi.nlm.nih.gov/articles/PMC10690511/)). Ein Review fand große Heterogenität zwischen den Studien ([PMC7241625](https://pmc.ncbi.nlm.nih.gov/articles/PMC7241625)).
- **Folge:** Der Korrekturfaktor k (0,75–1,25) aus der Spezifikation ist gut begründet (Phase 3). Bis dahin zeigt MUKI den Polar-Wert als „Schätzung“ an und weist in der Erklärung auf eine typische Abweichung von 10–25 % hin.
- **Phase 1:** Unvollständige Tage (Uhr nicht getragen) verfälschen das Mittel. Deshalb zählt ein Tag nur bei Gesamtverbrauch ≥ 80 % des Formel-Grundumsatzes. Heute wird nie mitgerechnet.

## 3. Energiedichte des Gewichtsverlusts (umgesetzt in Phase 3)

- Die starre 7700-kcal/kg-Regel überschätzt den Gewichtsverlust. In CALERIE lag die Energiedichte der Gewichtsänderung bei ca. 4858 kcal/kg nach 4 Wochen und bei ca. 6569 kcal/kg nach 24 Wochen. Sie hängt vom Körperfett und vom Anteil der Magermasse am Verlust ab ([Hall 2008](https://pubmed.ncbi.nlm.nih.gov/17848938/), [PMC4035446](https://pmc.ncbi.nlm.nih.gov/articles/PMC4035446), [Hall & Chow 2013](https://www.nature.com/articles/ijo2013112.pdf)).
- Fett hat ca. 9440 kcal/kg (39,5 MJ), Magermasse ca. 1816 kcal/kg (7,6 MJ) ([Hall 2008, PMC2376744](https://pmc.ncbi.nlm.nih.gov/articles/PMC2376744)).
- Welcher Anteil einer Gewichtsänderung Magermasse ist, hängt von der vorhandenen Fettmasse ab. Das beschreibt die Forbes-Beziehung mit der Konstante 10,4 kg ([Hall 2007, „Forbes's theory revisited“](https://pubmed.ncbi.nlm.nih.gov/17367567/)). Laut Hall 2008 passt die Faustregel ungefähr bei mehr als 30 kg Fettmasse und überschätzt das nötige Defizit darunter.

**Entscheidung (Phase 3):**

- Anteil Magermasse `p = 10,4 / (10,4 + Fettmasse_kg)`.
- Energiedichte `ρ = p · 1816 + (1 − p) · 9440` kcal/kg. Beispiel: 20 kg Fett → ≈ 6830 kcal/kg, 30 kg → ≈ 7480, 40 kg → ≈ 7870.
- Die Fettmasse stammt aus dem **Körperfett-Trend** der Waage, also aus dem Niveau und nicht aus der Änderung (siehe §7). Ohne Waagen-Körperfett schätzt MUKI sie aus dem BMI nach Deurenberg et al. 1991: `KF % = 1,2 · BMI + 0,23 · Alter − 10,8 · (♂ = 1) − 5,4`.
- Die frühere Idee, ρ aus ΔFettmasse und ΔMagermasse zu berechnen, ist **verworfen**. BIA-Änderungen über 3 Wochen sind kleiner als das Messrauschen.
- Grenzen: Forbes beschreibt Menschen ohne gezieltes Krafttraining. Mit Krafttraining und viel Eiweiß verliert man wahrscheinlich weniger Magermasse, die echte Dichte liegt dann etwas höher. Die Kalibrierung gleicht das zum Teil aus, weil sie mit dem tatsächlichen Gewichtsverlauf arbeitet. In den ersten 1–2 Wochen einer Diät fallen zusätzlich Glykogen und Wasser weg. Deshalb rechnet MUKI erst ab 14 Tagen.

### 3a. Adaptiver TDEE – Umsetzung

- Fenster: die 21 Tage vor heute, mindestens 14 Tage Vorlauf, ≥ 10 vollständig erfasste Tage, ≥ 8 Wiegungen.
- **Gewichtssteigung:** wiederholter Median nach Siegel über die Tagesmessungen statt der Differenz zweier EMA-Werte. Der EMA (α = 0,1) läuft rund 10 Tage hinterher und unterschätzt deshalb am Anfang den Verlust. Der wiederholte Median hat keine Verzögerung und hält bis zu 50 % Ausreißer aus.
- **Zufuhr-Ausreißer:** Tage über 3 × Median gelten als Eingabefehler (z. B. 1000 g statt 100 g). Echte Genuss-Tage zählen ehrlich mit.
- **Korrekturfaktor k** wie in der Spezifikation: 0,75–1,25, höchstens ± 0,02 pro Tag. MUKI rechnet ihn Tag für Tag aus der Historie nach, deshalb braucht es keinen gespeicherten Zustand.
- Ohne Wearable folgt der TDEE dem beobachteten Wert mit höchstens ± 40 kcal pro Tag.
- **Synthetische Tests:** Bei konstantem Defizit liegt ein einzelnes Fenster innerhalb ± 3 %. Mit zwei Waagen-Ausreißern bleibt ein einzelnes Fenster innerhalb ± 5 %, die laufende Kalibrierung über Wochen innerhalb ± 3 %. Ehrlich gesagt: Ein einzelnes 21-Tage-Fenster mit realistischem Rauschen (± 0,4 kg) erreicht ± 3 % nicht immer. Erst die langsame Anpassung von k glättet das.

## 4. Grundumsatz-Formel

- Mifflin-St-Jeor schätzt in der Allgemeinbevölkerung am häufigsten innerhalb ± 10 % ([Frankenfield 2005](https://pubmed.ncbi.nlm.nih.gov/15883556/)). In einer Validierung mit 337 Erwachsenen war sie ohne systematische Abweichung, bei Adipositas aber ungenauer ([PubMed 23631843](https://pubmed.ncbi.nlm.nih.gov/23631843/)).
- Bei Athleten waren in einer Meta-Analyse andere Formeln wie Ten-Haaf genauer ([Sports Med 2023](https://pubmed.ncbi.nlm.nih.gov/37632665/)).
- **Entscheidung:** Mifflin-St-Jeor bleibt der Fallback, aber nur für die ersten Tage ohne Polar-Daten. Der adaptive TDEE in Phase 3 ersetzt ihn ohnehin.

## 5. Eiweiß

- Meta-Regression 2025 (29 Studien, Kraftsportler im Defizit): linearer Dosis-Wirkungs-Zusammenhang zwischen Eiweißzufuhr und Erhalt der Magermasse. Er war am stärksten, wenn die Zufuhr auf die Magermasse bezogen wurde, und bei Interventionen über 4 Wochen ([Refalo, Trexler & Helms 2025](https://openrepository.aut.ac.nz/items/1aa54baf-6885-4739-aba7-df0087c3eae8)). Die Autoren nennen die Ergebnisse selbst explorativ.
- Helms et al. 2014: 2,3–3,1 g/kg Magermasse im Defizit, mehr bei stärkerem Defizit und niedrigem Körperfett ([PubMed 24092765](https://pubmed.ncbi.nlm.nih.gov/24092765/)). Ein RCT von 2016 fand mit 2,4 g/kg mehr Muskelaufbau und Fettabbau als mit 1,2 g/kg ([PubMed 26817506](https://pubmed.ncbi.nlm.nih.gov/26817506/)).
- Nicht alle Studien zeigen einen Effekt, etwa bei Frauen mit 25 % Defizit.
- **Entscheidung (Abweichung von der ursprünglichen Spezifikation):**
  - Im Defizit gilt standardmäßig **2,0 g/kg** Körpergewicht statt 1,8 g/kg, sonst bleibt es bei 1,8 g/kg. Der Bereich wird auf 1,6–2,4 g/kg erweitert.
  - Mit Bezug auf die Magermasse gelten 2,2–3,1 g/kg, Standard 2,6 g/kg.

## 6. Abnehmtempo

- Für den Erhalt der Muskelmasse werden 0,5–1 % Körpergewicht pro Woche empfohlen ([Helms 2014](https://pmc.ncbi.nlm.nih.gov/articles/PMC4033492)). Bei 0,7 %/Woche nahm die Magermasse von Eliteathleten zu, bei 1,4 %/Woche nicht ([Garthe et al.](https://agris.fao.org/search/en/providers/122535/records/65df7eb30f3e94b9e5d93233)). Nach 12 Monaten war der Unterschied allerdings nicht mehr signifikant.
- **Folge:** Die Warnschwelle von 0,75 %/Woche für Rekomposition aus der Spezifikation passt. Der Hinweis dazu steht schon im Onboarding, die Warnung selbst kommt mit dem Körper-Tab.

## 7. Körperfett von der Waage (Bioimpedanz)

- Die Werte schwanken stark mit dem Wasserhaushalt, und die Algorithmen der Hersteller sind nicht offengelegt. Einzelwerte können gegenüber DXA um mehrere Prozentpunkte abweichen ([PMC8122302](https://pmc.ncbi.nlm.nih.gov/articles/PMC8122302/), [Eur J Clin Nutr 2025](https://link.springer.com/10.1038/s41430-025-01664-4)).
- **Folge:** MUKI zeigt beim Körperfett nur den Trend (EMA) als Hauptwert. Pro Tag zählt die früheste Messung, also die standardisierte Morgenmessung. Die Erklärung weist ausdrücklich auf die Schwankungen hin.

## 8. KI-Fotoerkennung

- GPT-4o, Claude 3.5 Sonnet und Gemini 1.5 Pro unterschätzen systematisch, und zwar umso stärker, je größer die Portion ist ([Curr Dev Nutr 2025, PMC12513282](https://www.ncbi.nlm.nih.gov/pmc/articles/PMC12513282/)). Mit Kontextangaben zu Zutaten und Zubereitung wird es deutlich genauer ([Nutrients 2025, PMC12655113](https://www.ncbi.nlm.nih.gov/pmc/articles/PMC12655113/)). Kommerzielle Apps lagen bei Kalorien und Fett um rund ein Drittel zu niedrig ([ScienceDaily 07/2026](https://sciencedaily.com/releases/2026/07/260726015237.htm)).
- **Umgesetzt (Phase 3):**
  1. Optionales Feld für Kontext wie „mit Öl gebraten“ oder „Soße dabei“.
  2. Ab 400 g Hinweis, dass große Portionen oft unterschätzt werden. Unter 60 % Konfidenz wird der Eintrag gelb markiert.
  3. Die Nährwerte kommen bevorzugt aus deinen eigenen Lebensmitteln, dann aus der Basisliste. Die KI-Schätzung ist der letzte Ausweg. Die KI schätzt also vor allem die Mengen.
  4. Passt die Energie grob nicht zu den Makros (Atwater, > 25 %), rechnet MUKI sie aus den Makros neu.
- Offen: aus nachgewogenen Mahlzeiten lernen, eine Referenz im Bild nutzen.

## 9. Was Nutzer an anderen Apps bemängeln

Die Quellen sind überwiegend Vergleichsseiten von Konkurrenten und Bewertungsportale, also nur als Richtung zu lesen.

| App | Häufige Kritik | Wie MUKI es besser machen soll |
|---|---|---|
| MyFitnessPal | Langsame und überladene Oberfläche, Werbung, Barcode hinter Bezahlschranke, Nutzerdatenbank mit vielen fehlerhaften Einträgen ([Vergleich 1](https://calorietrackerlab.com/compare/im-leaving-myfitnesspal-what-should-i-use-2026/), [Vergleich 2](https://humanfuelguide.com/en/articles/tools/why-myfitnesspal-slow-2026)) | Keine Werbung, keine Bezahlschranke. Erfassen in < 2 Min. pro Mahlzeit. **Plausibilitätsprüfung** bei Open-Food-Facts-Daten (Atwater: 4·P + 4·K + 9·F ≈ kcal; Abweichung > 15 % wird markiert). Herkunft jedes Werts sichtbar. |
| Cronometer | Genau, aber klinisch und überladen; keine Spracheingabe, kein Freitext ([Vergleich](https://nutrola.app/en/blog/myfitnesspal-vs-cronometer-vs-macrofactor-2026)) | Ruhige Oberfläche mit wenigen Hauptzahlen, Details erst per Tippen. Freitext und Diktat in Phase 3. |
| MacroFactor | Wenig Kritik; teuer, keine KI-Eingabe | Gleiches Prinzip mit adaptivem TDEE, zusätzlich die Polar-Daten als Startwert und Korrektur, und es ist kostenlos. |
| Strong | Probleme beim Synchronisieren, verlorene Workouts, sich ändernde Gewichte, Supersätze umständlich, Übungen fehlen ([Review](https://dr-muscle.com/strong-app-review-alternative/), [Nutzerbewertungen](https://justuseapp.com/en/app/464254577/strong-workout-tracker-gym-log/reviews)) | Local-first: jeder abgehakte Satz wird **sofort** gespeichert, kein Datenverlust bei App-Abbruch. Eigene Übungen jederzeit möglich. Supersätze per Ziehen bearbeiten (Phase 2). |
| Hevy | Bezahlschranke, fehlende Integrationen ([App Store](https://apple.co/2VvCsFt)) | Apple-Health-Integration in beide Richtungen; Polar-Workouts werden automatisch verknüpft. |
| Allgemein | Kalorienziel springt mit dem Live-Verbrauch; Zahlen nicht nachvollziehbar | Ziel basiert auf dem geglätteten TDEE. Jede Zahl ist antippbar und zeigt „So berechnet“ (umgesetzt ab Phase 1). |

**Empfehlung für spätere Phasen:** Eine Reddit-Recherche (r/MacroFactor, r/loseit, r/Fitness) wäre die beste unabhängige Quelle. In dieser Sitzung habe ich dort nichts direkt gefunden.

## 10. KI auf dem iPhone (Phase 3)

- **Apple Foundation Models** (Apple Intelligence, auf dem Gerät): kostenlos, kein API-Key, kein Internet, nichts verlässt das iPhone. Voraussetzung ist ein iPhone mit Apple Intelligence (ab iPhone 15 Pro), bei dem Apple Intelligence eingeschaltet ist.
- **Text:** ab iOS 26 mit strukturierter Ausgabe (`@Generable`). **Fotos direkt:** erst ab iOS 27, über `Attachment` im Prompt ([Apple-Doku](https://developer.apple.com/documentation/foundationmodels/analyzing-images-with-multimodal-prompting)).
- **Fallback:**
  - iOS 26: Die Bilderkennung (Vision `ClassifyImageRequest`) liefert Begriffe, das Sprachmodell schätzt daraus die Mengen.
  - Ohne Apple Intelligence: Die Bild-Begriffe werden mit der Basisliste und typischen Portionen abgeglichen.
- **Einschränkung:** Das Modell auf dem Gerät ist klein (ca. 3 Mrd. Parameter, 4K Kontext) und rechnet ungenauer als große Cloud-Modelle. Deshalb ist jede KI-Antwort nur ein Vorschlag und wird geprüft (§8).
- **Nährwerttabelle per Foto:** Die Texterkennung (Vision) läuft ohne Apple Intelligence auf jedem iPhone. Ein eigener Leser übernimmt die Spalte „pro 100 g“ (DE/EN) und überspringt „davon …“-Zeilen.

## 11. Lebensmittel finden („Mandarine“ eintippen)

Reihenfolge der Quellen, von verlässlich nach geschätzt:

1. **Eigene Lebensmittel:** schon einmal erfasst oder gescannt.
2. **MUKI-Basisliste:** ca. 90 häufige unverpackte Lebensmittel, Gerichte und 16 Getränke. Richtwerte, gerundet, angelehnt an USDA FoodData Central (gemeinfrei) bzw. typische Angaben auf deutschen Etiketten. Kohlenhydrate stehen ohne Ballaststoffe, wie auf EU-Etiketten. Ein Unit-Test prüft alle Einträge mit Atwater (inkl. 7 kcal/g Alkohol). **Grenze:** Ich habe die Werte nicht einzeln gegen eine amtliche Tabelle (z. B. BLS) geprüft. Der BLS ist lizenzpflichtig. Gerichte wie Döner oder Pizza schwanken stark.
3. **Open Food Facts:** Volltextsuche für Markenprodukte. Sie startet erst beim Abschicken, weil die API nur wenige Suchen pro Minute erlaubt.
4. **KI-Schätzung pro 100 g:** wird als „KI-Schätzung – bitte prüfen“ gekennzeichnet.

## 12. Genuss ohne Zeigefinger – Wochenbudget

- **Flexible statt rigide Kontrolle:** Rigide Kontrolle (Alles-oder-nichts) geht häufiger mit Kontrollverlust und schlechterem Halten des Gewichts einher als flexible ([Westenhoefer, Stunkard & Pudel 1999](https://pubmed.ncbi.nlm.nih.gov/?term=Westenhoefer+1999+flexible+rigid+control), [2013: mehr Verlust und besseres Halten bei flexibler Kontrolle](https://pubmed.ncbi.nlm.nih.gov/23265405/)).
- Ein RCT mit Kraftsportlern fand beim Abnehmen **keinen Unterschied** zwischen flexibler und rigider Diät ([Conlin et al. 2021, JISSN](https://link.springer.com/article/10.1186/s12970-021-00452-2)). Flexibel ist also nicht schlechter fürs Ergebnis und wahrscheinlich leichter durchzuhalten. Mehr verspricht MUKI nicht.
- **Umsetzung:**
  - Woche Mo–So, Budget = 7 × Grund-Tagesziel.
  - Abweichungen vergangener Tage und geplante Genuss-Tage verteilen sich auf die restlichen Tage, höchstens ± 200 kcal pro Tag und nie unter die Mindestzufuhr. Ein „Vorsparen“ durch Hungertage ist also nicht möglich.
  - Was sich nicht ausgleichen lässt, zeigt sich ehrlich im Trend. Die neue Woche beginnt frisch.
- **Ton:**
  - Kein Rot, „Mehr gegönnt“ statt „überschritten“.
  - Erfolge stehen vor den Tipps.
  - Alkohol wird neutral erfasst: realistische Kalorien inkl. Alkohol, keine Kommentare, keine Ermunterung.
  - Sicherheitsgrenzen (Mindestzufuhr, zu schneller Verlust) bleiben, aber als freundlicher Tipp.
- **Getränke-Richtwerte:**
  - Glühwein ≈ 95 kcal/100 ml (ca. 10 % vol. + Zucker)
  - Rotwein ≈ 83
  - Pils ≈ 41
  - Gin Tonic ≈ 69

## 13. Schlaf

- **Dauer:** Für Erwachsene werden ≥ 7 h empfohlen ([Watson et al. 2015, AASM/SRS](https://pubmed.ncbi.nlm.nih.gov/25979105/)), als Bereich 7–9 h, ab 65 Jahren 7–8 h ([Hirshkowitz et al. 2015, NSF](https://pubmed.ncbi.nlm.nih.gov/29073412/)). Bewertung in MUKI: 7 h bis Obergrenze + 1 h = gut, 6–7 h = okay, darunter = ausbaufähig.
- **Effizienz:** geschlafen ÷ im Bett. Ab etwa 85 % gilt das als gut; das ist ein üblicher Praxiswert, kein strenger Grenzwert.
- **Regelmäßigkeit:** Sleep Regularity Index (SRI, Phillips et al. 2017). Er gibt an, wie wahrscheinlich man 24 h später im gleichen Zustand ist (Schlaf oder wach), skaliert auf 0–100. In der UK Biobank (ca. 61.000 Personen) sagte er die Sterblichkeit stärker voraus als die Schlafdauer ([Windred et al. 2024](https://pubmed.ncbi.nlm.nih.gov/37995126/), [PMC10782501](https://pmc.ncbi.nlm.nih.gov/articles/PMC10782501/)). MUKI rechnet in 5-Minuten-Abschnitten über die letzten 7 Nächte, sobald es mindestens 3 aufeinanderfolgende Nächte gibt. Die Stufen (≥ 80 regelmäßig, 70–80 mittel) sind **eigene Orientierungswerte**, keine veröffentlichten Grenzwerte.
- **Phasen** (Tief/Leicht/REM) von Trackern sind Schätzungen aus Bewegung und Puls. MUKI zeigt sie an, bewertet sie aber nicht.
- **Ton:** keine Punktzahl und kein Rot. „Ausbaufähig“ statt „schlecht“. Der Hinweis, dass kurze Nächte oft mehr Hunger machen, ist bewusst vorsichtig formuliert: Schlafmangel geht in Studien mit höherer Energiezufuhr einher, die Größe des Effekts schwankt.
- Mehrere Quellen (z. B. Polar und iPhone) werden zusammengeführt: Überschneidungen zählen nur einmal, Wachphasen werden abgezogen, Mittagsschlaf (10–19 Uhr) zählt nicht zur Nacht.

## 14. Cardio Load (TRIMP)

- Polar beschreibt Cardio Load als Erweiterung des TRIMP-Modells von Banister: `Minuten × HRR × a · e^(b · HRR)` mit HRR = Anteil der Herzfrequenz-Reserve und einer Mindestschwelle von 30 % HRR ([arXiv 2503.14841](https://arxiv.org/pdf/2503.14841)). Die Koeffizienten (♂ 0,64/1,92, ♀ 0,86/1,67) stammen von Banister/Morton (z. B. [GoldenCheetah TRIMP](https://bazaar.launchpad.net/~ubuntu-branches/ubuntu/saucy/goldencheetah/saucy/view/head:/src/TRIMPPoints.cpp)). Welche Koeffizienten Polar intern genau nutzt, ist nicht veröffentlicht. MUKIs Werte sind deshalb **vergleichbar, aber nicht identisch** mit der Polar-App.
- Maximalpuls ohne Messung: Tanaka et al. 2001 (208 − 0,7 × Alter).
- Einordnung „wie dein Schnitt“ gegenüber dem Ø der letzten 7 Tage (75–125 %). Das ist eine eigene, bewusst einfache Orientierung und kein Belastungs- oder Verletzungsmodell.

## 15. Herzgesundheit (Körper-Tab)

Angezeigt wird, was Apple Health liefert. Was dein Gerät nicht misst, nennt die Karte, statt zu raten.

| Wert | Einordnung | Quelle |
|---|---|---|
| Aktive Herzminuten (7 Tage) | WHO: 150–300 Min. moderat oder 75–150 Min. intensiv pro Woche; intensiv zählt doppelt. Moderat = 40–59 % der Herzfrequenz-Reserve, intensiv ≥ 60 % (ACSM). Maximalpuls nach Tanaka. | WHO 2020 |
| Ruhepuls | Normbereich 60–100. Je +10 bpm ≈ +9 % Gesamtsterblichkeit. MUKI: < 65 gut, 65–79 üblich, 80–100 im Blick behalten, > 100 abklären, < 40 im Blick behalten. Die Stufen innerhalb des Normbereichs sind eigene Orientierung. | [Zhang et al. 2016, CMAJ](https://pubmed.ncbi.nlm.nih.gov/26598376/) |
| HRV (SDNN) | Keine allgemeinen Grenzwerte, nur der Vergleich mit dem eigenen Schnitt (7 Tage vs. 8–60 Tage davor, ± 5 % = stabil). | Hillebrand et al. 2013 |
| VO₂max | 1 MET = 3,5 ml/kg/min. Je +1 MET ca. −13 % Gesamtsterblichkeit und −15 % Herz-Kreislauf-Ereignisse. Keine Alters-Perzentilen, weil ich die Tabellen nicht verlässlich prüfen konnte. | Kodama et al. 2009, JAMA |
| Blutdruck | ESC 2024: nicht erhöht < 120/70, erhöht 120–139/70–89, Hypertonie ≥ 140/90. Es zählt der Mittelwert der Heimmessungen der letzten 7 Tage. | [ESC 2024](https://www.escardio.org/news/press/press-releases/New-ESC-Hypertension-Guidelines-recommend-intensified-BP-targets-and-introduce-a-novel-elevated-blood-pressure-category-to-better-identify-people-at-risk-for-heart-attack-and-stroke/) |
| Puls-Erholung (1 Min.) | ≤ 12 bpm Abfall war auffällig (adjustiertes RR 2,0). Uhren messen ohne standardisiertes Auslaufen, deshalb nur „im Blick behalten“. | [Cole et al. 1999, NEJM](https://pubmed.ncbi.nlm.nih.gov/10536127/) |
| SpO₂ | ≥ 95 % normal, 90–94 % leicht niedrig, < 90 % abklären. | klinischer Standard |
| Atemfrequenz | 12–20 pro Minute in Ruhe. | klinischer Standard |
| Unregelmäßiger Rhythmus | Jede Mitteilung → ärztlich abklären. Das ist keine Diagnose. | – |

Formulierungen bleiben ohne Rot und ohne Diagnose. „Ärztlich abklären“ steht nur bei klaren Grenzwerten.

## 16. Sportarten-Pläne

Grundidee: 2 Krafteinheiten pro Woche zusätzlich zum Sport (A und B). Schwere Grundübungen (3–6 Wdh., lange Pausen) bringen Kraft und Ökonomie, Sprünge und Würfe die Schnellkraft, dazu Präventionsübungen mit guter Evidenz.

| Sport | Kernaussage | Quelle |
|---|---|---|
| Fußball | Nordic Hamstring Curls ≈ 50 % weniger Oberschenkelverletzungen. Copenhagen-Adduktion ≈ 41 % weniger Leistenprobleme. FIFA 11+ senkt Verletzungen. | van Dyk et al. 2019 (BJSM) · Harøy et al. 2019 (BJSM) · Sadigursky et al. 2017 |
| Basketball | Plyometrie verbessert Sprung und Sprint. | Ramirez-Campillo et al. 2020 (Meta-Analyse) |
| Golf | Kraft- und Schnellkrafttraining erhöht die Schlägerkopf-Geschwindigkeit. | Ehlert 2020 (systematisches Review) |
| Laufen | Schwere Kraft und Sprünge verbessern die Laufökonomie. | Balsalobre-Fernández et al. 2016 (Meta-Analyse) |
| Radfahren | Schweres Krafttraining verbessert Ökonomie und Leistung. | Rønnestad & Mujika 2014 (Review) |
| Schwimmen | Trockentraining verbessert Start und Sprint. | Crowley et al. 2017 (Review) |
| Ski alpin | Exzentrische Beinkraft, einbeinige Stabilität. | Hydren et al. 2013 (Review) |
| Tennis/Padel, Wandern | Weniger spezifische Studien. Die Auswahl folgt allgemeinen Prinzipien (Rotationskraft, Schultergesundheit, Exzentrik). Das steht auch so in der App. | – |

Die Zitate habe ich aus dem Gedächtnis zusammengestellt und, wo es ging, gegen Abstracts geprüft. Konkrete Prozentangaben stehen nur bei Fußball, wo die Studienlage sehr klar ist.

## 17. Guten Morgen: Signal, Wetter, Schlaf-Einordnung

- **Wecker/Aufstehen:** iOS gibt Apps keinen Zugriff auf Wecker oder Weckzeiten. Das zuverlässigste verfügbare Signal ist das Ende der Nacht, das der Tracker nach Apple Health schreibt. Per `HKObserverQuery` und Background Delivery wird MUKI dabei geweckt. Die Verzögerung hängt von der Synchronisierung des Trackers ab, deshalb gibt es den Fallback „erstes Öffnen am Morgen“.
- **Wetterquelle:** Open-Meteo (open-meteo.com), freie API für nicht-kommerzielle Nutzung, ohne Schlüssel. Genutzt werden die Tageswerte `weather_code` (WMO-Code 4677), Min/Max-Temperatur, maximale Regenwahrscheinlichkeit, Wind und UV-Index. WeatherKit wäre mit einem bezahlten Apple-Entwicklerkonto möglich.
- **Tipps:** UV ≥ 6 gilt bei WHO und BfS als „hoch“, dann ist Sonnenschutz empfohlen. Glättegefahr besteht bei Tiefstwert ≤ 0 °C und Niederschlag. Ab 28 °C kommt der Hinweis aufs Trinken, ab Böen von 40 km/h der Wind-Tipp (Faustwerte, keine Warnungen; amtliche Warnungen kommen vom DWD).
- **Schlaf einer Nacht:** Die Bewertung lehnt sich an die Empfehlung ≥ 7 h an (AASM/SRS, Watson et al. 2015). Die Wochen-Bewertung mit Regelmäßigkeit steht in §13.
- **Datenschutz:** Gesendet wird nur der gerundete Ort. Die Mitteilung enthält Schlaf- und Wetterwerte und ist auf dem Sperrbildschirm sichtbar, deshalb ist sie standardmäßig aus.

## 18. Tipps, Wochenrückblick, Körperfigur, VO₂max-Referenz

- **Tipps:** Jede Aussage stützt sich auf die in `DailyTips.all` genannte Quelle. Beispiele:
  - Eiweißverteilung (Schoenfeld & Aragon 2018)
  - Training mit Reserve (Refalo et al. 2023)
  - Wochenvolumen ≥ 10 Sätze (Schoenfeld et al. 2017)
  - Spaziergang nach dem Essen (Buffey et al. 2022)
  - ca. 7.000 Schritte (Paluch et al. 2022; Ding et al. 2025)
  - Koffein ca. 8 h vor dem Schlaf (Gardiner et al. 2023)
  - Schlafregelmäßigkeit (Windred et al. 2024)
  - Schlafmangel im Defizit (Nedeltcheva et al. 2010)
  - Alkohol und Schlaf (Ebrahim et al. 2013)
  - Gewohnheitsbildung (Lally et al. 2010)
  - Vitamin D im Winter (RKI)

  Formuliert wird als Anregung, nicht als Vorschrift.
- **VO₂max:** Laufband-Referenz mit gemessener VO₂max aus dem FRIEND-Register (Kaminsky LA, Arena R, Myers J. Mayo Clin Proc 2015;90:1515–1523, Tabelle 3). Genutzt werden das 10., 25., 50., 75. und 90. Perzentil je Altersdekade (20–79) und Geschlecht, dazwischen wird linear interpoliert. Uhren-Schätzungen (Apple Watch u. a.) weichen von Labormessungen ab, deshalb ist das Perzentil nur „ungefähr“.
- **HRV:** Die Werte sind stark individuell, und Apple Health liefert SDNN aus Kurzmessungen. Populationsnormen aus 24-h-EKGs sind nicht vergleichbar. Deshalb wird nur gegen den eigenen Bereich verglichen (Plews et al. 2013; Shaffer & Ginsberg 2017).
- **Körperfigur:** Die Darstellung ist schematisch. Die Fettverteilung folgt dem typischen Muster: bei Männern eher abdominal, bei Frauen eher gluteofemoral. Der Bereich reicht von 6–40 % (♂) bzw. 14–48 % (♀) Körperfett. Die Muskulatur folgt dem FFMI (♂ ca. 19 ± 4, ♀ ca. 15 ± 3 kg/m²). Bioimpedanz-Waagen haben eine Unsicherheit von mehreren Prozentpunkten, deshalb zeichnet die Figur den Trendwert, nicht den Tageswert.

## 19. Ausdauer: Energie und Strecke

- **MET-Werte:** Compendium of Physical Activities (Ainsworth et al. 2011, Med Sci Sports Exerc; Update Herrmann et al. 2024, J Sport Health Sci).
  - Gehen 3,2–7,2 km/h: 2,8–7,0 MET
  - Laufen 8–16 km/h: 8,3–16,0 MET
  - Radfahren < 16 bis > 32 km/h: 4,0–15,8 MET
  - Crosstrainer 4,0–6,8 MET, Rudern 4,8–8,5 MET, Ergometer 5,5–8,8 MET, Schwimmen 5,0–9,8 MET, Wandern 5,3–7,8 MET

  Formel: kcal ≈ MET × kg × h, brutto inkl. Ruheumsatz. Für Einzelpersonen ist das eine Schätzung mit ± 20–30 % Fehler, deshalb hat der Tracker-Wert Vorrang.
- **GPS:** Punkte mit horizontaler Genauigkeit > 25 m und Sprünge über der plausiblen Höchstgeschwindigkeit (Laufen 10 m/s, Rad 25 m/s, sonst 6 m/s) werden verworfen. Die Distanz wird per Haversine berechnet. Höhenmeter zählen mit 3-m-Hysterese gegen GPS-Rauschen; die Höhe aus GPS ist ungenauer als die Lage.
- **Doppelzählung vermeiden:** Der Tracker (z. B. Polar Loop 2) misst die Aktivität über den Tag ohnehin. Deshalb schreibt MUKI keine Energie nach Apple Health, nur Workout, Distanz und Route.

## 20. Rezepte, Aufwärmen, Deload

- **Rezepte:** Nährwerte bleiben beim Kochen weitgehend erhalten, das Gewicht ändert sich aber durch Wasser. Deshalb werden die Werte pro 100 g auf das fertige Gewicht bezogen (gängige Praxis, z. B. USDA-Hinweise zu Yield Factors). Ohne Kochgewicht sind die Werte pro 100 g nur eine Näherung, pro Portion bleiben sie richtig.
- **Aufwärmen:** Ansteigende Sätze mit wenigen Wiederholungen vor schweren Sätzen sind gängige Praxis (NSCA Essentials, 4. Aufl.). Wichtig ist, nicht zu ermüden, deshalb sinken die Wiederholungen mit steigendem Gewicht.
- **Deload:** Ein internationaler Delphi-Konsens (Bell et al. 2023, Sports Med Open) beschreibt Deloads meist als geplant alle 4–8 Wochen oder reaktiv bei Stagnation und Ermüdung. Üblich sind 30–50 % weniger Umfang bei ähnlicher Intensität. MUKI schlägt nach 6 Wochen oder bei mehreren stagnierenden Übungen vor, ohne Zwang.

## 21. Cardio Load ohne Schwelle

Auf Wunsch zählt jede Minute über dem Ruhepuls. Banisters ursprüngliches TRIMP kennt keine Schwelle, die Gewichtung e^(b·HRR) macht niedrige Pulse ohnehin klein. Polar und andere Anbieter blenden Alltagspuls teils aus, deshalb können die Werte von deren Apps abweichen.

## 22. Welche Tracker geben Puls an Apple Health weiter?

Stand Dezember 2026, aus Hersteller-Support und Erfahrungsberichten. Hersteller-Apps ändern sich, deshalb steht die Zuordnung zentral in `FitnessTracker.pulseSharing`.

| Tracker | Puls in Apple Health | Quelle |
|---|---|---|
| Apple Watch | durchgehend, dazu Ruhepuls, HRV, VO₂max | Apple |
| Garmin | Tagespuls und Ruhepuls; aus Trainings teils nur Hoch/Tief | the5krunner 2025, Garmin-Forum |
| Withings-Uhr | durchgehend | Withings |
| Polar | **nur aus Trainings** („Continuous heart rate is not synced“) | support.polar.com |
| WHOOP | nur zu Trainings und Schlaf, Ruhepuls ja, HRV nein | WHOOP Community, DC Rainmaker 2022 |
| Oura | teilweise, meist nachts (nicht selbst geprüft) | – |
| Fitbit, Samsung | nicht direkt, nur über Zusatz-Apps | – |

Die Herz-Karte erklärt fehlende Pulswerte je nach Tracker. Bei Polar und WHOOP heißt das: Es liegt am Hersteller, nicht an MUKI oder der Berechtigung. Eine zusätzlich getragene Apple Watch liefert den Verlauf. Nur bei Geräten mit durchgehendem Puls deutet eine Woche ohne Puls auf einen fehlenden Lesezugriff hin.

## 23. Polar AccessLink

Quelle: https://www.polar.com/accesslink-api/ und die Polar-API-Lizenz (Stand 22.08.2025).

- **Durchgehender Puls:** `GET /v3/users/continuous-heart-rate/{date}`, laut Polar „in 5 minute intervals“, nur wenn die Pulsmessung im Gerät an ist. Die Uhrzeit (`sample_time`) ist Ortszeit des Geräts.
- **Nightly Recharge:** `GET /v3/users/nightly-recharge` (letzte 28 Tage), mit Ø Puls, HRV (RMSSD) und Atemfrequenz der Nacht. RMSSD ist nicht mit SDNN aus Apple Health vergleichbar. Deshalb nutzt MUKI Polars HRV nur, wenn Apple Health gar keine HRV hat, und kennzeichnet sie. Als Ruhepuls dient der Ø-Puls der Nacht. Er liegt meist etwas über dem Ruhepuls von Apple.
- **Anmeldung:** OAuth2. Der Schlüsseltausch braucht Client-ID und Secret (HTTP Basic). Der Schlüssel läuft nicht ab und kommt ohne Refresh-Token. Danach muss der Nutzer einmal registriert werden (`POST /v3/users`, 409 = schon registriert).
- **Zusammenführen:** Ein Polar-Wert steht für die folgenden 5 Minuten. Gibt es darin einen Wert aus Apple Health, etwa dichten Trainingspuls, hat Apple Health Vorrang.
- **Lizenz:** Die Nutzung ist kostenlos. Polar muss als Quelle genannt werden, und beim Trennen müssen Zugang und Daten gelöscht werden. Einen konkurrierenden Dienst zu Polar darf man damit nicht bauen.
- **Secret nie in der App:** Ein Cloudflare Worker (`server/polar-worker/`) ist Redirect-URL und übernimmt nur den Schlüsseltausch (`ServicePolarTokenExchanger`). Die Daten laufen weiter direkt von Polar zum iPhone. Die Client-ID ist öffentlich, sie steht in jeder Anmeldeadresse.
