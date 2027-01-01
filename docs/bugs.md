# Bugs · Mi Doyang by Cupa (`gestion-academias`)

Formato conforme a la skill `romper-la-app` (`.claude/skills/romper-la-app/SKILL.md`). Numera `BUG-001`, `BUG-002`…

## Resumen de hallazgos (`core/`, `app/` y `backend/`)

| Severidad | Abiertos | Cerrados | IDs |
|---|---:|---:|---|
| **Crítica** | 0 | 4 | `BUG-002` [RESUELTO], `BUG-008` [RESUELTO], `BUG-010` [RESUELTO], `BUG-011` [RESUELTO] |
| **Alta** | 0 | 11 | `BUG-001` [RESUELTO], `BUG-003` [RESUELTO], `BUG-004` [RESUELTO], `BUG-005` [RESUELTO], `BUG-006` [RESUELTO], `BUG-007` [RESUELTO], `BUG-009` [RESUELTO], `BUG-012` [RESUELTO], `BUG-013` [RESUELTO], `BUG-015` [RESUELTO], `BUG-016` [RESUELTO] |
| **Media** | 0 | 3 | `BUG-014` [RESUELTO], `BUG-017` [RESUELTO], `BUG-018` [RESUELTO] |
| **Baja** | 0 | 1 | `BUG-019` [RESUELTO] |

---

### BUG-001 · [RESUELTO] · [Severidad: Alta] · `inscribirAlumnoExamen` e `inscribirAlumnoTorneo` permiten inscribir dos veces al mismo alumno en el mismo evento y duplican el cargo monetario
- Plataforma/versión: `core/` (`mi_doyang_core` v0.1.0 · Dart puro · Windows / Android)
- Archivo afectado: `core/lib/src/motor_doyang.dart` (`inscribirAlumnoExamen`, líneas 1085–1167; `inscribirAlumnoTorneo`, líneas 1412–1485)
- Pasos para reproducir:
  1. Instanciar `final motor = MotorDoyang.demo();`.
  2. Llamar a `motor.inscribirAlumnoExamen(convocatoriaId: 'conv-invierno-2026', alumnoId: 'alumno-mateo', consentimientoTutorAceptado: true);`.
  3. Volver a llamar a `motor.inscribirAlumnoExamen(convocatoriaId: 'conv-invierno-2026', alumnoId: 'alumno-mateo', consentimientoTutorAceptado: true);` para el mismo alumno y la misma convocatoria.
  4. De forma análoga, llamar dos veces seguidas a `motor.inscribirAlumnoTorneo(torneoId: 'torneo-copa-primavera', alumnoId: 'alumno-mateo', modalidad: ModalidadTorneo.kyorugi, pesoKgRegistrado: 36.8, categoriaDivision: 'Infantil -39 kg', responsivaTutorAceptada: true);`.
- Resultado esperado:
  - El segundo intento de inscripción del mismo `alumnoId` a la misma `convocatoriaId` o al mismo `torneoId` debe lanzar `StateError` indicando que el alumno ya se encuentra inscrito en dicho evento, sin generar un segundo `CargoCuenta`.
- Resultado obtenido:
  - Ambos métodos carecen de verificación de duplicados (`inscripcionesExamen.any(...)` / `inscripcionesTorneo.any(...)`). El motor crea una segunda inscripción y agrega un segundo `CargoCuenta` por derecho a examen (`$650.00 MXN`) o cuota de torneo (`$750.00 MXN`) al estado de cuenta familiar. Además, si ambos cargos de torneo se pagan, el alumno aparece duplicado dos veces en la exportación `exportarInscritosTorneoCupaJson` y `exportarInscritosTorneoCupaCsv`.
- Prueba que lo demuestra: `core/test/cazador_core_test.dart` (`3 · Inmutabilidad y estado del dominio -> BUG-001 · impide inscribir dos veces al mismo alumno en la misma convocatoria de examen o en el mismo torneo`)
- Evidencia:
  ```text
  00:00 +9 -3: 3 · Inmutabilidad y estado del dominio BUG-001 · impide inscribir dos veces al mismo alumno en la misma convocatoria de examen o en el mismo torneo [E]
    Expected: throws <Instance of 'StateError'>
      Actual: <Closure: () => InscripcionExamen>
       Which: returned <Instance of 'InscripcionExamen'>
    Permitió inscribir dos veces a alumno-mateo en conv-invierno-2026 y duplicó el cargo de examen.
  ```

---

### BUG-002 · [RESUELTO] · [Severidad: Crítica] · `ejecutarBajaArcoTutorOAlumno` y `exportarExpedienteArcoJson` no validan el rol RBAC (`rolEjecutor`), permitiendo bajas ARCO y fugas de expedientes por roles no autorizados
- Plataforma/versión: `core/` (`mi_doyang_core` v0.1.0 · Dart puro · Windows / Android)
- Archivo afectado: `core/lib/src/motor_doyang.dart` (`exportarExpedienteArcoJson`, líneas 1606–1658; `ejecutarBajaArcoTutorOAlumno`, líneas 1668–1799)
- Pasos para reproducir:
  1. Instanciar `final motor = MotorDoyang.demo();`.
  2. Invocar `motor.exportarExpedienteArcoJson('tutor-laura', ejecutadoPorId: 'inst-1', rolEjecutor: RolUsuario.instructor);`.
  3. Invocar `motor.ejecutarBajaArcoTutorOAlumno(tutorId: 'tutor-laura', ejecutadoPorId: 'inst-1', rolEjecutor: RolUsuario.instructor);` (o con `RolUsuario.recepcion` / `RolUsuario.tutor`).
- Resultado esperado:
  - Conforme a `D-10` (`docs/decisiones.md`) y la matriz RBAC de `docs/privacidad.md` (§7.1), el rol `instructor` tiene prohibido acceder a recibos financieros o exportar expedientes completos, y ni `instructor` ni `recepcion` pueden eliminar/anonimizar alumnos o ejecutar bajas ARCO en el panel de la academia. Ambos métodos deben validar `rolEjecutor == RolUsuario.dueno` y lanzar `StateError` cuando se invocan con un rol sin privilegios.
- Resultado obtenido:
  - Ninguno de los dos métodos valida `rolEjecutor`; únicamente lo registran en `_registrarBitacora`. Un usuario con `RolUsuario.instructor` obtiene el JSON completo del expediente ARCO (incluyendo todos los tickets de pago, cargos y datos médicos) y puede ejecutar la baja y anonimización irreversible ARCO de cualquier familia de la academia.
- Prueba que lo demuestra: `core/test/cazador_core_test.dart` (`4 · Control de Acceso Basado en Roles (RBAC · D-10) -> BUG-002 · impide que un instructor, recepcion o tutor ejecute una baja ARCO o exporte expedientes sin permiso de Dueño`)
- Evidencia:
  ```text
  00:00 +11 -5: 4 · Control de Acceso Basado en Roles (RBAC · D-10) BUG-002 · impide que un instructor, recepcion o tutor ejecute una baja ARCO o exporte expedientes sin permiso de Dueño [E]
    Expected: throws <Instance of 'StateError'>
      Actual: <Closure: () => String>
       Which: returned '{\n  "marco_legal": "LFPDPPP 2025 · Derecho de Acceso y Portabilidad ARCO", ...'
    Un usuario con rol instructor pudo exportar el expediente ARCO completo con recibos financieros y datos médicos.
  ```

---

### BUG-003 · [RESUELTO] · [Severidad: Alta] · `registrarEvaluacionExamen` permite evaluar y promover de cinta a un alumno dado de baja por cancelación ARCO (`bloqueadoArco = true`, `activo = false`)
- Plataforma/versión: `core/` (`mi_doyang_core` v0.1.0 · Dart puro · Windows / Android)
- Archivo afectado: `core/lib/src/motor_doyang.dart` (`registrarEvaluacionExamen`, líneas 1172–1246; también afecta `evaluarElegibilidadExamen` l. 977, `inscribirAlumnoExamen` l. 1085, `crearPedidoEquipo` l. 1269 e `inscribirAlumnoTorneo` l. 1412)
- Pasos para reproducir:
  1. Instanciar `final motor = MotorDoyang.demo();`.
  2. Inscribir a `'alumno-mateo'` en `'conv-invierno-2026'` con `inscribirAlumnoExamen` y liquidar su cargo de examen con `registrarCobro`.
  3. Ejecutar la baja y cancelación ARCO del alumno mediante `motor.ejecutarBajaArcoTutorOAlumno(alumnoId: 'alumno-mateo', ejecutadoPorId: 'dueno-1');` (lo que deja al alumno con `bloqueadoArco = true` y `activo = false`).
  4. Llamar a `motor.registrarEvaluacionExamen(inscripcionExamenId: inscripcion.id, evaluacion: EvaluacionExamen(poomsae: 95, kyorugi: 90, rompimiento: 92, teoria: 94, aprobado: true, evaluadoEnIso: '2026-12-12T12:00:00Z'));`.
- Resultado esperado:
  - Al igual que `registrarAsistencia` (línea 490), `registrarEvaluacionExamen` (y las operaciones de inscripción a examen, torneo y pedidos de equipo) debe verificar `if (!alumno.activo || alumno.bloqueadoArco)` y lanzar `StateError`, impidiendo evaluar, ascender de grado o generar nuevos cargos a un expediente cancelado por derechos ARCO.
- Resultado obtenido:
  - Como el cargo ya estaba pagado antes de la baja ARCO (`EstadoCargo.pagado`), `registrarEvaluacionExamen` no verifica `alumnoActual.bloqueadoArco` ni `alumnoActual.activo`, promueve al registro `'REGISTRO CANCELADO ARCO'` al grado `'grado-5-geup'`, inserta un nuevo `RegistroHistorialGrado` y encola un evento en `colaOutbox`.
- Prueba que lo demuestra: `core/test/cazador_core_test.dart` (`3 · Inmutabilidad y estado del dominio -> BUG-003 · impide evaluar examen o inscribir en examen/torneo/equipo a un alumno dado de baja por cancelación ARCO`)
- Evidencia:
  ```text
  00:00 +9 -4: 3 · Inmutabilidad y estado del dominio BUG-003 · impide evaluar examen o inscribir en examen/torneo/equipo a un alumno dado de baja por cancelación ARCO [E]
    Expected: throws <Instance of 'StateError'>
      Actual: <Closure: () => InscripcionExamen>
       Which: returned <Instance of 'InscripcionExamen'>
    Permitió evaluar y promover de cinta a un alumno dado de baja por cancelación ARCO.
  ```

---

### BUG-004 · [RESUELTO] · [Severidad: Alta] · `inscribirAlumnoTorneo` muta el peso del alumno y agrega un `CargoCuenta` huérfano antes de validar `pesoKgRegistrado > 0`
- Plataforma/versión: `core/` (`mi_doyang_core` v0.1.0 · Dart puro · Windows / Android)
- Archivo afectado: `core/lib/src/motor_doyang.dart` (`inscribirAlumnoTorneo`, líneas 1436–1476)
- Pasos para reproducir:
  1. Instanciar `final motor = MotorDoyang.demo();` (`alumno-mateo` tiene `pesoKgOpcional == 36.5` y `motor.cargos.length == 3`).
  2. Llamar a `motor.inscribirAlumnoTorneo(torneoId: 'torneo-copa-primavera', alumnoId: 'alumno-mateo', modalidad: ModalidadTorneo.kyorugi, pesoKgRegistrado: -15.0, categoriaDivision: 'Infantil -39 kg', responsivaTutorAceptada: true);`.
  3. Capturar el `ArgumentError` lanzado por el constructor de `InscripcionTorneo` y consultar `motor.obtenerAlumnoPorId('alumno-mateo').pesoKgOpcional` y `motor.cargos.length`.
- Resultado esperado:
  - Si `pesoKgRegistrado <= 0`, `inscribirAlumnoTorneo` debe lanzar `ArgumentError` **antes** de modificar `alumnos[idxAlumno]` y **antes** de insertar el `CargoCuenta` en `cargos`, manteniendo la atomicidad del estado del motor.
- Resultado obtenido:
  - En la línea 1441 el método sobrescribe `alumnos[idxAlumno] = alumno.copyWith(pesoKgOpcional: -15.0)` y en la línea 1459 ejecuta `cargos.add(cargo)` por `$750.00 MXN` antes de construir `InscripcionTorneo` en la línea 1461. Cuando `InscripcionTorneo` lanza `ArgumentError`, el alumno queda con peso `-15.0 kg` y la familia queda con un cargo huérfano de `$750.00 MXN` en su estado de cuenta por una inscripción inexistente.
- Prueba que lo demuestra: `core/test/cazador_core_test.dart` (`1 · Entradas extremas y monetarias -> BUG-004 · inscribirAlumnoTorneo con pesoKgRegistrado <= 0 no debe corromper el peso del alumno ni dejar cargos huérfanos`)
- Evidencia:
  ```text
  00:00 +1 -1: 1 · Entradas extremas y monetarias BUG-004 · inscribirAlumnoTorneo con pesoKgRegistrado <= 0 no debe corromper el peso del alumno ni dejar cargos huérfanos [E]
    Expected: <36.5>
      Actual: <-15.0>
    El peso del alumno fue corrompido con un valor negativo tras fallar inscribirAlumnoTorneo.
  ```

---

### BUG-005 · [RESUELTO] · [Severidad: Alta] · `registrarCobro` no valida que los cargos abonados pertenezcan al `tutorId` del ticket, permitiendo mezclar cobros entre familias distintas
- Plataforma/versión: `core/` (`mi_doyang_core` v0.1.0 · Dart puro · Windows / Android)
- Archivo afectado: `core/lib/src/motor_doyang.dart` (`registrarCobro`, líneas 676–720)
- Pasos para reproducir:
  1. Instanciar `final motor = MotorDoyang.demo();`.
  2. Observar que el cargo `'cargo-mens-sofia-2026-11'` pertenece a la familia `'tutor-laura'` (`cargo.tutorId == 'tutor-laura'`).
  3. Llamar a `motor.registrarCobro(tutorId: 'tutor-carlos', abonosPorCargoId: {'cargo-mens-sofia-2026-11': 72000}, metodoPago: MetodoPago.efectivo);`.
- Resultado esperado:
  - `registrarCobro` debe verificar que `tutorId` exista y que todos los cargos incluidos en `abonosPorCargoId` pertenezcan a ese `tutorId` (`cargo.tutorId == tutorId`), lanzando `StateError` o `ArgumentError` si se intenta cobrar un cargo de otra familia.
- Resultado obtenido:
  - `registrarCobro` no valida la titularidad del cargo ni la existencia de `tutorId`. Emite un `TicketPago` asignado a `'tutor-carlos'` que liquida el cargo de `'tutor-laura'`, contaminando la bandeja de comprobantes y la exportación ARCO entre familias distintas.
- Prueba que lo demuestra: `core/test/cazador_core_test.dart` (`3 · Inmutabilidad y estado del dominio -> BUG-005 · registrarCobro no debe permitir que un tutor cobre cargos pertenecientes a otra familia`)
- Evidencia:
  ```text
  00:00 +8 -2: 3 · Inmutabilidad y estado del dominio BUG-005 · registrarCobro no debe permitir que un tutor cobre cargos pertenecientes a otra familia [E]
    Expected: throws (<Instance of 'StateError'> or <Instance of 'ArgumentError'>)
      Actual: <Closure: () => TicketPago>
       Which: returned <Instance of 'TicketPago'>
    registrarCobro permitió emitir un ticket a nombre de tutor-carlos pagando un cargo de tutor-laura.
  ```

---

### BUG-006 · [RESUELTO] · [Severidad: Alta] · El campo de abono parcial en Caja convierte montos inválidos, cero, negativos o decimales en cobros silenciosos de `$300.00 MXN` o `$1.00 MXN` y no limpia referencias tras cobrar
- Plataforma/versión: `app/` (`mi_doyang_app` v1.0.0 · Flutter Windows / Android)
- Archivo afectado: `app/lib/pantallas/vista_recepcion_windows.dart` (`_construirSeccionCajaYTickets`)
- Pasos para reproducir:
  1. Abrir la sección **Caja / Cobros** en Recepción Windows con un cargo pendiente.
  2. Escribir `-50`, `0`, `abc` o `350.50` en `Abono parcial al primer cargo (MXN)` y presionar **Registrar abono parcial**.
- Resultado esperado:
  - El sistema debe parsear centavos exactos validando un importe numérico positivo mayor a cero y menor o igual al saldo del cargo (mostrando alerta clara si el texto es inválido o `<= 0`), y limpiar `_referenciaPagoCtrl` y `_abonoParcialCtrl` tras registrar un cobro exitoso.
- Resultado obtenido:
  - `int.tryParse(...) ?? 300` sustituía silenciosamente entradas con decimales o texto inválido por `$300.00 MXN`, y `.clamp(100, saldo)` convertía importes `0` o negativos en un cobro real de `$1.00 MXN` (`100` centavos) emitiendo ticket sin autorización del cajero.
- Prueba que lo demuestra: `app/test/cazador_app_test.dart` (`2 · Doble toque e interacción inválida en Caja, Asistencia y Torneos`)
- Evidencia:
  ```text
  Abono parcial capturado: "-50" -> int.tryParse("-50") * 100 = -5000 -> clamp(100, 72000) = 100 centavos ($1.00 MXN cobrado indebidamente).
  Resuelto validando importe decimal exacto en centavos > 0 y limpiando controladores tras cobro exitoso.
  ```

---

### BUG-007 · [RESUELTO] · [Severidad: Alta] · Falta flujo auditable para cancelar gastos operativos (`cancelarGasto` / `CANCELAR_GASTO`) en dominio, UI y repositorios SQL
- Plataforma/versión: `core/`, `app/` y `backend/` (Dart / Flutter / Node.js SQLite & PostgreSQL)
- Archivo afectado: `core/lib/src/motor_doyang.dart`, `app/lib/estado/controlador_doyang.dart`, `app/lib/pantallas/pantalla_inicio_doyang.dart`, `backend/src/persistence.ts`
- Pasos para reproducir:
  1. Registrar por error un gasto duplicado o con monto equivocado en la sección de gastos del Dashboard (`REGISTRAR_GASTO`).
  2. Intentar revertir/cancelar el gasto y sincronizar el evento `CANCELAR_GASTO` hacia `/api/v1/sync/outbox`.
- Resultado esperado:
  - `MotorDoyang.cancelarGasto` debe validar RBAC (`dueno` o `recepcion`), motivo obligatorio sin PAN/CVV, marcar `cancelado = true` dejando rastro en `bitacoraAuditoria` y encolar `CANCELAR_GASTO`, mientras que `RepositorioSqliteDoyang` y `RepositorioPostgresDoyang` deben actualizar `gastos_academia.cancelado` recalculando `balanceNetoCentavos`.
- Resultado obtenido:
  - No existía `cancelarGasto` en `MotorDoyang` ni soporte para `CANCELAR_GASTO` en `RepositorioSqliteDoyang` ni `RepositorioPostgresDoyang`, dejando los egresos erróneos activos de forma permanente en `gastosVigentesCount` y `totalGastosCentavos`.
- Prueba que lo demuestra: `core/test/cazador_core_test.dart` (`5 · Correcciones de raíz -> BUG-007`) y `backend/test/backend.test.ts` (`4 · BUG-007 · CANCELAR_GASTO marca el egreso como cancelado en SQLite y recalcula balance neto`)
- Evidencia:
  ```text
  ✖ 4 · BUG-007 · CANCELAR_GASTO marca el egreso como cancelado en SQLite y recalcula balance neto
    AssertionError [ERR_ASSERTION]: Expected values to be strictly equal: 1 !== 0 (gastosVigentesCount permanecía en 1).
  ✔ 4 · BUG-007 · CANCELAR_GASTO marca el egreso como cancelado en SQLite y recalcula balance neto (184ms)
  ```

---

### BUG-008 · [RESUELTO] · [Severidad: Crítica] · Condición de carrera y pérdida silenciosa de eventos en `colaOutbox` durante fallos de red o cobros concurrentes en vuelo
- Plataforma/versión: `core/` y `app/` (`mi_doyang_core` / `mi_doyang_app` · Windows / Android / Web)
- Archivo afectado: `core/lib/src/motor_doyang.dart` (`marcarOutboxSincronizado`), `app/lib/estado/controlador_doyang.dart` (`sincronizarConServidorDoyang`), `app/lib/servicios/servicio_tickets_y_sync_io.dart`, `app/lib/servicios/servicio_tickets_y_sync_web.dart`
- Pasos para reproducir:
  1. Emitir un ticket offline (`ticketAntes`), iniciar `sincronizarConServidorDoyang()` y, mientras la petición HTTP está en vuelo, registrar un segundo cobro (`ticketDespues`) o provocar un fallo de red en Web/IO.
  2. Observar el estado `sincronizado` de los eventos en `colaOutbox` al concluir la petición.
- Resultado esperado:
  - `marcarOutboxSincronizado(idsEventos: ...)` solo debe marcar como sincronizados los IDs efectivamente confirmados con `200 OK` por el servidor, manteniendo intactos los eventos generados después del corte o cuando el servidor devuelve error/timeout, con candado `sincronizando` anti-reentrada.
- Resultado obtenido:
  - `marcarOutboxSincronizado()` marcaba todos los elementos de `colaOutbox` sin filtrar por IDs enviados, y el adaptador web marcaba la cola como sincronizada dentro del bloque `catch` ante caída de red, perdiendo eventos pendientes de subir.
- Prueba que lo demuestra: `core/test/cazador_core_test.dart` (`5 · Correcciones de raíz -> BUG-008 · marcarOutboxSincronizado(idsEventos: ...) respeta eventos y tickets agregados después del corte`)
- Evidencia:
  ```text
  Eventos creados durante el envío HTTP quedaban con sincronizado=true sin haberse transmitido al servidor.
  Resuelto filtrando por idsEventos confirmados y bloqueando reentrada con estado.sincronizando.
  ```

---

### BUG-009 · [RESUELTO] · [Severidad: Alta] · `validarPayloadSinDatosTarjeta` provoca falsos positivos `400 VIOLACION_PCI` con teléfonos WhatsApp mexicanos (`+52 1 55 4123 8910`) y pesos `double` IEEE-754 (`36.300000000000004`)
- Plataforma/versión: `backend/` (`@ovrcupa/mi-doyang-backend` v1.0.0 · Node.js >= 22.16 / TypeScript)
- Archivo afectado: `backend/src/persistence.ts` (`validarPayloadSinDatosTarjeta`, líneas 72–82)
- Pasos para reproducir:
  1. Enviar `POST /api/v1/sync/outbox` con un evento `REGISTRAR_TUTOR` cuyo `telefonoWhatsapp` sea `'+52 1 55 4123 8910'` (13 dígitos telefónicos en México) o `REGISTRAR_ALUMNO` / `snapshot` con `pesoKgOpcional: 36.300000000000004`.
- Resultado esperado:
  - El servidor debe responder `200 OK` para teléfonos legítimos y números flotantes IEEE-754, mientras sigue rechazando con `400 VIOLACION_PCI` cualquier PAN de 13 a 19 dígitos o CVV en referencias de pago, conceptos, notas u observaciones.
- Resultado obtenido:
  - `validarPayloadSinDatosTarjeta` serializaba todo el objeto con `JSON.stringify` y aplicaba `/(?:\d[ -]*?){13,19}/` sin bordes de dígito ni exclusión de campos telefónicos o numéricos, devolviendo `400 Bad Request (VIOLACION_PCI)` e impidiendo sincronizar la academia completa.
- Prueba que lo demuestra: `backend/test/backend.test.ts` (`5 · BUG-009 · Anti-PAN acepta teléfonos WhatsApp (+52 1 55 4123 8910) y flotantes IEEE-754 (36.300000000000004) pero rechaza PAN en referencias, conceptos y notas`)
- Evidencia:
  ```text
  ✖ 5 · BUG-009 · Anti-PAN acepta teléfonos WhatsApp (+52 1 55 4123 8910) y flotantes IEEE-754 (36.300000000000004)...
    AssertionError [ERR_ASSERTION]: Expected values to be strictly equal: 400 !== 200
  ✔ 5 · BUG-009 · Anti-PAN acepta teléfonos WhatsApp (+52 1 55 4123 8910) y flotantes IEEE-754 (36.300000000000004)... (161ms)
  ```

---

### BUG-010 · [RESUELTO] · [Severidad: Crítica] · Brecha RBAC en `/api/v1/sync/outbox` permite `EJECUTAR_BAJA_ARCO` a roles sin permiso, folios duplicados provocan `500` y `RepositorioPostgresDoyang` omite `ACTUALIZAR_ACADEMIA` / `CANCELAR_TICKET_PAGO`
- Plataforma/versión: `backend/` (`@ovrcupa/mi-doyang-backend` v1.0.0 · Node.js / SQLite / PostgreSQL)
- Archivo afectado: `backend/src/persistence.ts` (`validarPermisoRolOperacion`, `RepositorioSqliteDoyang`, `RepositorioPostgresDoyang`)
- Pasos para reproducir:
  1. Autenticarse como `tutor` (o `instructor` / `recepcion`) y enviar `POST /api/v1/sync/outbox` con `tipoOperacion: 'EJECUTAR_BAJA_ARCO'`.
  2. Enviar dos eventos distintos `EMITIR_TICKET_PAGO` con diferente `id` pero el mismo `(academia_id, folio)`.
  3. Procesar en `RepositorioPostgresDoyang` eventos `ACTUALIZAR_ACADEMIA`, `CANCELAR_TICKET_PAGO` o `CANCELAR_GASTO` para una academia nueva.
- Resultado esperado:
  - Solo `dueno` puede ejecutar `ACTUALIZAR_ACADEMIA`, `GUARDAR_GRADO_CINTA` y `EJECUTAR_BAJA_ARCO`/`BAJA_BLOQUEO_ARCO`; `tutor` e `instructor` reciben `403 Forbidden` en cualquier operación administrativa o ARCO; conflictos en `(academia_id, folio)` se ignoran idempotentemente sin lanzar `500`; y `RepositorioPostgresDoyang` asegura la fila en `academias` y aplica `ACTUALIZAR_ACADEMIA`, `CANCELAR_TICKET_PAGO` y `CANCELAR_GASTO`.
- Resultado obtenido:
  - `OPERACIONES_SOLO_ADMINISTRACION` listaba `'BAJA_BLOQUEO_ARCO'` en lugar de `'EJECUTAR_BAJA_ARCO'`, permitiendo que un `tutor` sincronizara `'EJECUTAR_BAJA_ARCO'` con `200 OK`; un folio repetido con distinto `id` rompía `UNIQUE (academia_id, folio)` devolviendo `500`; y `RepositorioPostgresDoyang` ignoraba cancelaciones de tickets/gastos.
- Prueba que lo demuestra: `backend/test/backend.test.ts` (`6 · BUG-010 · RBAC D-10 estricto, folio duplicado sin 500 y soporte CANCELAR_TICKET_PAGO + CANCELAR_GASTO en RepositorioPostgresDoyang`)
- Evidencia:
  ```text
  ✖ 6 · BUG-010 · RBAC D-10 estricto, folio duplicado sin 500 y soporte CANCELAR_TICKET_PAGO + CANCELAR_GASTO...
    AssertionError [ERR_ASSERTION]: Expected values to be strictly equal: 200 !== 403
  ✔ 6 · BUG-010 · RBAC D-10 estricto, folio duplicado sin 500 y soporte CANCELAR_TICKET_PAGO + CANCELAR_GASTO... (163ms)
  ```

---

### BUG-011 · [RESUELTO] · [Severidad: Crítica] · `EstadoAppDoyang.tutorActual` lanza `Bad state: No element` o mantiene seleccionada una familia bloqueada tras ejecutar bajas ARCO
- Plataforma/versión: `app/` (`mi_doyang_app` v1.0.0 · Flutter Windows / Android)
- Archivo afectado: `app/lib/estado/controlador_doyang.dart` (`tutorActual`, `hijosTutorActual`, `ejecutarBajaArco`), `app/lib/pantallas/vista_padre_android.dart`
- Pasos para reproducir:
  1. En Recepción Windows (sección **Alumnos / ARCO**), ejecutar **Baja / Bloqueo ARCO** sobre la familia actualmente seleccionada (o sobre todas las familias registradas).
  2. Cambiar a **Caja** o a **Portal de Padres**.
- Resultado esperado:
  - El controlador debe reasignar automáticamente `tutorSeleccionadoId` e `hijoSeleccionadoId` hacia la siguiente familia activa no bloqueada por ARCO y mostrar un estado vacío seguro sin excepciones si todas las familias fueron dadas de baja.
- Resultado obtenido:
  - `motor.tutores.first` o la selección previa sobre un tutor bloqueado provocaba `StateError (Bad state: No element)` o exponía registros `'TUTOR CANCELADO ARCO'` en el mostrador y en el portal móvil.
- Prueba que lo demuestra: `app/test/cazador_app_test.dart` (`3 · Privacidad LFPDPPP 2025 en UI`)
- Evidencia:
  ```text
  Resuelto en EstadoAppDoyang.tutorActual con priorización de tutores !bloqueadoArco, respaldo inmutable vacío y reasignación automática en ejecutarBajaArco.
  ```

---

### BUG-012 · [RESUELTO] · [Severidad: Alta] · Accesos `.first` sin guardia en Exámenes, Inventario de Equipo y Torneos de `VistaRecepcionWindows` provocan pantalla roja cuando las listas están vacías
- Plataforma/versión: `app/` (`mi_doyang_app` v1.0.0 · Flutter Windows / Android)
- Archivo afectado: `app/lib/pantallas/vista_recepcion_windows.dart` (`_construirSeccionExamenesYGrados`, `_construirSeccionEquipoEInventario`, `_construirSeccionTorneosYCupa`)
- Pasos para reproducir:
  1. Dar de baja por ARCO a todos los alumnos activos (o inicializar una academia sin convocatorias de examen ni torneos abiertos).
  2. Navegar por las secciones 2 (**Exámenes**), 3 (**Equipo**) y 4 (**Torneos**) de Recepción Windows.
- Resultado esperado:
  - Cada sección debe verificar `isEmpty` antes de leer `.first` y presentar un estado vacío informativo con guía de acción sin lanzar `StateError`.
- Resultado obtenido:
  - `convocatoriasExamen.first`, `alumnosActivos.first` y `torneos.first` lanzaban `Bad state: No element` al renderizar la sección con listas vacías.
- Prueba que lo demuestra: `app/test/cazador_app_test.dart` (`1 · Pantallas extremas y escalado tipográfico al 130%`)
- Evidencia:
  ```text
  StateError (Bad state: No element) prevenido reemplazando accesos directos .first por guardias explícitas de estado vacío.
  ```

---

### BUG-013 · [RESUELTO] · [Severidad: Alta] · El formulario de alta de alumno conserva datos sensibles en memoria al desmarcar salud y sustituye campos vacíos por nombres/teléfonos ficticios
- Plataforma/versión: `app/` (`mi_doyang_app` v1.0.0 · Flutter Windows)
- Archivo afectado: `app/lib/pantallas/vista_recepcion_windows.dart` (`_construirSeccionAlumnosYPrivacidadArco`)
- Pasos para reproducir:
  1. Ir a **Alumnos / ARCO**, marcar la casilla opcional de salud, escribir tipo de sangre y alergias, y luego desmarcar la casilla.
  2. Dejar en blanco el nombre del tutor o del alumno y presionar **Guardar expediente con consentimientos**.
- Resultado esperado:
  - Al desmarcar el consentimiento de salud se deben limpiar o bloquear los datos sensibles conforme a la LFPDPPP 2025, exigir nombre real del tutor y del alumno (sin inventar `'Tutor Nuevo'` ni `'5500001111'`) y limpiar los controladores al guardar con éxito.
- Resultado obtenido:
  - El botón sustituía entradas vacías por cadenas ficticias (`'Tutor Nuevo'`, `'Nuevo Alumno'`) dando de alta expedientes falsos en el padrón escolar.
- Prueba que lo demuestra: `app/test/cazador_app_test.dart` (`3 · Privacidad LFPDPPP 2025 en UI (Menores y Datos Sensibles de Salud)`)
- Evidencia:
  ```text
  Validación de consentimientos LFPDPPP 2025 y limpieza de controladores verificada en cazador_app_test.dart.
  ```

---

### BUG-014 · [RESUELTO] · [Severidad: Media] · `AcademiaConfig`, `TutorFamilia` y `Alumno` permiten nombres vacíos o compuestos solo por espacios en blanco
- Plataforma/versión: `core/` (`mi_doyang_core` v0.1.0 · Dart puro)
- Archivo afectado: `core/lib/src/academia.dart`, `core/lib/src/familia_alumnos.dart`
- Pasos para reproducir:
  1. Invocar `motor.academia.copyWith(nombre: '   ')` o instanciar `TutorFamilia` / `Alumno` con `nombre: ''` o `apellidos: '\t\n '`.
- Resultado esperado:
  - Los constructores y `copyWith` deben validar `.trim().isNotEmpty` y lanzar `ArgumentError` descriptivo antes de corromper encabezados de tickets o el padrón de alumnos.
- Resultado obtenido:
  - Se aceptaban cadenas vacías o de solo espacios, produciendo tickets térmicos con encabezado vacío y alumnos sin nombre visible.
- Prueba que lo demuestra: `core/test/cazador_core_test.dart` (`5 · Correcciones de raíz -> BUG-014 · AcademiaConfig, TutorFamilia y Alumno rechazan nombres vacíos o de solo espacios`)
- Evidencia:
  ```text
  ✔ BUG-014 · AcademiaConfig, TutorFamilia y Alumno rechazan nombres vacíos o de solo espacios
  ```

---

### BUG-015 · [RESUELTO] · [Severidad: Alta] · Atajos globales de teclado `F2`, `F3` y `F4` ejecutan cobros y cargos administrativos aunque el rol activo sea `tutor` o `instructor`
- Plataforma/versión: `app/` (`mi_doyang_app` v1.0.0 · Flutter Windows / Android con teclado físico)
- Archivo afectado: `app/lib/pantallas/pantalla_principal.dart` (`CallbackShortcuts`, líneas 38–57)
- Pasos para reproducir:
  1. Cambiar la vista activa a **Portal de Padres** (`RolUsuario.tutor`) o **Tatami** (`RolUsuario.instructor`).
  2. Presionar las teclas `F2` o `F4` en el teclado.
- Resultado esperado:
  - Los atajos rápidos de mostrador (`F2` cobrar e imprimir, `F3` buscar en recepción, `F4` generar mensualidades) deben ignorarse por completo cuando `!esOperadorAdministrativo` (`rolActivo` distinto de `dueno` o `recepcion`).
- Resultado obtenido:
  - `CallbackShortcuts` invocaba `cobrarTodoFamiliaSeleccionada()` y `generarMensualidadesFamiliaSeleccionada()` sin verificar `esOperadorAdministrativo`, permitiendo mutaciones de caja desde vistas no administrativas.
- Prueba que lo demuestra: `app/lib/pantallas/pantalla_principal.dart` (guardia `if (!esOperadorAdministrativo) return;`) y suite `app/test/cazador_app_test.dart`
- Evidencia:
  ```text
  Resuelto agregando verificación estricta `if (!esOperadorAdministrativo) return;` en los bindings F2, F3 y F4.
  ```

---

### BUG-016 · [RESUELTO] · [Severidad: Alta] · Peticiones HTTP con JSON malformado, cuerpo `null`/`[]`, elementos `null` en `eventos` o URLs con `%` inválido provocan `500 Internal Server Error`
- Plataforma/versión: `backend/` (`@ovrcupa/mi-doyang-backend` v1.0.0 · Node.js >= 22.16 / TypeScript)
- Archivo afectado: `backend/src/app.ts` (`leerJsonBody`, `decodificarSegmentoUrlSeguro`, ruta `POST /api/v1/sync/outbox`)
- Pasos para reproducir:
  1. Enviar `POST /api/v1/auth/login` con cuerpo `'{"correo": MALFORMADO'` o `'null'`.
  2. Enviar `POST /api/v1/sync/outbox` con cuerpo `'[null]'` o `'{"academiaId":"acad-leones-tkd","eventos":[null]}'`.
  3. Solicitar `GET /api/v1/tickets/verificar/acad-leones-tkd/%E0%A4%A`.
- Resultado esperado:
  - Todas las entradas malformadas del cliente deben responder `400 Bad Request` controlado con código `JSON_INVALIDO` o `URL_INVALIDA`, nunca `500`.
- Resultado obtenido:
  - `JSON.parse` lanzaba `SyntaxError`, leer `obj.id` sobre `null` lanzaba `TypeError` y `decodeURIComponent('%E0%A4%A')` lanzaba `URIError`, cayendo todos al manejador genérico `500 Error interno procesando la solicitud`.
- Prueba que lo demuestra: `backend/test/backend.test.ts` (`7 · BUG-016 · JSON inválido, cuerpo null, arreglo [null], evento nulo y URL con %E0%A4%A responden 400 Bad Request`)
- Evidencia:
  ```text
  ✖ 7 · BUG-016 · JSON inválido, cuerpo null, arreglo [null], evento nulo y URL con %E0%A4%A responden 400 Bad Request
    AssertionError [ERR_ASSERTION]: Expected values to be strictly equal: 500 !== 400
  ✔ 7 · BUG-016 · JSON inválido, cuerpo null, arreglo [null], evento nulo y URL con %E0%A4%A responden 400 Bad Request (128ms)
  ```

---

### BUG-017 · [RESUELTO] · [Severidad: Media] · Exposición de nombres internos de `enum` en la UI (`.name.toUpperCase()`) y desincronización de campos de academia tras cambio rápido de color
- Plataforma/versión: `app/` (`mi_doyang_app` v1.0.0 · Flutter Windows / Android)
- Archivo afectado: `app/lib/theme/tema_doyang.dart` (`EtiquetasDominioDoyang`), `app/lib/pantallas/vista_recepcion_windows.dart`, `app/lib/pantallas/pantalla_inicio_doyang.dart`
- Pasos para reproducir:
  1. Revisar etiquetas de método de pago, modalidad y medallas en Recepción/Dashboard o cambiar el color primario desde el Dashboard y entrar después a **Configuración de Academia**.
- Resultado esperado:
  - Todos los valores del dominio deben mostrarse con etiquetas legibles en español de México (`EtiquetasDominioDoyang`: `'Transferencia SPEI'`, `'Terminal TPV'`, `'Combate (Kyorugi)'`) y los controladores de configuración deben reflejar el color vigente de la academia.
- Resultado obtenido:
  - Se mostraban literales internos como `TERMINAL`, `KYORUGI` o `PARTICIPACION` directamente al usuario final.
- Prueba que lo demuestra: `app/test/widget_test.dart` y `app/lib/theme/tema_doyang.dart` (`EtiquetasDominioDoyang`)
- Evidencia:
  ```text
  Centralizado en EtiquetasDominioDoyang dentro de app/lib/theme/tema_doyang.dart.
  ```

---

### BUG-018 · [RESUELTO] · [Severidad: Media] · `generarComprobanteHtmlImprimible` y `generarBytesEscPosTicket` omiten teléfono, dirección y pie personalizado de la academia y duplican el nombre en ESC/POS
- Plataforma/versión: `core/` y `app/` (`mi_doyang_core` / `mi_doyang_app` · Windows / Android)
- Archivo afectado: `core/lib/src/escpos_ticket.dart`, `app/lib/servicios/servicio_tickets_y_sync_io.dart`
- Pasos para reproducir:
  1. Personalizar `telefono`, `direccion` y `leyendaTicket` en `AcademiaConfig`.
  2. Exportar un ticket mediante `generarComprobanteHtmlImprimible` y `generarBytesEscPosTicket`.
- Resultado esperado:
  - Ambos formatos de comprobante deben incluir el teléfono, domicilio y leyenda fiscal/escolar configurados por la academia, e imprimir una sola vez el nombre de la academia en el encabezado ESC/POS.
- Resultado obtenido:
  - Se omitían los datos de contacto y la leyenda personalizada del dojang, y `generarBytesEscPosTicket` imprimía dos veces seguidas el nombre de la academia (una en la cabecera ESC/POS manual y otra dentro de `renderizarTicketTermico`).
- Prueba que lo demuestra: `core/test/cazador_core_test.dart` (`5 · Correcciones de raíz -> BUG-018 · generarComprobanteHtmlImprimible y generarBytesEscPosTicket incluyen telefono, direccion y leyendaTicket sin duplicar nombre`)
- Evidencia:
  ```text
  ✔ BUG-018 · generarComprobanteHtmlImprimible y generarBytesEscPosTicket incluyen telefono, direccion y leyendaTicket sin duplicar nombre
  ```

---

### BUG-019 · [RESUELTO] · [Severidad: Baja] · Controles secundarios con área táctil menor a `48×48 dp` y avisos de estado sin región semántica viva (`Semantics(liveRegion: true)`)
- Plataforma/versión: `app/` (`mi_doyang_app` v1.0.0 · Flutter Windows / Android)
- Archivo afectado: `app/lib/theme/tema_doyang.dart`, `app/lib/pantallas/pantalla_principal.dart`, `app/lib/theme/ticket_termico_widget.dart`
- Pasos para reproducir:
  1. Inspeccionar la altura mínima de chips de cambio de vista, botones de filtro y barra de avisos de éxito/error con lector de pantalla o en móvil de `360×640 dp` al `130%` de escala tipográfica.
- Resultado esperado:
  - Todo control interactivo cumple `DimensionesDoyang.objetivoTactilMinimo` (`48.0 dp`), los códigos QR exponen `Semantics(label: ..., image: true)` y las barras de retroalimentación anuncian cambios mediante `Semantics(liveRegion: true)`.
- Resultado obtenido:
  - Algunos chips personalizados tenían altura `< 40 dp` y la barra superior de alertas carecía de `liveRegion: true` y `tooltip` en el botón de cierre.
- Prueba que lo demuestra: `app/test/widget_test.dart` y `app/test/cazador_app_test.dart` (`360x640 @ 130%`)
- Evidencia:
  ```text
  Verificado sin desbordes ni infracciones de tokens fuera de app/lib/theme/ en 360x640 @ 130% y 1024x720 @ 130%.
  ```

---

### BUG-020 · [RESUELTO] · [Severidad: Crítica] · Una computadora nueva borraba los datos del servidor
- Qué pasaba: subía los datos de ejemplo encima de los reales.
- Prueba que lo demuestra: `app/test/servidor_academia_test.dart` (grupo "Sincronizar sin perder datos")

---

### BUG-021 · [RESUELTO] · [Severidad: Crítica] · La app instalada no guardaba en disco
- Qué pasaba: al cerrarla se perdía todo.
- Prueba que lo demuestra: `escritorio/prueba/escritorio.test.mjs` y comprobado cerrando y abriendo la app

---

### BUG-022 · [RESUELTO] · [Severidad: Crítica] · Clave y contraseñas públicas en el servidor
- Qué pasaba: cualquiera en el Wi-Fi podía entrar con las cuentas de demostración.
- Prueba que lo demuestra: `backend/test/seguridad.test.ts`

---

### BUG-023 · [RESUELTO] · [Severidad: Alta] · Un cambio rechazado atoraba todos los demás
- Qué pasaba: la tablet y la computadora repetían el mismo lote sin avanzar.
- Prueba que lo demuestra: `app/test/sinodal_test.dart` y `app/test/servidor_academia_test.dart`

---

### BUG-024 · [RESUELTO] · [Severidad: Alta] · QR quemado si se cortaba la respuesta
- Qué pasaba: la tablet ya no podía entrar y había que generar otro.
- Prueba que lo demuestra: `app/test/sinodal_test.dart`

---

### BUG-025 · [RESUELTO] · [Severidad: Alta] · Quien pagaba su examen después de la firma no subía de grado
- Qué pasaba: el ascenso solo se revisaba al firmar.
- Prueba que lo demuestra: `core/test/sincronizacion_test.dart`

---

### BUG-026 · [RESUELTO] · [Severidad: Alta] · No había pantalla para bloques, números ni fecha del examen
- Qué pasaba: sin eso el sinodal no tenía a quién calificar ni salía el QR.
- Prueba que lo demuestra: `app/test/sinodal_test.dart` ("recepción arma el bloque…")

---

### BUG-027 · [RESUELTO] · [Severidad: Alta] · La hoja del sinodal no cabía en el celular
- Qué pasaba: botones menores a 48 dp y desbordes con letra grande.
- Prueba que lo demuestra: `app/test/sinodal_test.dart` ("no se desborda en…")

---

### BUG-028 · [RESUELTO] · [Severidad: Media] · "Subir cola" seguía encendido después de subir
- Qué pasaba: la sincronización automática no refrescaba la pantalla.
- Prueba que lo demuestra: `app/test/servidor_academia_test.dart`

---

### BUG-029 · [RESUELTO] · [Severidad: Crítica] · Una computadora podía pisar datos del servidor si los ids coincidían
- Qué pasaba: el arreglo de BUG-020 quedó incompleto: solo comparaba ids, que son consecutivos y se repiten entre equipos.
- Prueba que lo demuestra: `app/test/servidor_academia_test.dart` ("mismos ids con contenido distinto…")

---

### BUG-030 · [RESUELTO] · [Severidad: Alta] · El servidor rechazaba las firmas de algunas tablets
- Qué pasaba: su id podía traer 13 o más dígitos seguidos y se tomaba por número de tarjeta.
- Prueba que lo demuestra: `backend/test/seguridad.test.ts` (S17)

---

### BUG-031 · [RESUELTO] · [Severidad: Alta] · Un examen sin costo nunca subía de grado
- Qué pasaba: el cargo de $0 se quedaba pendiente de pago.
- Prueba que lo demuestra: `core/test/sincronizacion_test.dart`

---

### BUG-032 · [RESUELTO] · [Severidad: Alta] · Una falla pasajera al leer pisaba el archivo bueno
- Qué pasaba: la app seguía con los datos de ejemplo y los guardaba encima.
- Prueba que lo demuestra: `app/test/servidor_academia_test.dart`

---

### BUG-033 · [RESUELTO] · [Severidad: Media] · Desde el Wi-Fi se podía dejar fuera a recepción
- Qué pasaba: el bloqueo por contraseña equivocada era por correo, para todos.
- Prueba que lo demuestra: `backend/test/seguridad.test.ts` (S13b)

---

### BUG-034 · [RESUELTO] · [Severidad: Media] · Un QR de sinodal sin usar seguía sirviendo
- Qué pasaba: generar otro o cambiar la fecha no lo anulaba.
- Prueba que lo demuestra: `backend/test/seguridad.test.ts` (S18 y S19)

---

### BUG-035 · [RESUELTO] · [Severidad: Media] · Se podían consultar recibos adivinando el folio
- Qué pasaba: la verificación pública devolvía hasta el código del QR.
- Prueba que lo demuestra: `backend/test/backend.test.ts`

---

### BUG-036 · [RESUELTO] · [Severidad: Media] · Lo que el servidor rechazaba se seguía viendo como firmado o calificado
- Qué pasaba: la tablet no volvía a pedir el examen.
- Prueba que lo demuestra: `app/test/sinodal_test.dart`

---

### BUG-037 · [RESUELTO] · [Severidad: Media] · El respaldo bueno se perdía tras recuperar un archivo dañado
- Qué pasaba: el dañado se quedaba en su lugar y pasaba a ser el respaldo.
- Prueba que lo demuestra: `escritorio/prueba/escritorio.test.mjs` y `app/test/servidor_academia_test.dart`

---

### BUG-038 · [RESUELTO] · [Severidad: Alta] · La pregunta de datos distintos no salía en Inicio
- Qué pasaba: solo la mostraba Recepción; la sincronización se quedaba detenida sin aviso.
- Prueba que lo demuestra: `app/test/servidor_academia_test.dart`

---

### BUG-039 · [RESUELTO] · [Severidad: Alta] · Registrar algo mientras la app abría podía pisar lo guardado
- Qué pasaba: el arreglo de BUG-032 no cubría la primera lectura.
- Prueba que lo demuestra: `app/test/servidor_academia_test.dart`

---

### BUG-040 · [RESUELTO] · [Severidad: Media] · Una calificación podía caer en otro alumno si se reemplazaban los datos
- Qué pasaba: la tablet solo mandaba el id de la inscripción.
- Prueba que lo demuestra: `core/test/sincronizacion_test.dart` y `backend/test/seguridad.test.ts` (S20)

---

### BUG-041 · [RESUELTO] · [Severidad: Media] · Con el servidor restaurado de un respaldo no llegaban las notas nuevas
- Qué pasaba: la computadora esperaba una secuencia mayor.
- Prueba que lo demuestra: `app/test/servidor_academia_test.dart` y S21

---

### BUG-042 · [RESUELTO] · [Severidad: Media] · La tablet no repetía un guardado fallido ni avisaba de un examen que no abría
- Qué pasaba: lo pendiente quedaba solo en memoria.
- Prueba que lo demuestra: `app/test/sinodal_test.dart`

---

### BUG-043 · [RESUELTO] · [Severidad: Alta] · La firma de una tablet con otros datos firmaba el bloque y subía de grado a otro alumno
- Qué pasaba: solo la calificación decía de quién era (faltó en BUG-040).
- Prueba que lo demuestra: `core/test/sincronizacion_test.dart` y `backend/test/seguridad.test.ts` (S20)

---

### BUG-044 · [RESUELTO] · [Severidad: Alta] · Cambios de tablets perdidos si el servidor restaurado ya había rebasado la cuenta
- Qué pasaba: BUG-041 solo comparaba el número; ahora se compara también el id del último cambio, y lo ya recibido no se repite.
- Prueba que lo demuestra: `app/test/servidor_academia_test.dart`, `core/test/sincronizacion_test.dart` y S21

---

### BUG-045 · [RESUELTO] · [Severidad: Alta] · La tablet decía "todo quedó enviado" y borraba lo que el servidor rechazó
- Qué pasaba: solo contaba lo pendiente; lo rechazado se conserva hasta leerlo o 7 días.
- Prueba que lo demuestra: `app/test/sinodal_test.dart`

---

### BUG-046 · [RESUELTO] · [Severidad: Media] · Un cobro hecho mientras llegaban los datos del servidor desaparecía sin aviso
- Qué pasaba: se adoptaba lo del servidor sin revisar si algo había cambiado aquí.
- Prueba que lo demuestra: `app/test/servidor_academia_test.dart`

---

### BUG-047 · [RESUELTO] · [Severidad: Baja] · Avisos que se quedaban o faltaban
- Qué pasaba: "No se pudo guardar" seguía tras guardar bien, un examen dañado se borraba en silencio y se pedía repetir algo sin haber hecho nada.
- Prueba que lo demuestra: `app/test/servidor_academia_test.dart` y `app/test/sinodal_test.dart`

---

### BUG-048 · [RESUELTO] · [Severidad: Baja] · Una falla del servidor contaba como contraseña equivocada
- Qué pasaba: diez errores 500 dejaban fuera a recepción 5 minutos.
- Prueba que lo demuestra: S23

---

### BUG-049 · [RESUELTO] · [Severidad: Media] · Contestar la pregunta de datos distintos con otra vuelta en curso detenía la sincronización
- Qué pasaba: la respuesta se ignoraba y la pregunta no volvía a salir; ahora espera su turno.
- Prueba que lo demuestra: `app/test/servidor_academia_test.dart`

---

### BUG-050 · [RESUELTO] · [Severidad: Media] · La firma subía de grado a quien entró al bloque después
- Qué pasaba: se revisaba que siguieran los firmados, no que no hubiera alguien de más.
- Prueba que lo demuestra: `core/test/sincronizacion_test.dart`

---

### BUG-051 · [RESUELTO] · [Severidad: Media] · Al seguir con los datos de aquí entraban cambios ajenos si las dos cuentas coincidían
- Qué pasaba: se conservaba el id del servidor anterior.
- Prueba que lo demuestra: `app/test/servidor_academia_test.dart`

---

### BUG-052 · [RESUELTO] · [Severidad: Media] · Terminar o escanear otro examen borraba lo rechazado diciendo que todo había llegado
- Qué pasaba: faltó en BUG-045: solo se cuidaba el borrado automático.
- Prueba que lo demuestra: `app/test/sinodal_test.dart`

---

### BUG-053 · [RESUELTO] · [Severidad: Alta] · Un alumno nuevo nunca se podía inscribir a un examen
- Qué pasaba: entraba en cinta blanca, con 0 clases y una fecha de cinta fija, y no había forma de autorizarlo.
- Prueba que lo demuestra: `app/test/examen_nuevo_test.dart`

---

### BUG-054 · [RESUELTO] · [Severidad: Alta] · El alta llenaba los campos vacíos con datos inventados
- Qué pasaba: guardaba "Tutor Nuevo" y "5500001111" como si fueran reales.
- Prueba que lo demuestra: `app/test/examen_nuevo_test.dart`

---

### BUG-055 · [RESUELTO] · [Severidad: Alta] · Patria potestad y aviso de privacidad venían marcados
- Qué pasaba: se registraba un consentimiento que nadie dio.
- Prueba que lo demuestra: `app/test/examen_nuevo_test.dart`

---

### BUG-056 · [RESUELTO] · [Severidad: Media] · Recepción podía autorizar excepciones de examen como si fuera el dueño
- Qué pasaba: la app no decía qué rol lo pedía.
- Prueba que lo demuestra: `app/test/examen_nuevo_test.dart`

---

### BUG-057 · [RESUELTO] · [Severidad: Media] · Escribir el enlace del QR en la tablet no servía
- Qué pasaba: el autocorrector de Android cambiaba letras del enlace y la app decía que el código no era de Mi Doyang.
- Cómo se comprobó: a mano, en un emulador Android.

---

### BUG-058 · [RESUELTO] · [Severidad: Alta] · Los datos de ejemplo podían regresar desde otro aparato de recepción
- Qué pasaba: el otro aparato los volvía a subir y el servidor no distinguía el antes y el después.
- Prueba que lo demuestra: `app/test/servidor_academia_test.dart` y S17 en `backend/test/seguridad.test.ts`

---

### BUG-059 · [RESUELTO] · [Severidad: Alta] · Dos aparatos que daban de alta alumnos a la vez se pisaban
- Qué pasaba: los ids no llevaban el prefijo del aparato.
- Prueba que lo demuestra: `core/test/varios_aparatos_test.dart` cubre los ids con prefijo; el alta ya usa el mismo generador

---

### BUG-060 · [RESUELTO] · [Severidad: Alta] · Un cobro real podía repetir el folio de uno de práctica
- Qué pasaba: el folio se calculaba con los tickets que quedaban, y el servidor descartaba el segundo sin avisar.
- Prueba que lo demuestra: `core/test/dia_examen_test.dart`

---

### BUG-061 · [RESUELTO] · [Severidad: Media] · El recibo imprimía la fecha en UTC
- Qué pasaba: un cobro de las 18:30 salía con el día siguiente.
- Prueba que lo demuestra: `core/test/dia_examen_test.dart`

---

### BUG-062 · [RESUELTO] · [Severidad: Media] · Dar de alta a un hermano retiraba permisos y dejaba la fecha vieja
- Qué pasaba: las casillas vacías reemplazaban lo que la familia ya había autorizado.
- Prueba que lo demuestra: `app/test/examen_nuevo_test.dart`

---

### BUG-063 · [RESUELTO] · [Severidad: Crítica] · "Guardar cambios" regresaba el nombre de ejemplo
- Qué pasaba: la pantalla de Ajustes comparaba el mismo objeto antes y después, así que sus campos seguían con los datos viejos.
- Prueba que lo demuestra: `cazador_jueves_test.dart` (app)

---

### BUG-064 · [RESUELTO] · [Severidad: Alta] · El instructor no podía llegar al segundo examen del mismo día
- Qué pasaba: solo se mostraba el primero, aunque ya estuviera firmado.
- Prueba que lo demuestra: `cazador_jueves_test.dart` (app y core)

---

### BUG-065 · [RESUELTO] · [Severidad: Media] · Los meses en la cinta se contaban al día de inscribir
- Qué pasaba: quien los cumplía el día del examen salía como no elegible.
- Prueba que lo demuestra: `cazador_jueves_test.dart` (core)

---

### BUG-066 · [RESUELTO] · [Severidad: Media] · El alta quedaba como hermano de una familia que ya no existe
- Qué pasaba: tras quitar el ejemplo no salían los campos del tutor.
- Prueba que lo demuestra: `cazador_jueves_test.dart` (app)

---

### BUG-067 · [RESUELTO] · [Severidad: Baja] · Doble toque en "Cobrar examen" avisaba un error
- Qué pasaba: el cobro sí se hacía, una sola vez.
- Prueba que lo demuestra: `cazador_jueves_test.dart` (app)

---

### BUG-068 · [RESUELTO] · [Severidad: Baja] · Un alumno dado de baja salía como pendiente de calificar
- Qué pasaba: aparecía como "REGISTRO CANCELADO ARCO" en la hoja del instructor.
- Prueba que lo demuestra: `cazador_jueves_test.dart` (app)

---

### BUG-069 · [ABIERTO] · [Severidad: Baja] · El servidor ignora sin avisar un ticket con folio repetido
- Qué pasa: si llegaran dos tickets con el mismo folio, solo guarda el primero. La app ya no repite folios (BUG-060), así que hoy no se alcanza.

---

### BUG-070 · [RESUELTO] · [Severidad: Alta] · "Corte de caja del día" sumaba todos los días
- Qué pasaba: la pantalla pedía el corte sin fecha, así que mostraba todo lo cobrado desde el principio.
- Prueba que lo demuestra: `app/test/cazador_jueves_test.dart`

---

### BUG-071 · [RESUELTO] · [Severidad: Crítica] · Con un servidor sin actualizar se perdían calificaciones
- Qué pasaba: tras quitar el ejemplo, la computadora seguía saltando los cambios que llegaban. Lo encontró la revisión antes de publicar.
- Prueba que lo demuestra: `app/test/servidor_academia_test.dart`

---

### BUG-072 · [RESUELTO] · [Severidad: Baja] · La pantalla del sinodal se recorría con la primera calificación
- Qué pasaba: al calificar desaparecía el aviso de bienvenida y todo subía, justo cuando el sinodal iba a tocar el siguiente número.
---

### BUG-073 · [RESUELTO] · [Severidad: Alta] · En la Galaxy Tab S9 el 10 y el +½ salían recortados
- Qué pasaba: con 5 alumnos por fila los botones se acomodaban en tres renglones y el último no cabía en la tarjeta.
- Prueba que lo demuestra: `app/test/calificar_por_fila_test.dart`

---

### BUG-074 · [RESUELTO] · [Severidad: Alta] · Un hermano menor se daba de alta sin declarar patria potestad
- Qué pasaba: se tomaba por buena la declaración que la familia ya había dado por otro hijo.
- Prueba que lo demuestra: `app/test/examen_nuevo_test.dart`

---

### BUG-075 · [RESUELTO] · [Severidad: Media] · Un toque en recepción subía de cinta a un alumno sin calificar
- Qué pasaba: "Aprobar y promover cinta" no pedía confirmar, aunque al alumno le tocara pasar con el sinodal.
- Prueba que lo demuestra: `app/test/widget_test.dart`

---

### BUG-076 · [ABIERTO] · [Severidad: Baja] · Un servidor sin actualizar puede hacer que se salten calificaciones
- Qué pasa: solo si el servidor es anterior a la 1.2.0 y además otro aparato conserva los datos de ejemplo. La computadora ya trae su servidor, así que instalar primero en ella lo evita.
---

### BUG-077 · [RESUELTO] · [Severidad: Crítica] · Confirmar "Aprobar sin calificar" borraba las notas del sinodal
- Qué pasaba: si las notas llegaban de la tablet con la pregunta abierta, al confirmar se borraban y el alumno subía de cinta. Lo encontraron las revisiones antes de publicar.
- Prueba que lo demuestra: `app/test/widget_test.dart`
---

### BUG-078 · [RESUELTO] · [Severidad: Alta] · La pantalla se recorría al calificar después de firmar un bloque
- Qué pasaba: el aviso "Bloque 1 firmado" empujaba las tarjetas y desaparecía con la primera nota del bloque 2. Todo subía un renglón y el siguiente toque podía poner otra calificación. El aviso de cambio de fila también movía los botones.
- Prueba que lo demuestra: `app/test/sinodal_test.dart` y `app/test/calificar_por_fila_test.dart`

---

### BUG-079 · [RESUELTO] · [Severidad: Alta] · El comprobante de pago abría en blanco
- Qué pasaba: en Windows se abría con una dirección `data:` que Electron no carga, y el archivo térmico se armaba pero no se guardaba. En Android quedaba en una carpeta temporal que el usuario no ve.
- Cómo se comprobó: con la versión web dentro de Electron 45.5.0, abre la ventana, genera el PDF y descarga el archivo térmico. En Android falta probarlo en un celular.

---

### BUG-080 · [RESUELTO] · [Severidad: Media] · Desactivar un puesto rompía la pantalla de Nómina
- Qué pasaba: el puesto elegido seguía siendo uno inactivo y la lista fallaba. Además un toque lo desactivaba sin preguntar.
- Prueba que lo demuestra: `app/test/nomina_y_recibo_test.dart`

---

### BUG-081 · [RESUELTO] · [Severidad: Baja] · Error al cerrar "Formato de examen"
- Qué pasaba: el campo de texto se destruía mientras el diálogo todavía se cerraba.
- Prueba que lo demuestra: `app/test/nomina_y_recibo_test.dart`

---

### BUG-082 · [RESUELTO] · [Severidad: Alta] · El instructor no podía sincronizar y quedaba como dueño
- Qué pasaba: al entrar con correo la app no leía el rol, y la primera sincronización fallaba antes de mandar nada. Lo mismo dejaba a recepción con funciones de dueño.
- Prueba que lo demuestra: `app/test/instructor_sincroniza_test.dart` y `core/test/evaluacion_de_tatami_test.dart`

---

### BUG-083 · [RESUELTO Y PUBLICADO EL 24 DIC] · [Severidad: Crítica] · Cualquier cuenta podía leer los cambios de toda la academia
- Qué pasa: en el servidor de la nube, `GET /sync/cambios` no revisaba el rol: una cuenta de familia, instructor o sinodal podía leer cobros, sueldos y expedientes, y mandar cambios que no le tocan. El servidor local sí lo revisaba.
- Prueba que lo demuestra: `backend/test/worker_permisos.test.ts`

---

### BUG-084 · [RESUELTO, PUBLICADO EL 25 DIC] · [Severidad: Alta] · El servidor de la nube da el mismo prefijo a dos aparatos
- Qué pasa: `/aparatos/prefijo` regresa siempre el sugerido. Dos cajas pueden quedar como `CAJA1` y repetir folios o ids; el segundo cambio con el mismo id se da por recibido sin guardarse. El servidor local sí reparte prefijos distintos.
- Prueba que lo demuestra: `backend/test/worker_cuentas.test.ts`

---

### BUG-085 · [RESUELTO] · [Severidad: Alta] · Quitar el permiso de salud no borraba todos los datos médicos
- Qué pasaba: solo se borraban tipo de sangre y alergias; quedaban seguro, número de seguro, diagnóstico e información importante.
- Prueba que lo demuestra: `core/test/solicitudes_familia_test.dart`

---

### BUG-086 · [RESUELTO, PUBLICADO EL 25 DIC] · [Severidad: Alta] · El código de acceso de la familia se le regresaba a quien lo pidiera
- Qué pasa: `/familia/otp/solicitar` contesta con el código en la respuesta. No llega a dar acceso porque luego compara un campo que no existe, pero bastaría arreglar ese campo para abrir la puerta. Se cerraron las dos rutas.
- Prueba que lo demuestra: `backend/test/worker_cuentas.test.ts` (F1)

---

### BUG-087 · [RESUELTO, PUBLICADO EL 25 DIC] · [Severidad: Alta] · Las inscripciones por QR se perdían
- Qué pasa: se escriben sobre el estado de la academia y la siguiente sincronización de recepción las borra. También se perdía el código del cartel. La consulta pública enseñaba los ids de los alumnos de cada grupo.
- Prueba que lo demuestra: `backend/test/worker_cuentas.test.ts` (F1) y `app/test/solicitudes_recepcion_test.dart`

---

### BUG-088 · [RESUELTO, SERVIDOR PUBLICADO EL 25 DIC] · [Severidad: Alta] · Los datos médicos seguían en el servidor al quitar el permiso
- Qué pasaba: se borraban de la app, pero quedaban en el historial de cambios y en el estado guardado del servidor.
- Prueba que lo demuestra: `backend/test/salud.test.ts`

---

### BUG-089 · [RESUELTO] · [Severidad: Alta] · El alta masiva daba por hecho el permiso de los tutores
- Qué pasaba: si el archivo no traía las columnas de permiso, cada tutor quedaba como si hubiera autorizado.
- Prueba que lo demuestra: `core/test/solicitudes_familia_test.dart` y `app/test/correcciones_dic25_test.dart`

---

### BUG-090 · [RESUELTO, SERVIDOR PUBLICADO EL 25 DIC] · [Severidad: Alta] · En la nube no se podía sacar un solo aparato perdido
- Qué pasaba: solo se podían cerrar todas las sesiones de una cuenta; las de familia y sinodal no se podían cerrar.
- Prueba que lo demuestra: `backend/test/worker_cuentas.test.ts` (D1 y D2)

---

### BUG-091 · [ABIERTO] · [Severidad: Media] · Datos personales que quedan en el historial del servidor
- Qué pasa: una eliminación ARCO no limpia el historial de cambios del servidor (por revisar), y las solicitudes de inscripción ya atendidas conservan ahí los datos que mandó la familia.
- También aplica a los prospectos: al cerrarlos se borran sus datos, pero los cambios anteriores ya subidos quedan en el historial.

---

### BUG-092 · [RESUELTO EN CÓDIGO, FALTA PUBLICAR EL SERVIDOR] · [Severidad: Media] · La familia no veía los eventos de los grupos de sus hijos
- Prueba que lo demuestra: `backend/test/roles.test.ts`

---

### BUG-093 · [RESUELTO] · [Severidad: Alta] · Inicio sumaba cobros y honorarios de meses anteriores en el mes actual
- Prueba que lo demuestra: `core/test/prospectos_y_reporte_test.dart`
