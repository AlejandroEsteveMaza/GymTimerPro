# RepBuzz iOS monetization maintenance
Branch `feat/repbuzz-monetization`, baseline `5cde3b1`; isolated worktree; local delivery only.
Forecast: roughly 700 authored lines across two independently reviewable StoreKit and paywall units plus QA. Checks: offline Swift regressions, Xcode simulator/Release, localized resources, and read-only offer metadata.

## Specs

- S1 — “Muestra una prueba gratuita exclusivamente cuando exista una oferta gratuita aplicable al producto y el usuario sea elegible.” Use actual selected-product pricing; exact Spanish/English commercial reference in L1.
- S2 — “No mantengas indefinidamente el mensaje «Loading price...» tras finalizar una consulta fallida.” Distinguish all listed catalog and checkout states; allow dismissal and recovery.
- S3 — “Distingue acceso verificado, ausencia de acceso verificada y estado desconocido.” Reconcile without waiting for catalog; keep stable product identities, idempotency, bounded offline behavior and Settings access for both tiers.
- S4 — “Añade pruebas de regresión contra el código de producción real o adaptadores inyectables del mismo.” Preserve the quota and reset policy; distinguish Xcode, Sandbox and checkout evidence.
- S5 — “Comprueba que sigue activa y que el código actualizado puede reconocer correctamente un canje externo.” GET metadata only; never expose or generate redeemable codes.
- S6 — “No modificar ni cancelar la revisión de 1.3.2 (build 5).” Preserve all restrictions in L1; report readiness honestly, including requested diagnostic states.
- S7 — “Evita que la consulta del periodo de gracia retrase la concesión de acceso Pro cuando ya existe un derecho de pago válido y verificado.”
- S8 — “Corrige la reconciliación durante la transición al periodo de gracia, utilizando exclusivamente evidencia verificada de StoreKit.” “No prolongues el acceso más allá del último vencimiento verificado sin nueva evidencia válida.”
- S9 — “Resuelve el reconocimiento de compras iniciadas antes de un ajuste del reloj y verificadas posteriormente.” “Conserva las protecciones frente a transacciones obsoletas, revocaciones, caducidad y cambios de reloj.”
- S10 — “Añade pruebas de regresión deterministas para cada bloqueo, reproduciendo los fallos antes de corregirlos.” “Ejecuta las pruebas completas de acceso, precios, limitador, localizaciones y compilación Release.”
- S11 — “Repite las pruebas de StoreKit Testing sobre el candidato final, diferenciando checkout real del entorno de pruebas e inyección de derechos de acceso.” “Solicita una revisión técnica independiente centrada en los bloqueos pendientes.”
- S12 — “Si existe un dispositivo y una cuenta Sandbox autorizados, ejecuta el procedimiento documentado, incluyendo compra mensual y anual, prueba elegible, cancelación, restauración, renovación, caducidad y canje externo. Identifica los requisitos que necesiten intervención manual o autorización adicional.”
- S13 — “Autorizar exclusivamente la corrección de los dos bloqueos pendientes de `fa6e919`: procesar los vencimientos y las revocaciones verificadas sin esperar a la consulta del periodo de gracia.”
- S14 — “Añade las dos regresiones correspondientes, aplica una única corrección acotada, ejecuta las pruebas existentes y Release, y valida técnicamente ese cambio.” “Si aparecen nuevos bloqueos críticos, informa de ellos antes de iniciar otra ronda de modificaciones.”
- S15 — “Corrige exclusivamente el nuevo bloqueo reproducido en `937fb5c`, por el que una versión antigua del inventario impide reconocer la gracia válida y firmada de una versión más reciente de la transacción.”

## Tasks

- T1 — S2–S4 — delegated StoreKit writer; independent parallel source surface; `dd06187`, `a256e2a`, `faeca46`; partial, targeted review rejected the bounded correction.
- T2 — S1–S4, S6 — delegated paywall, settings and copy writer; independent parallel source surface; `dd06187`, `faeca46`; partial, eligible-trial and Restore runtime evidence outstanding.
- T3 — S4–S6 — inline QA, actual limiter, read-only offer check, screenshots and report; partial, with three native captures and Sandbox outstanding.
- T4 — S3–S4, S7–S11 — inline correction to the shared entitlement flow and deterministic tests; `193b117`, `fa6e919`; partial, native validation rejected the bounded correction. Risk: items 2/4 (paid-access decisions and asynchronous ordering).
- T5 — S4–S6, S10–S12 — final local QA, independent verification, diagnostic/report readback and authorized Sandbox only; partial, final local checkout passed for both SKUs but critical checks remain.
- T6 — S13–S14 — inline, one StoreKit delivery correction and two regressions; partial: both requested defects verified, new critical regression reported before further edits. Risk: items 2/4 (paid access and asynchronous ordering).
- T7 — S14–S15 — inline, same-ID signed-version grace guard only; source `04c683c`, directed checks and native review complete; real Sandbox proof outstanding. Risk: item 2 (paid access).

## Log

### L1 — User request

# RepBuzz iOS — Corrección del sistema de monetización y paywall

## Contexto

Utiliza como fuente de verdad técnica el informe existente:

`odd/tasks/repbuzz-ios-monetization-analytics-audit.md`

La versión 1.3.2 (build 5) está enviada a revisión. No canceles ni modifiques esa revisión.

Esta tarea consiste en implementar las correcciones prioritarias identificadas en la auditoría, preparando una futura actualización de mantenimiento.

## 1. Corrección del paywall

Inspecciona `PaywallView.swift`, `PaywallContent.swift`, `PurchaseManager.swift` y los recursos de localización correspondientes.

Implementa las siguientes mejoras:

- Comprueba la existencia de una oferta introductoria en el producto seleccionado.
- Comprueba la elegibilidad del usuario mediante StoreKit 2, incluyendo `isEligibleForIntroOffer`.
- Muestra una prueba gratuita exclusivamente cuando exista una oferta gratuita aplicable al producto y el usuario sea elegible.
- Obtén la duración real de la oferta dinámicamente.
- Si no existe oferta, utiliza un CTA de suscripción de pago.
- Si se desconoce la elegibilidad, no prometas gratuidad.
- Muestra el precio, la periodicidad, la renovación y las condiciones aplicables junto al CTA.
- No utilices precios ni duraciones de prueba hardcodeados en producción.
- Actualiza todos los textos cuando el usuario cambie de plan.
- Mantén el plan anual como selección inicial cuando esté disponible.
- Calcula dinámicamente el ahorro anual respecto a doce mensualidades, utilizando precios comparables.

Sustituye el mensaje comercial por una comunicación más precisa.

Referencia española:

Título: Entrena sin límites diarios

Descripción: Continúa tus entrenamientos sin el límite diario de 16 descansos entre series.

Beneficio principal: Descansos entre series ilimitados.

Referencia inglesa:

Title: Train without daily limits

Description: Keep training without the daily limit of 16 inter-set rests.

Main benefit: Unlimited rest starts between sets.

No presentes rutinas, estadísticas o historial como ventajas exclusivas de Pro, puesto que también están disponibles en Free.

Conserva el estilo visual existente y adapta los textos a las 15 localizaciones.

## 2. Estados de carga y recuperación

Implementa estados diferenciados para:

- Cargando productos.
- Productos disponibles.
- Catálogo parcialmente disponible.
- Productos no disponibles.
- Error de conexión.
- Compra en curso.
- Compra pendiente.
- Compra cancelada.
- Compra confirmada.
- Compra fallida.

No mantengas indefinidamente el mensaje «Loading price...» tras finalizar una consulta fallida.

Añade una opción para reintentar la carga.

Una compra pendiente no debe presentarse como una compra fallida.

Evita bloquear indefinidamente el cierre del paywall. Cualquier recuperación de una operación interrumpida debe reconciliar posteriormente el estado real de StoreKit.

## 3. Robustecimiento de StoreKit

Corrige los problemas identificados en el informe de auditoría.

- Separa la carga del catálogo de la reconciliación de derechos de acceso.
- Evita que una consulta lenta de precios retrase innecesariamente la comprobación de una suscripción existente.
- Reconciliación al iniciar la app, regresar al primer plano y recibir actualizaciones de transacciones.
- Trata correctamente la caducidad, renovación, revocación y restauración.
- Garantiza el procesamiento idempotente de transacciones verificadas.
- Revisa el orden de concesión del acceso, reconciliación y `finish()`.
- No concedas Pro por una transacción no verificada.
- Distingue acceso verificado, ausencia de acceso verificada y estado desconocido.
- Define y documenta una política razonable de acceso offline que proteja a los compradores legítimos sin mantener indefinidamente derechos obsoletos.
- No confundas un error de comunicación con la ausencia demostrada de una suscripción.
- Permite actualizar catálogos incompletos u obsoletos.
- Mantén disponibles las opciones de gestionar suscripción y restaurar compras desde Ajustes, tanto para Free como para Pro.

No cambies los identificadores de productos, sus niveles ni sus precios.

## 4. Pruebas

Añade pruebas de regresión contra el código de producción real o adaptadores inyectables del mismo.

Cubre:

- Usuario elegible y no elegible para prueba gratuita.
- Oferta ausente.
- Elegibilidad desconocida.
- Cambio entre mensual y anual.
- Fallos de carga y recuperación.
- Catálogo parcial.
- Compra mensual y anual.
- Compra pendiente y aprobación posterior.
- Cancelación.
- Restauración.
- Renovación.
- Caducidad con la aplicación abierta.
- Reembolso o revocación.
- Reconciliación al regresar al primer plano.
- Conservación del acceso de suscriptores existentes.
- Comportamiento offline.

Revisa las pruebas del limitador: las existentes utilizan un modelo distinto al limitador de producción. Añade cobertura del limitador real sin modificar todavía el límite de 16 descansos ni su política de fechas.

Revisa también que los mecanismos de simulación y depuración no permitan conceder acceso Pro en producción mediante opciones de prueba.

Ejecuta todas las comprobaciones posibles mediante StoreKit Testing.

Si hay una cuenta Sandbox dedicada y autorizada, valida también el checkout mensual y anual contra los productos reales de Apple. Si no está disponible, deja un procedimiento manual exacto.

No confundas una prueba de derechos de acceso con una compra completa mediante el checkout.

## 5. Oferta para microinfluencers

La auditoría identificó una oferta existente para el producto mensual:

- Tres meses gratuitos.
- Sin renovación automática.
- Elegible para suscriptores nuevos o con suscripción caducada.

Comprueba que sigue activa y que el código actualizado puede reconocer correctamente un canje externo.

Prepara las pruebas de canje, restauración y caducidad.

No crees ni distribuyas códigos de producción. No modifiques la oferta existente. No reveles códigos promocionales en informes o logs.

## 6. Restricciones

- No modificar ni cancelar la revisión de 1.3.2 (build 5).
- No subir nuevas compilaciones a App Store Connect.
- No publicar nuevas versiones.
- No modificar precios, productos ni promociones.
- No modificar el límite diario de Free.
- No modificar capturas promocionales, imágenes de iPad, icono ni metadatos ASO.
- No instalar Firebase ni otras herramientas de analítica todavía.
- No crear un backend.
- No realizar compras con dinero real.
- No exponer credenciales.

Utiliza una rama independiente y conserva el trabajo existente.

## 7. Entregable

Implementa los cambios, ejecuta las pruebas y genera:

`odd/tasks/repbuzz-ios-monetization-fix.md`

Documenta archivos modificados, problemas corregidos, pruebas ejecutadas, resultados, capturas de diagnóstico del paywall, limitaciones y acciones manuales pendientes.

Incluye ejemplos visuales del paywall con prueba elegible, sin prueba, carga fallida y compra pendiente.

Registra los commits locales.

No declares la corrección lista para producción si todavía quedan escenarios críticos de compra sin verificar.

Finaliza indicando si la futura actualización puede prepararse para distribución o si necesita comprobaciones adicionales.

### L2 — Baseline and source of truth

Isolated worktree from `5cde3b1`; the prior audit and diagnostic are untracked in the original `feat/repbuzz-aso` checkout and remain untouched. Existing uncommitted changes were not carried into the maintenance branch. Separate StoreKit engine and paywall/localization edit surfaces; parent owns shared integration and git.

### L3 — Apple configuration and QA boundaries

Authorized GETs confirmed that iOS 1.3.2 still reports `WAITING_FOR_REVIEW` and the existing `premium_monthly` offer is active: `FREE_TRIAL`, `THREE_MONTHS`, one period, auto-renew off, `NEW` and `EXPIRED` eligible, no sandbox codes reported. No redeemable values or mutation endpoints were requested. Testing a real redemption remains separate from injecting a verified external transaction in Xcode.

The production-class limiter harness is separate from the pre-existing XCTest model. It asserts the actual backward-day reset as current behavior, preserving the user's instruction not to change dates or quota. This coverage-only change has no production RED requirement; a negative probe checks that the harness does reject a quota regression.

`swiftc GymTimerPro/DailyUsageLimiter.swift Tests/Monetization/DailyUsageLimiterRegression.swift` plus execution passed: 16 starts, 17th blocked, Pro bypass without quota increment, and forward/backward day transitions. An isolated mutation of the free gate (`return true`) failed the new assertion at line 23 (exit 133). Production limiter bytes are unchanged.

### Local StoreKit diagnostics

The opt-in `Tests/Monetization/LocalStoreKitAudit.swift` test source is deliberately outside app and test targets. Copy it into `GymTimerProUITests/` only in a clean disposable checkout, along with a copy of the local `GymTimerPro.storekit` fixture. Set the annual fixture's `displayPrice` to `11.37` in both scratch copies only; every checkout test requires the app to show the sentinel price before tapping. Most scenarios also require a direct local StoreKit seed that reports `.xcode`; the two annual scenarios omit the seed to avoid changing trial history or selection evidence. No live catalog price or checked-in fixture changes. Do not select or reuse a personally signed-in simulator.

```sh
xcodebuild -project "$SCRATCH/checkout/GymTimerPro.xcodeproj" -scheme GymTimerPro \
  -destination "platform=iOS Simulator,id=$ISOLATED_SIMULATOR" \
  -derivedDataPath "$SCRATCH/DerivedData" -resultBundlePath "$SCRATCH/StoreKit.xcresult" \
  -parallel-testing-enabled NO -disableAutomaticPackageResolution \
  -only-testing:GymTimerProUITests/LocalStoreKitAudit CODE_SIGNING_ALLOWED=NO test
```

Independent checks: compare transaction presence, entitlement and UI outcome separately; screenshot attachments are audit-only, never App Store assets. A fixture result cannot establish an Apple Sandbox checkout. Tests around the forced legacy argument additionally verify that `purchase.cachedIsPro=1` does not unlock Pro.

### L4 — Candidate policy and offline checks

- `PurchaseManager.swift` separates the product catalog, single-flight purchase operations and verified access. The paywall passes the SwiftUI scene's StoreKit purchase action into the manager; the manager validates, reconciles and delivers before finishing its own product transactions. `MainTabView.swift` asks for a refresh when entering the foreground or observing an active significant-time change.
- `StoreKitAccessPolicy.swift`: use only verified StoreKit evidence; legacy `purchase.cachedIsPro` is ignored, including as a launch argument. The OS may return verified on-device StoreKit entitlements offline. For indeterminate reads, fallback is only previously verified state in the **current process**, at most 24 hours since that verified observation and never past a signed expiration or verified Apple grace deadline. Unknown is not verified Free. An empty completed nonthrowing StoreKit entitlement sequence reflects the local StoreKit view, not an assertion that the network succeeded. The session does not persist an app-owned entitlement across restart. Reconciliation checks an open app at its grant deadline and refreshes an existing grant to observe local changes before a prior deadline.
- `PaywallView.swift`, `PaywallContent.swift`, `PaywallPricingPolicy.swift`, `SettingsRootView.swift` and 15 localized strings files: selected product terms, verified introductory eligibility, currency/period-checked annual savings, retry, distinct status messages, and management/restore for both tiers. The existing snapshot assertions were aligned with new copy without running their image workflows.
- Engines: 29 entitlement and 21 pricing regressions passed after observed RED. Plain `swiftc` iOS simulator typecheck passed for manager/policy after injecting the purchase scene closure. Verified exactly the Spanish/English commercial reference strings, all 15 language files, and positional parameters for prices and periods. Previously tracked App Store Connect tests passed 41/41 on the baseline and should run again on the candidate. Risk: items 2 and 4 (paid entitlement, persistence boundary and asynchronous StoreKit), and item 3 (terms presented for checkout).
- Candidate App Store Connect suite passed 41/41 with credentials unset. Unsigned generic-device iOS Release compiled with Xcode 27.1 (`CODE_SIGNING_ALLOWED=NO`, no archive or distribution); this verifies compilation, not a signed build or purchase behavior.

### L5 — Independent correction batch

- The independent verifier reproduced stale evidence reviving an expired transaction. The new production-policy regression identified the issue (1/31 failed). The policy now keeps the newest signed date after an access grant expires, refuses older re-grants, and does not upgrade a stale offline grant. The focused run is now 31/31.
- Pending state previously only unlocked the CTA if a same-product approval arrived. An explicit recovery performs entitlement reconciliation without calling purchase and can clear only the local CTA lock; a verified late transaction still reaches the listener. `isPro` from another product no longer displays a pending checkout as confirmed. Added a local XCTest scenario for clearing a simulated unresolved transaction and verifying that recovery does not initiate another payment. Final native evidence and bounded verifier recheck are still pending.
- Rebuilt the corrected candidate with the same unsigned generic-device Release command; `** BUILD SUCCEEDED **`. No signing, archive, or upload.
- Independent recheck: the original stale-reader probe exited 0 and left access `verifiedNoAccess`. The pending retry and corresponding purchase confirmation were checked in source; native proof remains separate.
- Delivery is one coherent monetization slice despite the larger diff: the paywall and Settings consume the new manager contract and cannot compile independently against the previous API. Reverting that work unit reverts the monetization implementation and its tests without touching the 1.3.2 release branch, StoreKit metadata, or the user's other working changes.

### Diagnostic visual reference

These are layout examples (not native screenshot or checkout evidence). Amounts and trial duration are populated from the selected StoreKit product; bracketed values below are placeholders. The X remains available in all four cases.

```text
TRIAL ELIGIBLE                            NO FREE TRIAL (OR NOT YET KNOWN)
┌─────────────────────────────────────┐   ┌─────────────────────────────────────┐
│ Train without daily limits       ×  │   │ Train without daily limits       ×  │
│ Unlimited rest starts between sets. │   │ Unlimited rest starts between sets. │
│ ● Annual    [annual price]/[period] │   │ ○ Annual    [annual price]/[period] │
│ ○ Monthly [monthly price]/[period] │   │ ● Monthly [monthly price]/[period] │
│ [ Start free trial ]                │   │ [ Subscribe ]                       │
│ [Trial period] free, then [price]   │   │ [Price] every [billing period].    │
│ every [period]. Renews unless       │   │ Renews unless canceled.            │
│ canceled.                           │   │                                     │
└─────────────────────────────────────┘   └─────────────────────────────────────┘

PRODUCT LOAD FAILED                       PURCHASE PENDING
┌─────────────────────────────────────┐   ┌─────────────────────────────────────┐
│ Train without daily limits       ×  │   │ Train without daily limits       ×  │
│ Connection error                    │   │ Selected plan: [plan]               │
│ [ Retry product load ]              │   │ [ Subscribe ] disabled             │
│ [ Subscribe ] disabled              │   │ Purchase pending. Access will       │
│ No missing or fabricated price.     │   │ update after approval.              │
│                                     │   │ [ Retry reconciliation ]          │
└─────────────────────────────────────┘   └─────────────────────────────────────┘
```

### L6 — Native StoreKit progress

The initial compiled simulator suite stopped before checkout: all six cases hit `StoreKitError.notEntitled` while the test runner attempted its local preflight transaction on a cold simulator. There was no attempted payment from the paywall and no diagnostic PNG from that run. The corrected candidate is running one bounded setup retry after establishing the target app's local context. No Sandbox account was used.

The corrected native suite passed **5/7** cases in StoreKit Testing: monthly checkout with the fixture-only annual price visible before payment; rejected payment (no transaction/access); Ask to Buy pending then approval; pending recovery after dismiss/reopen with no replayed transaction; and verified external monthly update, renewal, foreground expiry and refund. All ran on an isolated simulator. One setup probe for catalog failure still failed before exercising product loading, and the annual case stopped before the CTA when it could not see eligible-trial terms. The latter was not evidence of failed annual payment. A targeted follow-up uses fresh history, avoids the preflight purchase in the cases where it would change eligibility or impede setup, and also exercises cancellation and Restore.

Observed captures (fixture prices, not App Store pricing): [paid terms without trial](monetization-fix-assets/paywall-no-trial.png) and [pending purchase](monetization-fix-assets/paywall-pending.png).

### L7 — Additional in-scope review findings

Native review of `dd06187` reached `escalated` because the provider could not prove the clock's causal regression; it did not approve the candidate or offer a native correction slot. It corroborated a lagging entitlement index after verified checkout and a missing retry after an indeterminate grace lookup. These were handled as separate authorized maintenance work, not a replay of that review.

- A deterministically reproduced second empty read removed a directly verified grant (1/33 RED). A session-only bridge preserves the verified transaction for up to 30 seconds, never past signed expiry, and stops bridging once the transaction appears in the current-entitlement inventory. Revocation still removes access immediately. This is not a permanent cache or a substitute for subsequent StoreKit evidence.
- Unknown entitlement reads can retry after 2, 5 and 10 seconds, without assuming grace or granting access beyond verified dates. Foreground/significant clock correction discards cached grants before asking StoreKit to reconcile against rebased time. A local clock correction cannot directly resurrect access; it requires fresh verified StoreKit evidence.
- Catalog recovery automation now checks that checkout becomes enabled after retry, not merely that the CTA exists.
- The candidate after these changes passed **37/37** entitlement regressions, `git diff --check`, and another unsigned generic-device Release build. The in-flight native fixture used the preceding source snapshot; any pass from it must be reported with that boundary.
- A new independent probe showed a buffered pre-correction update could still bypass the intended fresh read (1/38 RED). Clock rebasing now rotates a reconciliation generation, discards buffered grants, rejects an outdated in-flight snapshot before applying its result, and requires a fresh StoreKit snapshot instead of a buffered grant. Verified terminal evidence can still remove access. Focused suite 38/38 and iOS policy/manager typecheck pass.
- The final clock-generation candidate also passed the unsigned generic-device Release build.
- The final independent recheck passed 3/3 for clock rebase freshness. It also read the manager's generation change and the rule that a still-valid verified transaction with no grant is left unfinished, allowing later reconciliation.

### L8 — StoreKit Testing and bounded review correction

- The targeted run before the clock-generation correction passed the initial catalog failure case; its original post-retry assertion was weak. It did not establish cancellation (local preflight error), Restore (Settings selector not reached), or eligible trial (trial terms never appeared; no checkout attempted in that case).
- With the source from `a256e2a`, the focused simulator run passed 4/4: annual checkout without requiring an introductory offer, monthly checkout, catalog failure and recovery to an enabled CTA, and Ask to Buy pending then approval. The monthly run verifies the SKU and captured paid copy, not a production account's trial eligibility. [Catalog failure](monetization-fix-assets/paywall-load-failed.png) is the third observed diagnostic; there is no verified eligible-trial PNG.
- Review of `a256e2a` corroborated five findings grouped into three behaviors: the chosen SKU could change on retry, checkout after a clock correction could discard a verified purchase from the new generation, and an entitlement read straddling expiry could miss grace. The bounded correction captures the explicit plan tap, keeps verified current-generation checkout separate from queued pre-correction evidence, preflights grace close to paid expiry, and retakes snapshots that crossed a deadline. Access remains capped by verified dates; if StoreKit cannot establish grace at the boundary, a temporary Free interval is still possible while retrying. No unsigned grace is assumed.
- Focused candidate checks passed: 22 pricing, 41 entitlement, iOS manager typecheck, whitespace check and an unsigned generic-device Release build. The corrected-source StoreKit Testing run returned 2/4 (exit 65): annual checkout and catalog recovery passed. The two monthly cases stopped before the tested action because the harness did not find the starting Free badge. That assertion did not establish whether the app actually displayed Pro or what evidence it saw. The earlier monthly/renewal/refund passes apply only to the earlier source snapshots; this is not a reproduced monthly payment failure.
- A new isolated simulator passed the monthly checkout scenario. The external monthly renewal/revocation case still stopped in the local off-device preflight with `unknown`, before the scenario executed. These results precede the final change below; none are Apple Sandbox or live billing evidence.
- The independent checker caught a second deadline path: an unresolved grace lookup discarded the expiry timestamp along with the unresolved access evidence. The new regression reproduced this (1/43 RED). Unresolved reads now retain the signed date separately for scheduling only. A scan that crossed it retakes the read, and unresolved grace can consume a bounded retry even if a different plan still provides Pro. The timestamp alone grants nothing. Focused proof: 43/43 and iOS policy/manager typecheck passed. Final Release and the verification recheck are separate.
- The unsigned generic-device Release build of this deadline correction also passed (`release-grace-boundary.log`). No archive, signing or upload was performed.
- The independent same-blocker recheck passed 4/4; it confirmed the unresolved boundary is retained only for scheduling and the already-expired read does not loop. The manager's retry wiring was source-checked, not exercised against live StoreKit.

### L9 — Delivery verdict: additional checks required

The local source commits are `dd06187` (pricing, access, recovery, Settings and locales), `a256e2a` (propagation, grace retries and clock freshness) and `faeca46` (plan intent and grace-boundary reread). No push or release. The working candidate is not approved for distribution.

- Gentle AI review `review-e1ed404bb15f79b9` stopped as `escalated` after its one bounded correction. The targeted validator accepted the selected-plan fix and expiry-crossing reread. It did not accept the remaining grace interruption or checkout started before a clock rebase and verified afterward. It also found that the proactive grace lookup can delay an otherwise valid paid grant during the final 20 seconds of a paid period. These are source findings, not reproduced Apple Sandbox failures. No native approval or acknowledgement was issued. A future correction must publish an already-verified paid grant without waiting for grace lookup, confirm how checkout spanning a clock rebase is handled, and never extend access past the last verified deadline.
- The latest source passed **43 entitlement**, **22 pricing**, iOS typechecking, whitespace checks and an unsigned Release build. The Free limiter, checked-in StoreKit file, project settings and ASO copy match `5cde3b1`. Prior runs also passed the actual 16-rest limiter, all 15 locale checks and 41 credential-free App Store Connect tests.
- Annual and monthly checkout were observed in local StoreKit Testing on the preceding correction snapshot. Pending approval, no-replay recovery, rejection, renewal and revocation also passed on earlier snapshots, not the last committed source. The eligible-trial case did not reach checkout or provide a diagnostic PNG; the layout example above is not a simulator capture. Cancellation and Restore did not reach verified end-to-end outcomes. Apple Sandbox checkout and external offer redemption were not run.
- Do not distribute until the StoreKit review blockers are resolved and a dedicated Sandbox device/account passes the runbook below, including cancellation, restore, grace/expiry and external redemption. No production purchase, version change, App Store asset edit, code creation or distribution was performed. The authorized read-only check showed 1.3.2 waiting for review; this work did not alter that submission.

### QA runbook — Sandbox checkout and external redemption (manual)

No dedicated Sandbox account or device session was supplied for this maintenance task. Use a separate test iPhone and an authorized Sandbox Apple Account. Do not select or upload the 1.3.2 review build for this work.

1. In Xcode **Edit Scheme → Run → Options → StoreKit Configuration**, pick **None** for Apple Sandbox (not the bundled `.storekit`). Run a development-signed build on the test iPhone. On that phone, sign in under **Settings → Developer → Sandbox Apple Account** and verify the sandbox environment and intended storefront before confirming any purchase. If the purchase sheet isn't clearly a test environment, cancel it.
2. With two clean Sandbox testers, select monthly and annual separately. Verify store-confirmed plan, selected-plan terms/eligibility, transaction verification and a Pro badge, both without restarting and after relaunch. Check that the already exhausted Free quota permits another rest. For an ineligible account, verify paid terms with no promise of a free trial. Test Spain and US wherever dedicated storefront accounts are available.
3. Cancel the confirmation sheet; verify no purchase and usable paywall. Try an interrupted purchase on a dedicated tester via **App Store Connect → Users and Access → Sandbox → Interrupt Purchases for This Tester**; re-open or foreground after resolving and verify entitlement. Record a Sandbox interruption separately from a card rejection. For local declined/pending cases, use Xcode StoreKit Testing error simulation and Ask to Buy, then check approval and reconciliation.
4. With an active Sandbox entitlement, remove only the test installation, reinstall with the same test account, and verify startup access and Settings → Restore. Accelerate renewal using the tester's **Subscription Renewal Rate**. Verify renewal preserves Pro, cancellation of future renewal preserves it until the effective end, and expiry/revocation removes it without requiring a restart. Disconnect/reconnect the test device to verify the documented offline window and that a transient failure isn't reported as verified Free.
5. In a separate authorized test setup, use a **Sandbox-only** code for a new/expired Sandbox tester (current offer inventory reports zero). Redeem outside the app with Apple's Sandbox redemption controls; verify the existing monthly product and no auto-renew transition, first launch and already-open/foreground reconciliation, restore after reinstall, and eventual expiry. Use an accelerated or forced Xcode expiry separately from Sandbox evidence. Never create or distribute a production code to verify the maintenance build and do not include code strings in captures or logs.
6. On an authorized Sandbox setup where billing grace is already enabled and a test renewal can enter it, verify Pro while the paid deadline is valid, then verify the signed grace deadline and expiry on the same account. If StoreKit cannot return a verified grace deadline, it must not grant access beyond the last verified date. Record the scenario as unverified if the existing test configuration cannot produce it; do not change production grace, prices or offers to run this check.

Apple reference: [Sandbox tester settings](https://developer.apple.com/help/app-store-connect/test-in-app-purchases/manage-sandbox-apple-account-settings/) and [subscription offer codes](https://developer.apple.com/help/app-store-connect/manage-subscriptions/set-up-subscription-offer-codes/).

### L10 — User request, 2026-12-15

 # RepBuzz iOS — Cierre de bloqueos de monetización StoreKit

Continúa el trabajo existente en `feat/repbuzz-monetization`, utilizando como fuente de verdad:

`odd/tasks/repbuzz-ios-monetization-fix.md`

No reinicies la implementación ni repitas las correcciones ya realizadas.

## Objetivo

Resolver los bloqueos de StoreKit identificados en la última revisión técnica y preparar el candidato final para las pruebas de Apple Sandbox.

## Tareas

1. Evita que la consulta del periodo de gracia retrase la concesión de acceso Pro cuando ya existe un derecho de pago válido y verificado.
2. Corrige la reconciliación durante la transición al periodo de gracia, utilizando exclusivamente evidencia verificada de StoreKit.
3. Resuelve el reconocimiento de compras iniciadas antes de un ajuste del reloj y verificadas posteriormente.
4. Conserva las protecciones frente a transacciones obsoletas, revocaciones, caducidad y cambios de reloj.
5. No prolongues el acceso más allá del último vencimiento verificado sin nueva evidencia válida.
6. Añade pruebas de regresión deterministas para cada bloqueo, reproduciendo los fallos antes de corregirlos.
7. Ejecuta las pruebas completas de acceso, precios, limitador, localizaciones y compilación Release.
8. Repite las pruebas de StoreKit Testing sobre el candidato final, diferenciando checkout real del entorno de pruebas e inyección de derechos de acceso.
9. Solicita una revisión técnica independiente centrada en los bloqueos pendientes.
10. Si existe un dispositivo y una cuenta Sandbox autorizados, ejecuta el procedimiento documentado, incluyendo compra mensual y anual, prueba elegible, cancelación, restauración, renovación, caducidad y canje externo. Identifica los requisitos que necesiten intervención manual o autorización adicional.

## Restricciones

- No modificar ni cancelar la revisión existente de la versión 1.3.2 (build 5).
- No subir compilaciones ni publicar versiones.
- No modificar precios, productos, promociones ni límite Free.
- No modificar ASO, iconos ni capturas promocionales.
- No instalar Firebase ni crear un backend.
- No generar códigos promocionales de producción.
- No realizar compras con dinero real.

## Entregable

Actualiza `odd/tasks/repbuzz-ios-monetization-fix.md` con los commits, regresiones, resultados de revisión, capturas de diagnóstico y pruebas pendientes.

Distingue las pruebas ejecutadas sobre el candidato final de aquellas ejecutadas sobre versiones anteriores.

No declares la actualización lista para distribución mientras persistan bloqueos técnicos o falten comprobaciones críticas de compra y acceso.

### L11 — Closure candidate and deterministic checks

- Baseline `4281a5a`, unchanged branch and existing implementation. The regression harness went RED on three assertions (3/49): a near-expiry paid transaction waiting on grace, a late grace read restoring removed inventory, and a just-verified checkout sharing the buffered-listener restriction after a clock rebase.
- The inventory pass applies the signed paid deadline and publishes it before any subscription-status await. The per-transaction grace lookup is asynchronous, bound to the current inventory, transaction version and clock generation. Only verified matching StoreKit transaction and renewal evidence may extend the paid deadline. Paid-only observations of the same transaction do not erase already-verified grace. An unresolved status with no signed grace date remains unknown at the paid deadline; a bounded retry does not extend access on its own.
- A selected-product `.success(.verified(...))` result is a new observation when it arrives, regardless of when the sheet opened. It follows the existing bounded propagation bridge and delivery deduplication rather than being treated as an older buffered listener event. Terminal evidence still invalidates immediately; the clock rebase still clears old snapshots, pending updates and grace reads.
- Candidate checks: production-policy entitlement suite **51/51**, pricing suite **22/22**, production limiter (16 starts/17th blocked, Pro bypass, both date transitions), iOS policy/manager typecheck, and whitespace check passed. All **15 localizations** passed plist lint, presence and format signatures for the 20 changed monetization keys. `git diff --exit-code 4281a5a` on localized resources, limiter, StoreKit fixture, project settings and ASO source showed no change.
- Release and full StoreKit Testing are running on the current source, not the previous correction. No authorized Sandbox device/account was supplied; the existing runbook and external redemption authorization boundary remain in force.

### L12 — Closure run: Xcode 27.1 / iOS 27.1

- Unsigned generic-device Release passed, exit 0. The StoreKit UI suite ran the two candidate production source files from L11 byte-for-byte, with a scratch-only StoreKit test catalog (`premium_yearly` sentinel `$11.37`); it did not use an Apple Sandbox account. The full audit exited 65 with 5 passed, 4 failed and 1 skipped.
- **UI checkout:** Ask to Buy approval granted Pro; pending recovery replayed no payment; a simulated denial granted no Pro and left no transactions. The immediate annual checkout skipped before tapping because it could not see the local sentinel. The monthly eligibility flow stopped before tapping at its initial Free-state assertion. Neither run establishes a failed payment. Cancellation tapped the CTA but did not observe the expected cancellation message. Restore did not reach the Settings control. Eligible trial did not produce visible trial terms before checkout. Catalog failure and retry passed.
- **Direct local entitlement injection:** The Xcode-only off-device transaction scenario passed renewal, expiry and refunded access removal. This is not a UI checkout, Apple Sandbox order, or external offer-code redemption. The suite did not create an Apple-verified billing grace period.
- [Catalog failure](monetization-fix-assets/paywall-closure-catalog.png) and [pending purchase](monetization-fix-assets/paywall-closure-pending.png) are real diagnostic captures from this run. The older captures remain historical. The annual and monthly SKU-only checks run separately with a verified `.xcode` seed, require a clean transaction inventory before tapping, and require a new transaction for the intended SKU after checkout.

### L13 — Independent review and correction batch

- Independent verification against `4281a5a` confirmed paid access was published before a suspended status lookup. The controlled status probes then reproduced three regressions on L11/L12: status revocation was missed during verified grace, conclusive expiry remained unknown, and a delayed empty inventory read could replay a directly verified checkout after its 30-second bridge. The review did not use an Apple device or claim approval.
- One bounded correction keeps status reads active during grace, accepts verified conclusive expiry/revocation for matching evidence, and ignores a repeated unindexed signed observation after its first delivery. Dropping stale grant evidence does not discard verified terminal changes. Unresolved status remains bounded and does not grant access.
- The replay regression went RED (1/52) before the correction. The status polling, terminal revocation with lagging inventory and resolved-expiry cases are now tracked regressions. All **55/55** entitlement checks and the iOS policy/manager typecheck passed after correction. The independent recheck and a new Release/full StoreKit run are separate; the results in L12 apply only to the pre-correction source.
- The independent same-blocker recheck passed **19/19**, using the production policy and current manager status methods with a controllable status feed. It verified status-only revocation with lagging inventory, the distinction between verified ended access and unverified unknown, and the 30-second bridge cutoff after clock rebase. No native StoreKit session was part of this recheck. Pricing, limiter, locale lint and protected-file comparison also passed again after correction.

### L14 — `193b117`, then one bounded native correction

- The narrow L11-source checkout rerun confirmed neither payment: annual stopped during `.xcode` preflight (`unknown`), and monthly stopped at the initial Free badge assertion. Neither reached the CTA.
- The **`193b117` source** passed unsigned Release. Its 12-case fixture returned exit 65 (**5 pass / 6 fail / 1 skip**). Immediate monthly UI checkout after clearing a verified `.xcode` seed passed; annual Ask to Buy approval, catalog retry, payment denial and separately injected renewal/expiry/refund passed. Immediate annual, trial terms, cancellation, pending recovery and Restore lacked confirmation on this source. Ineligible monthly did not reach checkout. See the runbook for the remaining conditions.
- Native review `review-a8fdc00d75f36dd8` corroborated one new gap under three lenses: a listener delivery after paid expiry might have signed grace even though current inventory has not indexed it. The bounded correction resolves status for that expired verified delivery, using the same verification helper as the nonblocking inventory grace read. It never waits on status to deliver verified unexpired paid access. Grace may seed the existing bridge only up to the earlier of the signed grace deadline and the 30-second index window; replay and stale-generation protections still apply.
- That regression ran **2/58 RED** (grant and shorter signed deadline); after the correction all **58/58** and iOS policy/manager typecheck passed. Native validation and final-source runtime checks are separate from all earlier runs.

### L15 — Review outcome on `fa6e919`

- Provider lineage `review-a8fdc00d75f36dd8` ended **escalated**, not approved. Targeted validation accepted the bounded signed grace bridge for an unindexed transaction but rejected the correction because the serial update listener can suspend on that grace lookup and wait before processing a later verified revocation or upgrade. The one correction was consumed; no acknowledgement, release, or successor review was initiated.
- A separate deterministic scratch control identified another delivery-order limitation: if an unresolved grace lookup drops the newer paid-expiry evidence, a lagging snapshot can preserve the older signed deadline. The production-policy probe printed `Signed expiry omitted: verifiedAccess; signed expiry reconciled: verifiedNoAccess`. This is a controlled comparison of the two evidence paths, not a live StoreKit result. The admitted native validation lists the serial listener issue; the scratch control is separate.
- The remaining design requirement is to publish and order paid/terminal evidence synchronously, then resolve grace separately so it cannot block a later terminal event; apply grace only to the same current evidence and within the existing verified limits. Do not distribute or submit this candidate with the known blockers.
- Final-source deterministic rerun: **58/58 access**, **22/22 pricing**, production limiter, locale lint and unchanged-file checks passed. Do not infer native runtime or release approval from those passes. The fresh simulator and Release rerun for `fa6e919` are separate from the `193b117` evidence.

### L16 — Final-source runtime results and distribution decision

The **`fa6e919` source** passed unsigned generic-device Release (exit 0). Both Swift app sources and the compiled audit harness matched the repository byte-for-byte; the fixture-only annual sentinel was not a price change in the repository or on Apple. The full `LocalStoreKitAudit` command above (Xcode 27.1, fresh iOS 27.1 simulator) exited 65 with **7 passed, 4 failed, 1 skipped**.

| Check | `fa6e919` outcome |
|---|---|
| Annual and monthly checkout with verified local preflight | Both passed. The `.xcode` seed was cleared, the UI selected the intended product, and a new matching transaction and Pro access were observed after tapping. This is checkout in Xcode's StoreKit environment, not Apple Sandbox or a live charge. |
| Pending approval, pending recovery and decline | Passed. Approval granted Pro, recovery did not replay payment, and decline granted no Pro. |
| Catalog failure and retry | Passed. See [final catalog diagnostic](monetization-fix-assets/paywall-final-catalog.png) and [final pending diagnostic](monetization-fix-assets/paywall-final-pending.png). Earlier captures are labeled with their preceding runs. |
| Direct Xcode transactions | Passed: renewal, expiry, refund and access removal. This is direct `.xcode` injection, distinct from UI checkout, billing grace and offer-code redemption. |
| Annual without seed | Skipped before tapping because the local price sentinel was absent. The protected annual checkout above passed. |
| Eligible annual and ineligible monthly | Failed before checkout: the trial terms and initial Free badge, respectively, were not observed. No eligible-trial PNG. |
| Cancellation and Restore | Cancellation tapped checkout but did not show the expected cancellation message. Restore did not reach the Settings control. Neither is verified. |

**Do not distribute.** The independent recheck in L13 cleared its three earlier findings, but the later native validation of `fa6e919` rejected the serial-listener regression in L15. The final simulator suite did not reproduce a verified billing-grace transition or refute that finding. The bounded review correction is exhausted. For the next maintenance pass, separate delivery of signed paid and terminal evidence from the optional grace await before repeating technical and runtime checks.

No authorized device or Sandbox tester was supplied. The remaining real-store checks require a development-signed install on a dedicated iPhone, authorized Sandbox accounts in the appropriate eligibility states, and a separately authorized Sandbox-only redemption path. Run steps 1–6 above before distribution; do not generate or distribute production codes. No push, archive, signing, upload, publish, actual payment, live Apple mutation or 1.3.2 submission change was performed.

### L17 — User authorization for one scoped correction

Vamos a cerrar el trabajo de monetización existente en `feat/repbuzz-monetization`.

Autorizar exclusivamente la corrección de los dos bloqueos pendientes de `fa6e919`: procesar los vencimientos y las revocaciones verificadas sin esperar a la consulta del periodo de gracia.

Añade las dos regresiones correspondientes, aplica una única corrección acotada, ejecuta las pruebas existentes y Release, y valida técnicamente ese cambio.

No amplíes el alcance, no realices nuevas auditorías generales ni refactorizaciones innecesarias.

Si aparecen nuevos bloqueos críticos, informa de ellos antes de iniciar otra ronda de modificaciones.

Deja los cambios en un commit local y actualiza el informe existente.

Cuando termines, indica si podemos pasar a Apple Sandbox y qué pasos exactos debo realizar personalmente.

No hagas push, integración, subida ni publicación. Mantén intacta la revisión de la versión 1.3.2 y no modifiques ASO, precios, promociones ni funcionalidades.

### L18 — Scoped terminal-delivery correction

- Baseline `234795a` (`fa6e919` production source). Two deterministic regressions with a suspended grace lookup went RED (**2/60**): the lagging inventory could retain the older expiry, and a later terminal event could not take effect until the lookup returned.
- The expired listener delivery now records the verified paid expiry and its signed order synchronously, then starts a deduplicated grace lookup without joining it on the listener. A verified revocation can invalidate access while that lookup is suspended. The grace result is still independently verified and rejected after cancellation, clock rebase, or a stale signed version. The unindexed grant keeps the earlier of the verified grace deadline or the existing 30-second bridge.
- After the one authorized correction: **60/60** access, **22/22** pricing, production limiter, 15 locale lint checks, iOS typecheck and whitespace check passed. The protected locales, limiter, StoreKit catalog, project/version settings and ASO source match the baseline. Independent verification and final-source unsigned Release / local StoreKit Testing are tracked separately.

### L19 — Independent validation: new blocker, no second correction

- Independent controlled probes confirmed both S13 ordering fixes before grace returned. The baseline passed **12/15**; the corrected candidate passed **14/15**. The parent compared both files byte-for-byte and reproduced the same candidate failure independently of the verification process. The candidate typecheck passed. These were deterministic Swift tests, not live StoreKit.
- **New critical regression:** when the entitlement index already holds an older signed version of the same transaction ID, the new delivery's verified grace is rejected. At time `300`, older paid evidence (signed `180`, expiry `400`) lagged behind a newer signed delivery (signed `250`, paid expiry `295`) with verified grace until `310`. Baseline granted access until `310`; candidate returned `unknown` with no deadline. The original signed-expiry improvement correctly removes the outdated paid entitlement; the remaining issue is accepting the newer verified grace without accepting the older grant.
- As requested, no second source correction or further audit was started. Do not advance to Apple Sandbox sign-off or distribution on this candidate. The existing Sandbox runbook remains the applicable next procedure after a separately authorized fix and revalidation. Build and simulator results cannot override this blocker.

### L20 — Final-source checks and Sandbox handoff

- The unsigned generic-device Release command completed with **exit 0** (`BUILD SUCCEEDED`). The unchanged `LocalStoreKitAudit` harness ran on a new iOS 27.1 simulator with the two candidate production files verified byte-for-byte, the existing scheme, and no Sandbox account. The StoreKit test command in the report exited **65: 6 passed, 5 failed, 1 skipped**.
- **UI checkout:** monthly checkout passed in both monthly cases. Annual checkout with verified preflight stopped at the starting Free assertion; the eligible case stopped before terms were shown; the no-preflight variant skipped before tapping when the price sentinel was absent. Annual checkout therefore remains unverified on this commit, despite its earlier pass in L16.
- **Other runtime checks:** approval after pending, simulated decline and catalog retry passed. Cancellation did not show its expected message, pending recovery stopped before checkout at the Free assertion, and Restore did not reach Settings. These observations do not establish production root causes. Direct `.xcode` renewal, expiration and revocation passed; injected evidence is not Apple Sandbox or a live checkout.
- **Sandbox decision: not ready.** Resolve and independently recheck the same-ID signed-grace blocker in L19 before asking the operator to test a release candidate. Then follow runbook steps 1–6: use a development-signed install on a dedicated iPhone with local StoreKit configuration set to `None`, sign in with authorized Sandbox testers, and verify both SKUs, trial eligibility, cancellation, restore, renewal, expiry/revocation and verified grace. External redemption additionally requires an authorized Sandbox-only path. Do not edit the existing 1.3.2 submission, generate production codes, or publish from this task.

### L21 — User authorization for the signed-version fix

Corrige exclusivamente el nuevo bloqueo reproducido en `937fb5c`, por el que una versión antigua del inventario impide reconocer la gracia válida y firmada de una versión más reciente de la transacción.

Utiliza la prueba que ya reproduce el fallo y aplica la corrección mínima necesaria.

Ejecuta las pruebas existentes, Release y la validación técnica dirigida.

No amplíes el alcance, no realices nuevas auditorías generales ni refactorizaciones.

Si aparece otro bloqueo, informa antes de modificar nada más.

Actualiza el informe y guarda los cambios en un commit local.

El objetivo es poder pasar a Apple Sandbox y cerrar esta tarea.

Mantén todas las restricciones anteriores, incluida la revisión de la versión 1.3.2.

### L22 — Same-ID signed-version correction

- Baseline `937fb5c`: the previously recorded independent Swift probe failed **1/15**, and the retained regression failed **1/63**. Same ID `501`: the inventory retained signed `180` / paid expiry `400`; the delivery had signed `250` / paid expiry `295`; verified grace was through `310`. At `300`, the old condition returned `unknown` with no deadline.
- The change is limited to the access policy. A current inventory row for the same product and ID with a strictly older signed date no longer blocks the verified grace delivery. That delivery uses the existing bridge capped by the earlier of the verified grace end and 30 seconds. Another older snapshot does not discard that cap; a matching inventory version can end the bridge. The signed-date high-water mark, revocation guard and clock gate remain unchanged.
- After correction, the recorded probe passed **15/15**, including access through `310` and no revival of older paid access at expiry. Production-policy access checks passed **64/64**, pricing **22/22**, production limiter, 15 locale lint checks and iOS policy/manager typecheck. `PurchaseManager.swift` and all protected catalog, pricing, project/version, locale, ASO and quota files matched the baseline. Independent directed verification, unsigned Release and the existing StoreKit audit run separately.
- Directed independent verification found no new blocker. Its separate long-grace probe went from **8/14 to 14/14**: repeated old rows did not move the original cutoff at `330`; matching inventory confirmed the newer version through the verified `500` deadline; revocation, stale signed results and wrong-product inventory did not grant access. The parent matched the tested source byte-for-byte and reran the probe (**14/14**). This is deterministic policy evidence, not a real StoreKit grace scenario.

### L23 — Final-source Xcode checks and Sandbox handoff

- The unsigned generic-device Release command completed with **exit 0** (`BUILD SUCCEEDED`). The unchanged `LocalStoreKitAudit` harness ran on a fresh iOS 27.1 simulator, using candidate policy bytes and the unchanged manager. The scratch-only price sentinel was the only fixture change. `LocalStoreKitAudit` exited **65: 7 passed, 4 failed, 1 skipped**.
- **Passed on this source:** monthly and annual checkout with a verified local preflight, ineligible monthly checkout, catalog retry, payment denial and pending recovery. Direct `.xcode` renewal, expiry and refund also passed; that test injects verified transactions and does not prove signed grace during same-ID inventory lag.
- **Not established on this source:** eligible annual trial terms, cancellation and pending approval (initial Free badge not found), and Restore (Settings not reached). Annual without preflight skipped before tapping when the sentinel was absent. The observed failures are not attributed to this narrow patch without causal evidence.
- The same-ID blocker is closed in deterministic and independently directed checks. This candidate may enter **Apple Sandbox validation**, not distribution. Use the existing manual runbook with a dedicated iPhone and authorized Sandbox tester; explicitly exercise verified grace and post-grace expiry, along with checkout, trial eligibility, cancellation, restore, renewal/revocation and the previously documented Sandbox-only redemption path. No Apple account or submission was accessed by this work.

### L24 — Review closure for `04c683c`

Native review `review-766333addaa72b11` approved the scoped candidate. Its exact acknowledgement succeeded (`gentle-ai.review-acknowledged/v1`, authority consumed). No blockers or correction were opened. One informational finding notes that the retained regression uses a shorter signed deadline than the 30-second bridge. The separate independent long-grace probe verified the original cutoff under repeated stale reads; it remains verification evidence rather than a new source change. This technical outcome is not Sandbox proof or distribution approval.
