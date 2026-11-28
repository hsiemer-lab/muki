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

## 3. Energiedichte des Gewichtsverlusts – Hinweis für Phase 3

- Die starre 7700-kcal/kg-Regel überschätzt den Gewichtsverlust. In CALERIE lag die Energiedichte der Gewichtsänderung bei ca. 4858 kcal/kg nach 4 Wochen und bei ca. 6569 kcal/kg nach 24 Wochen. Sie hängt vom Körperfett und vom Anteil der Magermasse am Verlust ab ([Hall 2008](https://pubmed.ncbi.nlm.nih.gov/17848938/), [PMC4035446](https://pmc.ncbi.nlm.nih.gov/articles/PMC4035446), [Hall & Chow 2013](https://www.nature.com/articles/ijo2013112.pdf)).
- Fett hat ca. 9400 kcal/kg (39,5 MJ), Magermasse ca. 1800 kcal/kg (7,6 MJ).
- **Vorschlag für Phase 3 (noch nicht umgesetzt, braucht dein OK):** Wenn Körperfett-Trends vorhanden sind, berechnet MUKI die Energiedichte aus ΔFettmasse und ΔMagermasse, sonst nimmt es 7700 kcal/kg. Bei Rekomposition (Fett runter, Muskeln rauf) ist das deutlich genauer.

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

## 8. KI-Fotoerkennung – Hinweis für Phase 3

- GPT-4o, Claude 3.5 Sonnet und Gemini 1.5 Pro unterschätzen systematisch, und zwar umso stärker, je größer die Portion ist ([Curr Dev Nutr 2025, PMC12513282](https://www.ncbi.nlm.nih.gov/pmc/articles/PMC12513282/)). Mit Kontextangaben zu Zutaten und Zubereitung wird es deutlich genauer ([Nutrients 2025, PMC12655113](https://www.ncbi.nlm.nih.gov/pmc/articles/PMC12655113/)). Kommerzielle Apps lagen bei Kalorien und Fett um rund ein Drittel zu niedrig ([ScienceDaily 07/2026](https://sciencedaily.com/releases/2026/07/260726015237.htm)).
- **Vorschlag für Phase 3:**
  1. Optional ein Feld für Kontext wie „mit Öl gebraten“ oder „Soße dabei“.
  2. Eine Referenz im Bild (Teller, Hand) nutzen.
  3. Bei großen Portionen deutlich auf die Unsicherheit hinweisen.
  4. Wenn die Mahlzeit nachgewogen wird, daraus lernen.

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
