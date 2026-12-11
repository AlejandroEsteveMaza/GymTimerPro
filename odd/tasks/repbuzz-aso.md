# RepBuzz App Store optimization
Branch: `feat/repbuzz-aso` (baseline `8854eee`); delivery: ask-on-risk, local only. Checks: offline Python payload validation and scoped Apple GET readback.
Forecast: about 300 changed lines including this log. Existing app code and unrelated working-tree changes are outside scope.

## Specs

- S1 — “Metadatos de referencia para español de España (`es-ES`)”: exact supplied Spanish copy and keywords in L1 unless verified feature discrepancies require correction.
- S2 — “Metadatos de referencia para inglés de Estados Unidos (`en-US`)” and “Conserva la descripción inglesa actualmente publicada, ya que comunica correctamente las funcionalidades y la propuesta de valor de RepBuzz.”
- S3 — “Identifica todas las localizaciones existentes mediante la API de App Store Connect y aplica una estrategia equivalente a cada idioma.” Apply the localization and search constraints in L1 across the 15 existing locales.
- S4 — “Nombre: 30 caracteres.” “Subtítulo: 30 caracteres.” “Keywords: 100 bytes UTF-8.” “Texto promocional: 170 caracteres.” “Descripción: 4.000 caracteres.” Verify commercial claims and document any necessary corrections.
- S5 — “Actualiza los archivos de metadatos del repositorio que utilizan las automatizaciones existentes y sincroniza los cambios con App Store Connect.” Use only editable existing fields and observe every restriction in L1, including “No generar copias de seguridad de los metadatos actuales.”
- S6 — “No envíes automáticamente la aplicación a revisión.” “Verifica mediante una nueva consulta a la API que los cambios guardados coinciden con los metadatos previstos.” “No des por publicados cambios que únicamente estén guardados o preparados para una próxima versión.”

## Tasks

- T1 — S1–S5 — inline payload and focused regression test; complete in `9e5e963`; RED/GREEN observed and checked by an independent verifier.
- T2 — S4–S6 — inline scoped Apple operation; complete; 15 PATCH responses HTTP 200, exact 15/15 readback; evidence in this document's delivery commit.

## Log

### L1 — User request

# RepBuzz iOS — Optimización ASO de App Store

Actúa como especialista en ASO y desarrollador responsable de la publicación de RepBuzz en Apple App Store.

## Contexto

- Aplicación: RepBuzz, anteriormente Gym Timer Pro.
- Apple App ID: `6757653183`.
- Bundle ID: `alejandroestevemaza.GymTimerPro`.
- Versión publicada: 1.3.1.
- La aplicación dispone de 15 localizaciones.
- El objetivo es aumentar la visibilidad orgánica y la conversión a descarga.

Utiliza las automatizaciones existentes en el repositorio y la API de App Store Connect para realizar los cambios. Reutiliza las herramientas y credenciales ya configuradas.

No te limites a proponer cambios: ejecútalos en todos los campos que permitan actualmente su edición.

## 1. Metadatos de referencia para español de España (`es-ES`)

**Nombre:**

RepBuzz: Temporizador Gimnasio

**Subtítulo:**

Descanso y contador de series

**Keywords:**

gym,pesas,rutinas,fuerza,entrenamiento,progreso,cronómetro,repeticiones,musculación,hipertrofia

**Texto promocional:**

Controla tus descansos entre series, registra tus entrenamientos y concéntrate en levantar pesas, no en mirar el reloj.

**Descripción:**

Controla tus descansos entre series y registra tus entrenamientos con RepBuzz, el temporizador de gimnasio diseñado para el entrenamiento de fuerza y musculación.

Termina una serie, inicia el temporizador con un toque y vuelve a entrenar cuando termine el descanso. Concéntrate en levantar pesas, no en mirar el reloj.

CONTROLA TUS DESCANSOS

- Personaliza el tiempo de descanso entre series.
- Recibe avisos cuando sea el momento de continuar.
- Lleva la cuenta de tus series durante el entrenamiento.

REGISTRA TUS ENTRENAMIENTOS

- Registra series, pesos y repeticiones.
- Crea y guarda tus propias rutinas de gimnasio.
- Consulta tu actividad y evolución a lo largo del tiempo.

ENTRENA SIN DISTRACCIONES

RepBuzz está diseñado para quienes buscan una forma sencilla de controlar sus descansos y registrar sus entrenamientos de fuerza. Sin configuraciones complicadas ni necesidad de crear una cuenta.

REPBUZZ PRO

Las rutinas, el seguimiento del progreso y los ajustes son gratuitos. RepBuzz Pro permite registrar series ilimitadas cada día.

Descarga RepBuzz y concéntrate en tu siguiente serie.

Términos de uso (EULA):
https://www.apple.com/legal/internet-services/itunes/dev/stdeula/

Política de privacidad:
https://alejandroestevemaza.github.io/GymTimerPro-privacy/

## 2. Metadatos de referencia para inglés de Estados Unidos (`en-US`)

**Nombre:**

RepBuzz: Gym Rest Timer

**Subtítulo:**

Workout Log & Set Counter

**Keywords:**

weightlifting,strength,training,reps,routines,progress,bodybuilding,countdown,stopwatch,tracker

**Texto promocional:**

Time your rests, track your sets and stay focused on your strength training without constantly checking your phone.

Conserva la descripción inglesa actualmente publicada, ya que comunica correctamente las funcionalidades y la propuesta de valor de RepBuzz.

## 3. Optimización del resto de localizaciones

Identifica todas las localizaciones existentes mediante la API de App Store Connect y aplica una estrategia equivalente a cada idioma.

Para cada localización:

- Conserva RepBuzz como marca.
- Añade al nombre un término descriptivo equivalente a temporizador de gimnasio o temporizador de descansos.
- Utiliza el subtítulo para comunicar el registro de entrenamientos y el contador de series.
- Selecciona keywords naturales y relevantes para las búsquedas en ese idioma.
- Evita repetir innecesariamente términos del nombre y subtítulo en el campo Keywords.
- Traduce y adapta el texto promocional y la descripción.
- Evita traducciones literales que resulten poco naturales.
- Localiza los textos legales, conservando sus enlaces correspondientes.
- No introduzcas funcionalidades inexistentes.

Prioriza búsquedas relacionadas con entrenamiento de fuerza, musculación, descansos entre series, temporizadores de gimnasio y registro de entrenamientos.

No orientes el posicionamiento hacia running, yoga, cardio, HIIT o Tabata.

## 4. Validaciones obligatorias

Comprueba programáticamente que todas las localizaciones respetan los siguientes límites:

- Nombre: 30 caracteres.
- Subtítulo: 30 caracteres.
- Keywords: 100 bytes UTF-8.
- Texto promocional: 170 caracteres.
- Descripción: 4.000 caracteres.

Comprueba también que las funcionalidades anunciadas y las condiciones de RepBuzz Pro coinciden con la implementación actual. Si detectas discrepancias, corrige el texto comercial y documenta el motivo.

## 5. Restricciones

- No modificar capturas promocionales.
- No modificar imágenes de iPhone ni de iPad.
- No modificar el icono.
- No modificar precios ni suscripciones.
- No modificar funcionalidades ni código de la aplicación.
- No modificar el Bundle ID ni el Apple App ID.
- No eliminar ni crear nuevas localizaciones.
- No crear una aplicación nueva.
- No generar copias de seguridad de los metadatos actuales.
- No realizar cambios ajenos a la optimización ASO.

## 6. Ejecución

Actualiza los archivos de metadatos del repositorio que utilizan las automatizaciones existentes y sincroniza los cambios con App Store Connect.

Si la versión publicada no permite editar determinados campos, utiliza una versión en preparación si existe. Si es necesario crear una nueva versión o subir una compilación, identifica el requisito y deja preparados los cambios correspondientes sin modificar innecesariamente el código.

No envíes automáticamente la aplicación a revisión.

## 7. Informe final

Al finalizar, proporciona:

- Localizaciones procesadas.
- Nombre, subtítulo y keywords resultantes por idioma.
- Resultado de las validaciones de longitud.
- Archivos del repositorio modificados.
- Cambios aplicados correctamente en App Store Connect.
- Errores o limitaciones de la API.
- Campos pendientes de publicación.
- Acciones manuales que todavía sean necesarias.

Verifica mediante una nueva consulta a la API que los cambios guardados coinciden con los metadatos previstos.

No des por publicados cambios que únicamente estén guardados o preparados para una próxima versión.

### L2 — Observed preflight

Apple returned 15 existing localizations in both app information and version 1.3.1, with no newer version or editable app information. The published en-US description hash was measured without exporting a backup. Apple documents promotional text as editable without a new submission; locked fields stay in the local payload.

### L3 — Verified commercial corrections

`ContentView.swift:505–527,594–605`, `Routines/Routine.swift:11–19`, and `Progress/Models/WorkoutCompletion.swift:11–20`: training counts sets and records completed workouts; reps and optional weight are routine targets, not a per-set lift history. `DailyUsageLimiter.swift:48–60`: Pro bypasses the daily between-set rest-start limit, not the per-workout maximum. S4 requires factual corrections; keep the English release description's structure and other wording, but correct these two claims in the prepared metadata. The published English description itself must not be changed in the live operation.

### L4 — Candidate and operation boundary

The original payload failed the requested-name assertion. The new payload passed exact ES/EN name, subtitle, keywords and promotional-text checks, all five length checks over all 15 locales, legal-link checks, unchanged URL fields, and exact round-trip through the existing parser. Candidate SHA-256: `00040e3808036df3e4279c9dc4dca81d36f802638677b907297db8da475ab330`.

The disposable sync probe is read-only without an exact matching `--apply-sha256`. In apply mode its only mutation is `PATCH /v1/appStoreVersionLocalizations/{id}` with `promotionalText` as its sole attribute for the existing localizations of RepBuzz iOS 1.3.1. It rejects a changed app/version/locale inventory, does not create resources, does not persist old metadata, and does a fresh readback of all locales and a digest comparison of the non-promotional fields. Risk: item 1 (overwriting existing live storefront text with no persistent backup, as requested).

### L5 — Checks and release prerequisites

- Candidate maxima, in spec order: 30 characters, 30 characters, 99 UTF-8 bytes, 122 characters, and 1,415 characters. The tracked App Store Connect suite passed 34 tests. An extended discovery that also included the pre-existing untracked `test_app_metadata_names.py` ran 54 tests with 3 failures: its mock inventory asserts the old constant `RepBuzz` name and 14 or 0 changes rather than the deliberately changed 15 names. No untracked tests were edited. `git diff --check` passed.
- The newest released version is iOS 1.3.1, build 4. The only other nonexpired, valid App Store-eligible build belongs to 1.3. The next release needs an incremental iOS version and a new eligible build. Two optional build inventory queries returned HTTP 400; direct list, version build, and prerelease relationship reads succeeded.
- The existing generic updater handles descriptions, keywords and names but does not apply the parsed subtitle, and generic apply touches fields outside the live promotion-only scope. For a future editable draft, apply subtitles in App Store Connect separately or explicitly extend the automation; do not run the generic apply path against 1.3.1.

### L6 — Independent checks and live result

The independent verifier found no offline blockers. Seven mock checks passed, covering scope, rejected targets, exact readback, unrelated-field drift, and stopping further writes on timeout. Added its durable reference-copy and length regression test; the tracked suite plus that test passed 35/35. The validated payload and the checked disposable operation matched their hashes before execution.

App Store Connect returned HTTP 200 for all 15 `promotionalText` PATCHes on iOS 1.3.1, then a fresh GET matched all 15 strings exactly. Non-promotional app information and version-localization attributes, including the released English description, and all localization IDs were unchanged. No version, build, review submission or local backup of previous Apple copy was created. Public storefront propagation was not checked. Names, subtitles, keywords and descriptions remain local, ready for a future editable version.

The committed metadata and regression test (`9e5e963`) assessed medium (`under_budget`, no native review due), after declaring unrelated untracked files excluded. The initial required inventory declaration failed closed; no unrelated workspace changes were committed.
