# Zero-Based Audit: Swift Content Collections

**Datum:** 14. November 2026 · **Stand:** Branch `codex/schema-identity-evidence`, HEAD `d13d46d` plus 149 nicht committete Änderungen
**Zweck:** Ein unvoreingenommener Blick darauf, was wir bauen wollen, was gebaut ist, warum es stockt und wie ein realistischer Weg aussieht. Das ist eine Diskussionsgrundlage für eine gemeinsame Entscheidung, noch keine Änderung an Spezifikation oder Code.

---

## 1. Kurzfassung

1. **Die Produktidee ist gut und klein.** Im Kern geht es um „Astro Content Collections für Swift“: benannte, schema-validierte Sammlungen aus JSON-, YAML- und Markdown-Dateien. Das Ergebnis ist ein unveränderlicher, vollständig validierter Snapshot, den Liquid/Vapor, ein Exporter oder eine App liest. Für so ein Produkt sind realistisch etwa 5.000–10.000 Zeilen Swift nötig.

2. **Die Spezifikation beschreibt aber ein anderes, viel größeres Produkt.** S00–S15 spezifizieren eine Art gehärtetes, transaktionales Content-Datenbanksystem mit Compiler. Dazu gehören 15 Capabilities, 239 öffentliche Typen, 16 Produkte, 27 Targets, 13 selbst eingebettete C-Bibliotheken (SQLite, libpng, libjpeg-turbo, libwebp, libavif, dav1d, lexbor …), ein eigenes Binärformat, SQLite-Generationen mit CAS-Aktivierung, Request-Journal und GC, ein CLI mit 11 Befehlen und 9 Exit-Code-Semantiken sowie 1.126 Einzelobligationen. Dazu kommt ein Sicherheitsniveau wie in einem Betriebssystemkern: Ressourcen-Accounting pro JSON-Knoten mit Vorfahren-Ledger, Escrow und Leases, Quarantäne für native Aufrufe und Fault-Injection.

3. **Die Spezifikation umfasst rund 195.000 Wörter, ungefähr so viel wie *Moby Dick*.** Hinzu kommen 32.000 Wörter Implementierungsnotizen, 66 Status-JSONs, 50 Contract-Dateien und 37.824 Evidence-Dateien mit 8,7 GB. Dem stehen **11.300 Zeilen Produktivcode** gegenüber. **21 der 27 Targets** enthalten nur eine `#error`-Zeile.

4. **Nach vier Wochen gibt es keinen einzigen benutzbaren Pfad von „Datei rein“ zu „validierter Inhalt raus“.** Von 1.126 Obligationen ist **keine** abgeschlossen. Der vorhandene Code ist handwerklich solide, aber fast vollständig „privat / nicht ausstellend / provisorisch“. Die Regeln verbieten, ihn öffentlich nutzbar zu machen, bevor die ganze Kette steht.

5. **Der Deadlock ist strukturell und selbst verursacht.** Der Compiler hängt im festgeschriebenen Modulgraphen hart von `CContentMedia` (Bildcodecs) und `_ContentHTMLSupport` (lexbor) ab. Um überhaupt einen Plan zulassen zu können, müssten also erst libpng und lexbor eingebettet, mit Namespace-Präfixen versehen und auf Allokationsfehler qualifiziert werden. Gleichzeitig verbietet AGENTS.md, den Graphen ohne formale Entscheidung zu ändern oder Guards zu entfernen. Codex hält sich korrekt an die Regeln und steckt deshalb fest.

6. **Die Schätzung von fast einem Jahr ist unter diesen Regeln ehrlich.** Laut Codex sind es 20–32 Wochen allein bis zum ersten Liquid/Vapor-Handoff, ohne Store und ohne Rest-RC1. **Das Problem liegt also nicht bei Codex, sondern bei Spezifikation und Prozess.**

7. **Meine Empfehlung:** einen Neuzuschnitt auf einen schlanken v1-Kern (Abschnitt 8) und einen radikal vereinfachten Prozess (Abschnitt 9). Realistischer Aufwand: **erster nutzbarer Slice in ca. 1–2 Wochen, v1.0 in ca. 5–8 Wochen.** Die wertvollen Prinzipien der Spezifikation bleiben erhalten, die Kosten fallen um eine Größenordnung.

---

## 2. Was wir eigentlich bauen wollen

Der ursprüngliche Architektur-Entwurf vom 16. Oktober (`canonical/foundation/.../ARCHITECTURE.md`) formuliert die Absicht klar:

> Swift Content Collections ist ein portabler, schema-qualifizierter Content-Compiler. Er liest autorisierte Quellen, transformiert exakt, validiert Schemas und veröffentlicht unveränderliche, versiegelte Generationen. Liquid lädt niemals selbst Content.

Die Leitideen sind richtig und sollten bleiben:

| Prinzip | Warum es wertvoll ist |
|---|---|
| Content wird **vor** dem Rendern vollständig geladen und validiert | Templates können nicht mehr scheitern, weil Daten fehlen. Es gibt keine I/O in Templates. |
| **Alles-oder-nichts-Snapshot**: Ein fehlgeschlagener Reload lässt den alten Stand aktiv | Keine halb kaputte Website |
| **Exaktes JSON** über Swift-JSON (Zahlen, Schlüsselreihenfolge, missing ≠ null) | Kein `Double`-Verlust, keine stillen Defaults |
| **Jede Collection hat ein Schema** (JSON Schema 2020-12) | Klare Fehlermeldungen statt Laufzeitüberraschungen |
| **Document vs. Records** als zwei Root-Modi | Deckt Einzeldokumente (Config, Seite) und Listen (Posts, Produkte) ab |
| Referenzen zwischen Collections werden geprüft | Kein hängender `author: "ada"` |
| Liquid/Vapor/CLI sind **optionale Konsumenten** | Der Kern bleibt unabhängig nutzbar |
| Keine eigenen JSON-, Schema- oder Markdown-Engines | Wir nutzen das eigene Portfolio (Swift-JSON, Swift-GFM …) |

Die 13 Atlas-Use-Cases bestätigen das Bild: Produktkatalog aus CSV, Blog mit Markdown-Frontmatter, Autoren-Referenzen, Vererbung von Defaults, Joins, YAML/TOML-Konfiguration, paginierte HTTPS-Quelle und XML. Das sind typische Static-Site- und Content-Szenarien.

---

## 3. Bestandsaufnahme in Zahlen

| Bereich | Umfang |
|---|---|
| Spezifikation S00–S15 | ~195.000 Wörter in 1.026 Dateien. Allein S00–S02 umfasst ~99.000 Wörter, darin der „kanonische Korpus“ F01–F05, Acquisition und Seam. |
| Implementierungsdoku | 76 Markdown-Notizen (~32.700 Wörter), 66 Status-/Register-JSONs, 50 Contract-Dateien |
| Register | `obligations-v1.json`: 1.126 Zeilen (572 KB), `api-tasks-v1.json`: 239 Typen (210 KB), 23 Tasks |
| Evidence | 37.824 Dateien, **8,7 GB** (gitignored, nur lokal) |
| Produktivcode | **11.279 Zeilen** Swift. Core 3.664, Storage 4.089, Acquisition 1.755, Formats 1.214, Schema 412, Compiler 145 (Guard und Scheduling-Fragment) |
| Platzhalter-Targets | 21 von 27, jeweils nur `#error("SCC_SCAFFOLD …")`: CLI, Facade, Filesystem, HTTP, Markdown, YAML, TOML, XML, SQLiteSource, SQLiteStore, alle C-Targets … |
| Tests | ~20.600 Zeilen in 36 Test-Paketen und -Targets. Portable-Core-Suite heute verifiziert: 14/14 grün. |
| Git | 67 Commits vom 18.–30.10. **Seit dem 30.10. ist nichts mehr committet:** 56 geänderte und 93 neue Pfade, also zwei Wochen Arbeit nur im Working Tree. |
| Obligationen | 0 von 1.126 abgeschlossen (Stand Audit-Draft 28.10.: 62 in Arbeit, 1.064 nicht begonnen) |

Bemerkenswerte Messung aus dem eigenen Audit-Draft (RCA-06): **80 Records erzeugen 3.622 Proof-Objekte mit 43 MB und verbrauchen 1,4 Mrd. Work-Units.** Das Standardbudget (1 Mrd.) würde diesen Input ablehnen. Der Overhead des Designs liegt also nicht nur im Aufwand, sondern auch zur Laufzeit.

---

## 4. Stand gegen die Spezifikation

| Capability | Status | Kommentar |
|---|---|---|
| CAP-01 Semantischer Kern (Werte, IDs, Presence, Pfade) | **Teilweise, solide** | `ContentValue`, `ContentPresence`, Pfade und Adressen sind brauchbar. Der Großteil von Core ist aber Budget-Ledger, Leases, Escrow und Exposure-Carrier. |
| CAP-02 Host-Pläne (11-Sektionen-Plan, Admission) | Fehlt | Nur ein Digest der Sektionsnamen und ein Stage-Scheduler-Fragment |
| CAP-03 Acquisition-Lifecycle | Privat, teilweise | Speicher-JSON-Route mit Koordinator-Actor, Grants, Cleanup-Deadlines. Keine öffentliche Session. |
| CAP-04 Quellen und Formate | Fast nichts | Nur In-Memory-JSON. Kein Dateisystem, kein YAML, kein Markdown. |
| CAP-05/06 Materialisierung, Ableitungen | Fehlt | Wartet auf JSONTransform-Bindung |
| CAP-07 Schema und Deskriptoren | Privat, teilweise | Authored-Root-Validierung über JSONSchema funktioniert, aber nur „atomic root“ |
| CAP-08 Repräsentationen und Ressourcen | Fehlt | lexbor- und PNG-Experimente, nicht integriert |
| CAP-09 Evidence und Sealing | Fehlt | |
| CAP-10 Storage und Lesen | Private Primitive | Eigenes Binärformat (SCCV/SCCK/SCCT), Byte-Trees, Ordered Tables, Identity-Index. Kein Reader, kein Store, kein Pin. |
| CAP-11–15 Refresh, Host, CLI, Qualifikation | Fehlt | |

**Fazit:** Gebaut wurde von unten nach oben, und zwar die Infrastruktur, die das große System braucht. Was ein Nutzer sieht, fehlt noch komplett. Die Codequalität ist gut, sie dient aber einem Zielbild, das wir aus meiner Sicht nicht wollen.

---

## 5. Warum es hakt: Ursachen, nach Gewicht sortiert

### U1 – Produktumfang: ein Datenbanksystem statt einer Bibliothek

Die Spezifikation legt deutlich mehr fest als Content Collections:

- **Eigene Persistenzschicht:** Binärcodec SCCV, Merkle-artige Byte-Trees SCCK, geordnete Tabellen SCCT, Artefakt-Paare und Identity-Indizes. Zusätzlich gibt es einen SQLite-Store mit DELETE-Journal, CAS-Aktivierung, idempotentem Request-Journal, Generation-Pins, Recovery und GC (S09).
- **13 eingebettete C-Bibliotheken.** Für jede sind Namespacing aller Symbole, eine Notice-Closure, ein `Native.lock` und Fault-Qualifikation vorgeschrieben. Darunter sind komplette Bildcodecs (PNG, JPEG, WebP, AVIF/dav1d) für „Media Receipts“.
- **Mehrere Quellentypen:** Dateisystem, HTTPS über NIO mit SSRF-Schutz, SQLite-Quellen, XML, TOML.
- **Ein CLI** mit 11 Befehlen, Operation-Files mit Modus 0600, Exit-Code-Präzedenzen für „unbekannte dauerhafte Mutation“ und separatem `activate` mit Request-ID.
- **Liquid-Integration** über eine *Grammatik-Erweiterung von Liquid* (`field.$descriptor`, `field.$html`) in einem Schwesterprojekt.

Jeder einzelne dieser Punkte ist für sich ein eigenes Projekt.

### U2 – Garantieniveau: Kernel-Härtung für vertrauenswürdige Eingaben

Die Spezifikation behandelt jeden Schritt so, als liefe er gegen einen Angreifer in einem Mehrmandanten-Dienst:

- Jede JSON-Knoten-Traversierung ruft `budget.charge(.workUnits, 1)` und `checkCancellation()` auf. Das Ledger bucht atomar über die gesamte Vorfahrenkette, mit Escrow, Settlement „genau einmal“ und Strafbuchung bei verlorenen Reports.
- „Erster beobachteter Fehler“ als Primärursache, unabhängige Fakten zu Kandidat, Commit, Output und Cleanup, Quarantäne nativer Aufrufe mit 4 Workern und Queue 4.
- Für jede Autorität gilt: Nur „qualifizierte besitzende Gateways“ dürfen Seals, Evidence, Referenzen und Receipts ausstellen.

Für einen Build-Zeit-Content-Loader, der die Dateien des eigenen Autors liest, ist das um ein bis zwei Größenordnungen überdimensioniert. Einfache Limits (maximale Dateigröße, Tiefe, Anzahl Einträge) und `Task.checkCancellation()` reichen hier völlig.

### U3 – Die Autoritätskette verhindert vertikale Slices

Weil nur der Gateway einer vollständig qualifizierten Kette etwas „ausstellen“ darf, kann kein Zwischenstück öffentlich nutzbar sein. Das sieht man an den Commit-Titeln seit dem 30.10.: „Bind private …“, „Provisional …“, „non-issuing …“. Jeder Schritt baut ein weiteres privates Teil, das niemand aufrufen darf. **Inkrementelle Lieferung ist durch die Regeln strukturell ausgeschlossen.**

### U4 – Festgeschriebener Graph ergibt einen Deadlock

AGENTS.md friert 16 Produkte, 27 Targets und 239 Typ-Owner ein. Im Graphen hängt `ContentCollectionsCompiler` von `CContentMedia`, `_ContentHTMLSupport` und `_ContentURLSupport` ab. Daraus folgt:

> Kein Compiler-Build ohne qualifizierte native Bild- und HTML-Engines → keine Plan-Admission → kein Source-Envelope → kein Seal → kein Reader.

Die Readiness-Bewertung vom 14.11. nennt genau das als **Blocker Nr. 1**. Ein natürlicher Schnitt (Media und HTML als optionale Erweiterung) gilt aber als „unreviewed target split“ und ist verboten.

### U5 – Prozess-Overhead frisst die Kapazität

- Die Spec-Pakete sind unveränderlich, Korrekturen nur über neue Entscheidungen mit Supersession-Crosswalk möglich. Ergebnis: Die Spezifikation wächst nur und wird nie einfacher.
- Pro Feature entstehen Notiz, Status-JSON, Contract-JSON, Evidence-Run und ein Return-Manifest. Auf ~150 Zeilen Code kommt ungefähr eine Doku-Datei.
- Die epistemischen Regeln („zero exit alone remains executedUnqualified“, „only actual scoped evidence promotes a capability“) zwingen den Agenten, jeden Satz abzusichern. `CURRENT-STATUS.md` besteht zu einem großen Teil aus Aussagen, was etwas *nicht* ist.
- Sibling-Projekte werden mit derselben Strenge mitverfolgt: Liquid-Konformitäts-Mismatches, Vapor-TSan, transitive Pins. Diese Arbeit landet im Content-Repo.

### U6 – Kopplung an Schwesterprojekte auf dem kritischen Pfad

Vier Gates liegen außerhalb des Repos:

- JSONTransform-Programm-Codec und Ordinal-Kanal (Swift-JSON)
- „Rich System Values“ mit Grammatikerweiterung (Swift-Liquid)
- Vapor-Migration (Swift-Liquid-Vapor)
- SQLite-Profil (Swift-SQLite)

Solange diese Gates „required“ sind, kann das Projekt nie fertig werden, ohne dass alle anderen auch fertig sind.

### U7 – Operatives Risiko

Zwei Wochen Arbeit sind nicht committet. Der Branch hat keine saubere Identität, und genau das verlangt der Prozess dann wieder als Voraussetzung („P0 – Reproducible baseline“).

---

## 6. Woher die Schätzung von „fast einem Jahr“ kommt

Die Delivery-Sprints vom 14.11. veranschlagen für P0–P9, also bis zum ersten Liquid/Vapor-Witness, **20–32 Wochen für eine Person**. Ausgeklammert sind dabei:

- SQLite-Store, Aktivierung, Recovery und GC
- S04-Transforms
- die restlichen Quellen und Formate
- Media-Pipeline
- CLI mit 11 Befehlen
- Plattform-, Fault- und Sanitizer-Matrix

Größter Einzelposten ist P2, die native Compiler-Closure mit „15–30+ Tagen“. Diese Arbeit ist nur nötig, weil der Graph den Compiler an Bildcodecs bindet. Hochgerechnet auf den vollen RC1-Umfang landet man realistisch bei 9–15 Monaten.

**Die Schätzung ist für die geschriebene Spezifikation plausibel. Die Spezifikation ist das Problem.**

---

## 7. Bewertung der Spezifikation: behalten, vereinfachen, streichen

### Behalten (billig und wertvoll)

- Exaktes JSON über Swift-JSON, missing ≠ null ≠ falscher Typ
- Document- und Records-Modus, explizite Reihenfolge, keine erfundenen IDs
- Ein Schema pro Collection (authored, alternativ später inferiert und eingefroren)
- Alles-oder-nichts-Snapshot, fehlgeschlagener Reload behält den alten Stand
- Keine I/O beim Rendern, Liquid bekommt einen fertigen, endlichen Kontext
- Provider/Format-Trennung (eine JSON-Engine für Datei, Inline und später HTTP)
- Endliche Limits, Fehler statt stiller Fallbacks, keine Fehler-als-Content-Sentinels
- Typisierte Fehler mit Quelle (Datei, JSON-Pointer), ohne Secrets in Diagnosen
- Liquid, Vapor und CLI als getrennte, optionale Konsumenten

### Stark vereinfachen

| Spec-Konzept | Vereinfachung |
|---|---|
| Budget-Ledger mit Vorfahren, Escrow, Leases, Settlement | `ContentLimits`-Struct (Bytes pro Datei, Gesamtgröße, Einträge, Tiefe) plus `Task.checkCancellation()` |
| 11-Sektionen-Plan mit kanonischer Kodierung, Admission und Lowering | Ein Swift-`ContentConfiguration`-Wert, optional eine `content.json`-Manifestdatei |
| Seal, Evidence, Receipts, Gateways | Ein `ContentSnapshot` ist per Konstruktion vollständig validiert. Ein Hash über die Eingaben dient als Generation-ID. |
| Generationen mit Aktivierung, CAS, Pins | Ein `actor ContentStore`, der den aktuellen Snapshot atomar tauscht. Leser halten einfach eine Referenz. |
| Persistenz SCCV/SCCK/SCCT und SQLite | v1: keine. Optional ein JSON-Cache-File mit atomarem Rename. |
| Acquisition-Sessions, Grants, Koordinator | Ein `ContentSource`-Protokoll, das `(Locator, Bytes)` liefert. Dateisystem-Quelle mit Root-Verzeichnis und Glob, kein Pfad außerhalb des Roots. |
| 239 Typen, 16 Produkte, 27 Targets | ~30–50 öffentliche Typen, 3–4 Produkte |
| Liquid `.$descriptor`/`.$html` Grammatik | v1: normale Liquid-2.0-Objekte (`entry.data.title`, `entry.html`). Die Grammatik ist eine Liquid-Roadmap-Frage, kein Content-Blocker. |
| CLI mit 11 Befehlen | `swift-content check` und `swift-content export` (JSON) |

### Für v1 streichen (später als eigene Pakete möglich)

- Bildcodecs und Media-Receipts (libpng, jpeg, webp, avif, dav1d, wuffs)
- lexbor-HTML-Parser (HTML kommt von Swift-GFM)
- HTTPS-Quelle über NIO, SQLite-Quelle, XML
- SQLite-Store, Request-Journal, Recovery und GC
- Schema-Inferenz mit Freeze-Lebenszyklus (v1 verlangt ein authored Schema)
- JSONTransform-Pipelines (v1: Filter, Sortierung und Gruppierung in Swift. JSONTransform kommt, sobald Swift-JSON es stabil liefert, als Zusatz.)
- Native-Quarantäne, Symbol-Namespacing, `Native.lock`
- Atlas mit 13 Fällen und exakten Ziel-Bytes als Release-Gate (als Inspirationsquelle für Tests behalten)

---

## 8. Vorschlag: Zielbild v1

### Pakete und Targets

```
Swift-Content-Collections
├── ContentCollections          // Kern: Konfiguration, Laden, Validieren, Snapshot, Referenzen, Views
│     deps: Swift-JSON (JSON, JSONSchema)
├── ContentCollectionsMarkdown  // Markdown + Frontmatter → body + html
│     deps: Swift-GFM, YAML-Parser (Frontmatter)
├── ContentCollectionsYAML      // .yaml/.yml Dateien (oder in Kern/Markdown integriert)
└── swift-content (CLI)         // check, export

Integrations/Swift-Content-Collections-Liquid   // separates Paket, Liquid 2.0
```

### API-Skizze

```swift
import ContentCollections
import ContentCollectionsMarkdown

let configuration = ContentConfiguration(collections: [
    .records("posts",
             source: .directory("content/posts", matching: "*.md"),
             format: .markdown(frontmatter: .yaml),
             schema: .file("schemas/post.schema.json"),
             id: .fileStem),
    .records("authors",
             source: .directory("content/authors", matching: "*.json"),
             schema: .file("schemas/author.schema.json"),
             id: .field("slug")),
    .document("site", source: .file("content/site.json"), schema: .file("schemas/site.schema.json")),
], limits: .default)

let store = ContentStore(root: projectURL, configuration: configuration)
let snapshot = try await store.reload()      // alles oder nichts; bei Fehler bleibt der alte Snapshot aktiv

for post in try snapshot.records("posts") {
    post.id            // "hello-world"
    post.data          // exaktes JSON (Swift-JSON), schema-validiert
    post.body?.html    // via Swift-GFM
    let author = try snapshot.resolve(post.data["author"], in: "authors")   // geprüfte Referenz
}
```

Fehler sind ein `ContentError` mit `collection`, `locator` (Datei), `jsonPointer`, `code` und lesbarer Nachricht. Mehrere Validierungsfehler werden gesammelt gemeldet, nicht nur der erste.

### Meilensteine

| Slice | Inhalt | Ergebnis |
|---|---|---|
| S1 | JSON-Dateien, Records und Document, Schema-Validierung, Snapshot, Fehlerbericht | Erste echte Nutzung möglich, Tests und Beispielprojekt |
| S2 | Markdown + YAML-Frontmatter, YAML-Dateien, HTML über Swift-GFM | Blog-Use-Case |
| S3 | Referenzen, Views (Filter, Sortierung, Gruppierung), Defaults und Vererbung | Atlas-Fälle UC-05/06/07 |
| S4 | CLI `check`/`export`, Limits, Determinismus, CI unter Linux und macOS | Nutzbar ohne Swift-Code |
| S5 | Liquid-2.0-Adapter (separates Paket) und Vapor-Beispiel mit Hot-Reload | Portfolio-Integration |
| v1.0 | API-Review, DocC, Tag | Release |

Später als eigene, unabhängige Schritte: CSV/TOML, inferierte und eingefrorene Schemas, JSONTransform-Views, persistenter Cache, HTTP-Quelle, Bild-Metadaten.

---

## 9. Vorschlag: Entwicklungsprozess

Ein neuer Prozess, wie er für eine normale Swift-Bibliothek üblich ist:

1. **Eine aktuelle Spezifikation statt 15 Pakete.** `Documentation/SPEC.md` mit höchstens ~15 Seiten ist das lebende Dokument, Änderungen laufen per PR. Die bisherigen S00–S15 wandern nach `Documentation/Archive/` (in git erhalten, aber nicht mehr verbindlich).
2. **AGENTS.md auf eine Seite:** Zweck, Build- und Testbefehle, Code-Konventionen, „keine eigenen Engines“, „missing ≠ null“, Commit-Regeln. Keine Return-Contracts, Evidence-Packets, Obligations-Register, Graph-Audits oder Supersession-Crosswalks mehr.
3. **Evidence heißt: `swift test` ist grün in CI** (macOS und Linux). Der Testname beschreibt das Verhalten. Kein Evidence-Ordner, keine Status-JSONs.
4. **Vertikale Slices:** Jeder Branch liefert ein nutzbares Stück mit Beispiel und Tests. PR-Größe im Bereich von Stunden bis wenigen Tagen. **Häufig committen**, kein wochenlanger Working Tree.
5. **Entscheidungen als kurze ADRs** (½ Seite), nur für öffentliche API, Abhängigkeiten und Formate.
6. **Schwesterprojekte sind normale versionierte Abhängigkeiten.** Was dort fehlt, ist keine Blockade, sondern ein späteres Feature.
7. **Agent-Kickoff mit Ziel statt Regelwerk.** Beispiel: „Baue Slice S1 nach SPEC.md. Fertig, wenn `swift test` grün ist und `Examples/Blog` läuft.“

---

## 10. Umgang mit dem bestehenden Code

- **Zuerst sichern:** Den aktuellen Working Tree unverändert auf dem Branch committen und taggen (z. B. `archive/spec-v0-implementation`). So geht nichts verloren.
- **Neuer Start auf frischem Branch** von `main`, mit neuem Package-Graph. Aus dem Bestand übernehmen wir gezielt:
  - Wertmodell (`ContentValue`, `ContentPresence`, Pfade) in vereinfachter Form, ohne Ledger und Region-Ownership
  - Schema-Kompilierung und -Validierung über `JSONSchema` (aus `ContentCollectionsSchema`), ohne Budget-Plumbing
  - Fehler-Codes als Inspiration für `ContentError`
  - JSON-Decoding-Pfad über Swift-JSON
  - Fixtures und Atlas-Cases als Testmaterial
- **Nicht übernehmen:** Budget-Ledger, Escrow und Leases, SCCV/SCCK/SCCT-Codecs, Koordinator-, Grant- und Cleanup-Maschinerie, Exposure-Carrier, native Experimente. Sie bleiben im Archiv-Tag für den Fall, dass eine spätere Version sie braucht.

Grob geschätzt sind 10–20 % des bestehenden Codes direkt oder leicht angepasst wiederverwendbar. Der größere Wert liegt in den durchdachten Semantik-Entscheidungen, nicht in den Zeilen.

---

## 11. Realistische Aufwandsschätzung (schlanker v1)

Annahmen: ein Owner mit Agent-Unterstützung, Swift-JSON 1.9, Swift-GFM und Liquid 2.0 so nutzbar, wie sie heute veröffentlicht sind.

| Slice | Aufwand |
|---|---|
| S1 JSON + Schema + Snapshot | 3–5 Tage |
| S2 Markdown/YAML | 3–5 Tage |
| S3 Referenzen, Views, Defaults | 4–7 Tage |
| S4 CLI, Limits, CI | 3–5 Tage |
| S5 Liquid-Adapter + Vapor-Beispiel | 4–7 Tage |
| API-Review, Doku, Release | 3–5 Tage |
| **Summe** | **~4–7 Wochen** |

Der Zielumfang liegt bei ~5.000–8.000 Zeilen Produktivcode und vergleichbar viel Testcode. Unsicherheiten: die Wahl des YAML-Parsers und die Frage, wie gut Liquid 2.0 eigene Objekte ohne Grammatikerweiterung abbildet.

---

## 12. Entscheidungsfragen an dich

1. **Primärer Konsument:** Wofür brauchst du Content Collections zuerst? Eine Vapor-Website mit Liquid, einen Static-Site-Build, eine App (z. B. EquiVetica-Knowledge) oder einen Datenexport? Das bestimmt, ob S5 oder S4 vorgezogen wird.
2. **Formate in v1:** Reichen JSON, YAML und Markdown mit Frontmatter? CSV, TOML, XML und HTTP kämen später.
3. **Persistenz:** Ist ein In-Memory-Snapshot mit atomarem Reload für v1 genug, also kein SQLite-Store und keine Generationen auf der Platte?
4. **Liquid `.$`-Syntax:** Darf v1 mit normalen Liquid-2.0-Objekten arbeiten? Die Grammatikerweiterung würde dann ein separates Liquid-Thema.
5. **JSONTransform:** Reichen für v1 Swift-seitige Views (Filter, Sortierung, Gruppierung, Join per Referenz)?
6. **Schema-Pflicht:** Ist ein authored Schema pro Collection in v1 okay? Inferenz und Freeze kämen später.
7. **Neustart:** Einverstanden mit „Archiv-Tag + frischer Branch“ statt Umbau des Bestands?
8. **Spezifikation:** Soll ich als nächsten Schritt die schlanke `SPEC.md` (v1) und die neue AGENTS.md entwerfen, damit wir sie gemeinsam reviewen können?

---

## 13. Entscheidungen vom 14. November 2026

Getroffen vom Owner im Anschluss an den Audit:

| Thema | Entscheidung |
|---|---|
| Erste Konsumenten | **Vapor-Website mit Liquid** und **Static-Site-Build** |
| Persistenz | **Snapshot im Speicher** mit atomarem Reload. Kein SQLite-Store, keine Generationen auf der Platte. |
| Liquid | **Normale Liquid-2.0-Objekte.** Die `.$`-Syntax ist ein separates, späteres Swift-Liquid-Thema. |
| Bestandscode | **Archivieren und neu starten:** aktuellen Stand committen und taggen, dann frischer Branch mit neuem Package-Graph, brauchbare Teile gezielt übernehmen |
| Formate in v1 | **JSON, Markdown mit Frontmatter, YAML, CSV, TOML** |
| Views | **In Swift umgesetzt** (Filter, Sortierung, Gruppierung, Referenzauflösung). JSONTransform kommt später als Zusatz. |
| Schema | **Ein selbst geschriebenes JSON Schema (2020-12) pro Collection ist Pflicht.** Inferenz und Freeze kommen später. |
| Konfiguration | **Swift-API plus optionales `content.json`-Manifest** mit derselben Struktur |
| YAML-, TOML- und CSV-Parser | **Eigene Portfolio-Pakete** (analog zu Swift-GFM), keine vendorten C-Bibliotheken in diesem Repo |
| Static Build | **Separates Publisher-Paket** auf Basis des Snapshots. Content Collections bleibt kein Site-Generator. |

### Konsequenzen für Roadmap und Aufwand

- **Neue Portfolio-Pakete auf dem kritischen Pfad.** Swift-YAML wird für Markdown-Frontmatter gebraucht und ist damit der wichtigste. Swift-TOML und Swift-CSV folgen. Content Collections bekommt dafür ein kleines `ContentFormat`-Protokoll: Ein Format liefert Bytes und einen Locator und gibt exaktes Swift-JSON zurück. Jedes Paket lässt sich dann einzeln anschließen, sobald es existiert. Die Pakete können parallel in eigenen Repos und Sessions entstehen.
  - Grobe Schätzung für Swift-YAML mit YAML 1.2 Core Schema, Fehlerpositionen, Limits und ohne Tags/Anchors-Exotik: **2–4 Wochen**
  - Swift-TOML 1.0: **1–2 Wochen**
  - Swift-CSV nach RFC 4180 mit Header und Typisierung über Schema: **2–4 Tage**
- **Neue Reihenfolge der Slices:**
  1. S1 JSON, Schema und Snapshot
  2. S2 Referenzen, Views und Defaults
  3. S3 Liquid-2.0-Adapter und Vapor-Beispiel mit Hot-Reload, vorgezogen, weil Vapor der erste Konsument ist
  4. S4 Markdown mit Frontmatter über Swift-GFM, sobald Swift-YAML nutzbar ist
  5. S5 YAML-, TOML- und CSV-Formate
  6. S6 CLI `check`/`export` und `content.json`
  7. Release
- **Aufwand:** Der Content-Collections-Kern bleibt bei **~4–7 Wochen**. Elapsed time bis v1 mit allen fünf Formaten hängt von Swift-YAML ab. Wenn es parallel startet, sind **~6–8 Wochen** realistisch.
- **Der Static-Publisher** ist ein eigenes Folgepaket nach dem v1-Kern und nicht in der Schätzung enthalten.

---

## Anhang: Belege

- Produktabsicht: `Documentation/Specification/S00-S02/canonical/foundation/Swift-Content-Collections-Architecture-v0.1/ARCHITECTURE.md`
- Invarianten BL-01–BL-40: `Documentation/Specification/S00-S02/specification/S00-ARCHITECTURE.md`
- Blocker und Kritischer Pfad: `Documentation/Planning/RC1/RC1-READINESS-2026-11-14.md`
- Schätzung 20–32 Wochen: `Documentation/Planning/RC1/DELIVERY-SPRINTS-2026-11-14.md`
- 0/1.126 Obligationen, Messung „80 Records → 43 MB Proofs“: `Documentation/Planning/RC1/AUDIT-DRAFT.md` (RCA-06)
- Compiler-Abhängigkeit auf Media/HTML: `Package.swift`, Zeile 39
- Ledger-Anforderungen: `Documentation/Specification/S14/specification/S14-BUDGET-LEDGER.md`
- CLI-Anforderungen: `Documentation/Specification/S13/specification/S13-CLI.md`
- Native Kandidaten: `Dependencies/candidates-v1.json` (13 C-Bibliotheken)
- Verifiziert in diesem Audit: `swift test --package-path Tests/Portable` → 14 Tests, 0 Fehler (Swift 6.4.2, macOS 27.3, arm64)
