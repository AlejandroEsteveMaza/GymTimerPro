# Prepare RepBuzz iOS 1.3.2
Branch `feat/repbuzz-1.3.2`, baseline `1af0b6f`, isolated sibling worktree. Delivery: ask-on-risk, no Git push, no review submission, and manual App Store release only.
Checks: offline Python unit tests, Xcode project/Release checks, Apple draft and build readback. Forecast: about 500 authored changed lines, split by release and automation work units.

## Specs

- S1 — “Verifica que no existan cambios funcionales pendientes que puedan incorporarse accidentalmente a la actualización.” “Crea la versión iOS 1.3.2 en App Store Connect, utilizando la API y las automatizaciones existentes.” “Incrementa el número de build a 5, siempre que sea válido y esté disponible.”
- S2 — “No vuelvas a diseñar ni traducir los metadatos. Reutiliza el trabajo realizado y los archivos existentes.” Apply the five listed ASO fields to the correct editable app info and draft version only; verify subtitles and promotional text exactly and leave unrelated attributes untouched.
- S3 — Preserve the two exact factual distinctions in section 3 of L1, and validate all metadata limits across the 15 locales.
- S4 — “Genera el campo What's New para las 15 localizaciones.” Announce only the actual store listing changes, not app features, fixes, or performance.
- S5 — Run tracked tests, investigate the three failures of the untracked names suite without editing that file needlessly, verify settings and compile with current Apple requirements. No app functional changes.
- S6 — Build, sign, verify identity, upload the release with the existing authorized Apple configuration, wait for processing as supported, and attach only the expected valid build to the 1.3.2 draft. If blocked, record exact manual steps and remaining checks.
- S7 — Follow all restrictions in L1. “No enviar automáticamente la versión a revisión.” “No publicar automáticamente.” Final report separates confirmed, locked, pending, and blocked states.

## Tasks

- T1 — S1, S5, S6 — inline version settings `38804db` and delegated Xcode checks; App Store distribution build 1.3.2 (5) processed and attached; technical review approved and acknowledged.
- T2 — S1–S4, S7 — inline draft and metadata automation `55ca0ba`; Apple apply and separate exact verify complete, 30/30 rows; technical review approved and acknowledged.
- T3 — S5–S7 — inline Apple readback and readiness inventory; attached build verified; App Store submission blocked by export-compliance information (manual declaration).

## Log

### L1 — User request

# RepBuzz iOS — Preparación de la versión 1.3.2 y aplicación de metadatos ASO

Continúa el trabajo de optimización ASO que acabas de realizar.

## Objetivo

Preparar una nueva versión de RepBuzz para iOS que permita publicar los metadatos ASO ya generados para las 15 localizaciones.

No vuelvas a diseñar ni traducir los metadatos. Reutiliza el trabajo realizado y los archivos existentes.

## Estado de partida

- Apple App ID: `6757653183`.
- Bundle ID: `alejandroestevemaza.GymTimerPro`.
- Versión publicada: 1.3.1 (build 4).
- Texto promocional actualizado y verificado en las 15 localizaciones.
- Nombre, subtítulo, keywords y descripciones preparados en el repositorio.
- Commits locales: `9e5e963` y `1af0b6f`.
- Archivo de metadatos: `scripts/app_store_connect/app_metadata_texts.gymtimerpro.json`.
- Tests ASO: `scripts/app_store_connect/test_rep_buzz_aso_payload.py`.
- Documentación: `odd/tasks/repbuzz-aso.md`.

## 1. Preparar la nueva versión

- Comprueba el estado actual del repositorio y de App Store Connect.
- Verifica que no existan cambios funcionales pendientes que puedan incorporarse accidentalmente a la actualización.
- Crea la versión iOS 1.3.2 en App Store Connect, utilizando la API y las automatizaciones existentes.
- Actualiza la versión del proyecto a 1.3.2.
- Incrementa el número de build a 5, siempre que sea válido y esté disponible. Si no lo está, utiliza el siguiente número válido.
- Mantén intactos los identificadores, funcionalidades, configuración de compras y comportamiento de la aplicación.

## 2. Aplicar los metadatos ASO

Utiliza los metadatos previamente preparados para actualizar las 15 localizaciones de la nueva versión:

- Nombre.
- Subtítulo.
- Keywords.
- Descripción.
- Texto promocional, comprobando que conserva los valores ya aplicados.

El actualizador existente no guarda el subtítulo. Resuelve esta limitación utilizando el recurso de localización correspondiente de App Store Connect, `appInfoLocalizations`, y añade soporte a la automatización si resulta necesario.

Comprueba también que el nombre se actualiza en el registro editable correcto y que los metadatos específicos de versión se aplican sobre la versión 1.3.2, no sobre la versión publicada.

No sobrescribas campos ajenos a esta optimización.

## 3. Conservar las correcciones funcionales

Mantén las precisiones detectadas durante la auditoría anterior:

- Los pesos y las repeticiones son objetivos de rutina, no un historial individual de cada serie.
- RepBuzz Pro elimina el límite diario de inicios del temporizador entre series.

No vuelvas a introducir afirmaciones comerciales incorrectas.

## 4. Preparar las notas de versión

Genera el campo What's New para las 15 localizaciones.

Utiliza un mensaje breve, natural y fiel a los cambios realizados. No anuncies funcionalidades nuevas, correcciones de errores ni mejoras de rendimiento que no se hayan implementado.

## 5. Validaciones y pruebas

- Verifica nuevamente los límites de caracteres y bytes de las 15 localizaciones.
- Ejecuta los tests versionados.
- Investiga los tres tests locales no versionados que fallaron anteriormente. Si únicamente contienen expectativas obsoletas, documenta el motivo y no los modifiques sin necesidad.
- Comprueba que la aplicación compila correctamente con los requisitos vigentes de Apple.
- Realiza las comprobaciones necesarias para asegurar que la actualización no altera las funcionalidades existentes.
- Verifica mediante la API todos los campos ASO guardados.

## 6. Compilación y subida

Utiliza el procedimiento de compilación, firma y distribución existente en el repositorio.

- Genera una compilación Release de la versión 1.3.2.
- Comprueba que el archivo generado tiene el Bundle ID, versión y número de build correctos.
- Sube la compilación a App Store Connect.
- Comprueba su estado de procesamiento.
- Asocia la compilación a la versión 1.3.2 cuando esté disponible.
- Verifica los requisitos pendientes para poder enviarla a revisión.

Si el entorno actual no permite compilar, firmar o subir la aplicación, completa todas las tareas posibles y proporciona los comandos exactos o pasos manuales necesarios.

## 7. Restricciones

- No modificar capturas promocionales de iPhone.
- No modificar capturas de iPad.
- No regenerar imágenes.
- No modificar el icono.
- No modificar precios ni suscripciones.
- No modificar funcionalidades ni lógica de negocio.
- No modificar la compatibilidad mínima de iOS.
- No generar copias de seguridad de metadatos.
- No crear una aplicación nueva.
- No introducir dependencias innecesarias.
- No enviar automáticamente la versión a revisión.
- No publicar automáticamente.

Se permiten los cambios técnicos estrictamente necesarios para incrementar la versión, generar la compilación y completar la automatización ASO.

## 8. Informe final

Proporciona un informe con:

- Versión y build resultantes.
- Estado de la nueva versión en App Store Connect.
- Estado de los metadatos de las 15 localizaciones.
- Verificación específica de los subtítulos.
- Resultados de compilación y pruebas.
- Estado de la subida y procesamiento de la compilación.
- Confirmación de que la compilación está asociada a la nueva versión.
- Archivos modificados y commits realizados.
- Errores, advertencias o bloqueantes.
- Acciones manuales pendientes.

Ejecuta todas las tareas posibles. No te limites a explicar cómo realizarlas.

El objetivo final es dejar la versión 1.3.2 completamente preparada para que únicamente tenga que verificarla y enviarla a revisión desde App Store Connect.

### L2 — Initial evidence

Original worktree has pre-existing Xcode, UI test, ASC automation/README, Fastlane and untracked changes; left untouched. Clean sibling worktree branched at `1af0b6f`, whose diff from `8854eee` is only the preceding ASO files. Apple verified bundle and released 1.3.1 / build 4, with no draft and no listed build 5. Xcode installed: 27.1 (`27A9275`). A released-binary/source provenance check and signing checks are still required before upload.

### L3 — Draft, source, and release artifact

- Apple returned HTTP 201 and a fresh GET confirmed iOS 1.3.2 `PREPARE_FOR_SUBMISSION`, `MANUAL`, ID `275f7f8a-e393-413b-b22e-4f370d5c8bbf`. Editable app info `3ea8ff69-c53d-4c5e-bd3f-25f9d391bbb8` is separate from the released record. Apple inherited 15 version localizations. No asset endpoint, build association, submission or release was called during creation.
- Production paths in `4a7c3a7..1af0b6f` are identical. Prior 1.3.1 source preparation only set eight project version/build values; there is no archived Git attestation for the binary already on the store. The new project diff is exactly the same eight settings for app + widget Debug/Release, now 1.3.2 (5); comparison excluding only those values was byte-identical.
- A generic iOS Release archive succeeded with Xcode 27.1. Export using `app-store-connect` / `destination=export`, with Xcode build renumbering disabled, succeeded without requesting provisioning changes. The IPA and widget retain their original bundle IDs, iOS 18.4 deployment target, iPhoneOS SDK 27.1 and 1.3.2 (5); both pass strict signature verification, show Apple Distribution, and have distribution profiles without registered devices or debugger entitlement. IPA SHA-256: `2b0db6296a0c29ffe0433d715ad2e6f6720586e7e7d83aa894074e49d9dd566d`.

### L4 — Metadata and regression checks

- The original ASO JSON is byte-identical to `1af0b6f`. Added 15 notes that describe only the refreshed store listing. The dedicated command validates all six fields, only patches changed attributes on the exact draft and editable app-info IDs, and verifies all 30 rows while comparing the published records and non-ASO draft fields without storing backups. RED: command module missing; GREEN: four mocked workflow tests and the local limits check. Read-only Apple preflight found 30 draft rows to change and all 15 released promotional texts matched.
- App Store Connect tests: 39/39 passed. Isolated legacy names-only tests: 20/20 pass with the older unchanged-name payload; 17/20 with the requested new ASO names. The three tests assume the name `RepBuzz` and 0 or 14 writes. Neither existing untracked test nor its existing updater was changed.
- The tracked Fastlane suite initially rejected a 1.3.1 screenshot provenance manifest when testing the 1.3.2 project. Isolated the unrelated hash-rejection test from the current project version with its own matching project fixture and an unchanged source copy; no image was regenerated or altered. Focused Fastlane tests: 7/7. The actual renderer still rejects stale screenshot inputs, as intended.
- Risk: item 5 (App Store release workflow and distribution artifact), and item 1 for previously stored fields on Apple's editable draft. The released store and review submission are outside scope.

### L5 — Full checks and signed IPA validation

- The corrected tracked Fastlane suite passed 39/39 without rendering or capturing images, for 78/78 tracked Python tests in total. The first isolated simulator device/runtime pair was incompatible; an isolated iPhone Duo on iOS 27.1 passed all four `FreeModeLimiterTests`. These exercise a test-local limiter, not the production limiter implementation, whose source remains unchanged. Intentionally did not run screenshot-generating UI suites. The new QA simulator was removed afterward.
- Apple `altool --validate-app` reported no errors for the exact archived and exported IPA SHA-256 from L3. This validation is not a build upload or a review submission.

### L6 — Draft metadata applied and verified

- Independent verifier checked release-only changes, the IPA, ASO data and write boundaries. Reproduced its one blocker: `--check-local` had ignored resource binding flags. Added its two regression tests, then rejected both flag combinations before any transport. Focused recheck passed; final App Store Connect tests 41/41, Fastlane 39/39, iOS isolated checks 4/4.
- Apple accepted 30 scoped draft PATCHes. Apply readback verified all 30 rows while comparing the released records and unrelated draft attributes. A separate `--verify` invocation reported 30/30 matching and zero changes. All 15 names/subtitles and all 15 descriptions/keywords/promotional texts/What's New match exactly. Released Spanish/English and other 1.3.1 records remained unchanged.
- Read-only readiness checks: 15/15 existing version locales each have complete inherited iPhone and iPad screenshot sets; support and privacy URLs 15/15; review-contact fields present, no demo account required, copyright present. No screenshots were changed.
- Started `altool --upload-package --wait` using the existing authorized API key and verified IPA hash. The background delivery (`sh_266a78254001BZLQgqOHWkIiJC`) must complete and its resulting build must be verified before attachment. No retry on an uncertain upload.

### L7 — Build delivery, association and remaining manual action

The upload command exited 0 but did not emit parseable JSON. Reconciled via App Store Connect without repeating delivery: exactly one iOS 1.3.2 (5) build appeared, ID `e5b7462e-c863-4ece-a113-97beded48882`, `VALID`, unexpired and `APP_STORE_ELIGIBLE`. The draft had no associated build, the scoped relationship PATCH returned HTTP 204, and both relationship and expanded build readbacks confirmed the exact build. Draft remains `PREPARE_FOR_SUBMISSION`, `MANUAL`; no review submission exists.

App Store Connect reports `MISSING_EXPORT_COMPLIANCE` for both build beta states, no encryption declaration relationship, and `usesNonExemptEncryption` unset. This is a separate manual compliance declaration: in Distribution → iOS 1.3.2 → Build 5, use Manage next to the build, or provide approved documentation if Apple requests it. No declaration was made and no App Review submission or release was performed.

### L8 — Local technical review and delivery

The scoped Apple metadata commit `55ca0ba` and the version/settings plus isolated fixture commit `38804db` both received candidate-specific consent and were reviewed independently. Each reached approved state and returned an exact `gentle-ai.review-acknowledged/v1` envelope with burned authority. No blocking corrections; local technical review is not an Apple App Review submission or release approval. Local commits only; no Git push.
