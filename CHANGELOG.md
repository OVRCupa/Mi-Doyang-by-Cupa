# Cambios · Mi Doyang by Cupa (`gestion-academias`)

## [Sin publicar] · Respaldo, avisos, QR, diploma, reporte y prospectos (1 ene)
- **Respaldo:** en Ajustes › Respaldo el dueño guarda todo lo de la academia en un archivo con contraseña y lo restaura en esta u otra computadora. Antes de restaurar dice qué trae y aparta una copia de lo actual. Sin la contraseña no se puede abrir, ni por CUPA.
- **Examen por transferencia:** se cobra en efectivo o por transferencia, como la mensualidad.
- **Avisos por grupo:** para toda la academia o solo para unos grupos. La familia ve los de sus hijos en "Avisos de la academia".
- **Pase de lista con QR:** credenciales para imprimir por grupo (10 por hoja) y lectura con la cámara.
- **Diploma:** en el historial de exámenes, uno o todos los que subieron de cinta, en PDF.
- **Reporte del mes:** en Recepción › Caja, solo el dueño: cobrado, gastos, sueldos, lo que quedó y altas. En pantalla, PDF y Excel. Los alumnos de versiones anteriores no tienen fecha de alta y no cuentan como altas.
- **Prospectos:** en Integrantes, para quien pregunta o toma clase muestra: mensaje por WhatsApp, día de la clase e inscripción con los datos ya puestos. Al inscribirse o decir que no, se borran nombre, teléfono y notas.
- **Corregido:** "Cobrado en enero" y los honorarios de Inicio sumaban meses anteriores.
- **Corregido:** los eventos de un grupo no le aparecían a la familia.
- **Falta publicar:** servidor y portal de familias; sin eso la familia no ve los avisos por grupo.
- Pruebas: core 181, app 243, app de familia 1, backend 73 con Postgres, escritorio 3.

## [1.15.0] · Correcciones pendientes (25 dic)
- **Permiso de datos médicos:** se retira desde la ficha del alumno (dueño) o desde la app de la familia. Borra los datos médicos de esa familia en la app, en el estado guardado y en el historial de cambios del servidor.
- **Sin datos inventados:** Torneos en recepción ya no trae 35 kg escritos; un grupo sin personal dice "Sin instructor asignado"; el alta masiva ya no da por hecho el permiso de los tutores y pide confirmarlo; no se puede pagar un sueldo sin capturar.
- **Qué falta al guardar:** grupos, nombre de la academia, grados, grupos de examen, enlace del sinodal y Nómina dicen qué dato falta.
- **Aparatos enlazados con QR:** en Ajustes › Cuentas y aparatos el dueño ve la lista y desvincula uno solo.
- **Contraseña del dueño:** la cambia con la actual y puede crear un código de recuperación de un solo uso; "Olvidé mi contraseña" lo pide al iniciar sesión.
- **Nómina:** historial de pagos por persona, con opción de quitar uno equivocado, y confirmación antes de "Pago extra".
- **Detalles visuales:** el recibo se ve completo en Caja, el Escalafón y Precios caben en celular, menús sin nombres cortados, días del calendario de 48 px, un solo botón "Nuevo grupo" cuando no hay grupos, e Inicio (PC) anuncia exámenes y torneos.
- Pruebas: core 164, app 225, app de familia 1, backend 72 con Postgres.

## [1.14.0] · Becas y cuotas especiales (25 dic)
- **Beca o cuota especial:** por alumno y por separado en mensualidad, examen y torneo: paga lo normal, está becado (no paga) u otro monto. Se cambia en la ficha del alumno o en Recepción › Caja › "Becas y cuotas", que también dice quiénes la tienen. Solo el dueño la cambia y queda en la bitácora.
- **Cobros anteriores:** no cambian solos. Si el alumno ya debía algo, el dueño puede marcar que también se ajuste. Lo que ya tiene pagos nunca se toca.
- **Examen y torneo:** el becado queda inscrito sin deber nada y el cargo dice "(Becado)". Antes de inscribir se ve cuánto va a pagar.
- **Descuento por hermanos:** en Ajustes › Mensualidad y descuentos se elige porcentaje o cantidad fija para el 2.° hermano y para el 3.° y los demás. El cobro dice cuánto se descontó.
- **Corregido:** el ingreso mensual estimado ya cuenta becas y cuotas especiales, y ya no suma a los alumnos inactivos.
- **Corregido:** un torneo sin costo dejaba un cargo pendiente de $0.00.
- **Servidor (publicado el 25 dic):** la familia ve en su app la cuota de sus hijos; el instructor no.
- Pruebas: core 160, app 217, app de familia 1, backend 64.

## [1.14.0] · Familias con datos reales (24 dic)
- **Acceso de la familia:** en la ficha del alumno, "Dar acceso a la familia" muestra un QR o enlace personal (una vez, 3 días). Abre el portal web o la app Mi Doyang Familia. Ya no se entra con el código por teléfono.
- **App de la familia:** baja solo los datos de sus hijos, manda pedidos, torneos, datos médicos (con permiso) y solicitudes de inscripción, y al cerrar sesión borra todo del celular.
- **Solicitudes de inscripción:** llegan a Integrantes, desde el QR público o desde la app. Recepción las revisa ya llenas e inscribe, o las descarta. Antes se perdían al sincronizar.
- **QR de inscripción:** el cartel impreso sigue sirviendo al volver a abrir la ventana; solo cambia si se pide renovar.
- **Torneos:** la familia escribe el peso; ya no se inventa ni el peso ni la categoría.
- **Salud:** quitar el permiso borra los seis datos médicos; antes solo borraba dos.
- **Publicado el 25 dic:** el servidor y el portal web de familias.
- Pruebas: core 152, app 213, app de familia 1, backend 63.

## [1.14.0] · Recibos, Nómina y cuenta de instructor (24 dic)
- **Recibos:** en Windows el comprobante ya abre (salía en blanco) y trae el botón "Imprimir o guardar PDF"; en Android se abre el menú para imprimir, guardar o mandar el PDF. El archivo para impresora térmica ya se descarga.
- **Recibo por WhatsApp:** ya no abre además la ventana de impresión, y avisa si la familia no tiene WhatsApp.
- **Nómina:** tocar un puesto abre "Editar puesto" para cambiar el nombre o desactivarlo; antes se desactivaba al primer toque y la pantalla fallaba. Agregar puesto o personal dice qué dato falta.
- **Formato de examen:** guardar ya no marca error al cerrar.
- **Cuenta de instructor:** entra con su correo, baja los datos reales sin dinero y manda su pase de lista y sus calificaciones. Su copia recortada nunca reemplaza los datos del servidor.
- **Cuentas con correo:** recepción e instructor ya no quedan con las funciones del dueño. Una cuenta de familia no abre la app de la academia.
- **Servidor (publicado el 24 dic):** solo dueño y recepción traen los cambios de la academia, y cada rol solo puede mandar lo suyo.
- Pruebas: core 144, app 204, backend 55.

## [1.14.0] · Autorización del tutor y aviso de privacidad (21 dic)
- **Aviso de privacidad:** enlace a ovrcupa.com/legal en el alta de alumnos, el registro de familias y Ajustes.
- **Alta de alumnos:** el tutor marca la patria potestad y el aviso; nada viene marcado. Los datos médicos solo se piden y guardan si el tutor da su permiso.
- **Registro de familias:** las casillas obligatorias y la carta responsiva del torneo ya no vienen marcadas; sin la responsiva no se puede inscribir.
- **Excepciones de examen y torneos en recepción:** antes de registrar la autorización del tutor, la app pregunta si ya la tienes.
- La lista de grupos del alta ya no se sale de la pantalla en celulares chicos.
- Pruebas: core 142, app 193.

## [1.13.0] · Buscador, alta de equipo y torneos, y Exámenes en Tatami (20 dic)
- **Equipo y torneos:** ya se agregan y editan desde la app (artículo con talla, precio y piezas; torneo con sede, fechas y cuota). Con varios torneos se elige cuál ver.
- **Buscador de alumnos:** Equipo, Caja, Torneos, Calendario y Exámenes buscan por nombre, apellido, familia o teléfono, con o sin acentos. En Equipo nadie viene elegido y se confirma antes de cargar el artículo a la cuenta.
- **Exámenes completo en Tatami:** crear, organizar, inscribir, cobrar, QR del sinodal, evaluar e historial. Recepción queda con Caja, Equipo, Nómina (dueño) y Precios. Solo dueño y recepción crean y organizan.
- **Roles:** el dueño y recepción con sesión ya entran a Tatami y Sinodal. Tocar el menú ya no le da a recepción las funciones del dueño (Nómina, cancelar recibos, datos de la academia, excepciones de examen).
- **Aprobar sin calificar:** solo el dueño y siempre con confirmación.
- **Evaluar examen:** abre en Por fila y recuerda la vista mientras la app esté abierta; usa toda la pantalla y tiene "Pantalla completa"; muestra cuántos van en cada rubro; "Ir al siguiente sin calificar"; firmar siempre a la vista y "Seguir calificando" lleva con quien falta. En la tablet del sinodal, los rubros que el examen no usa ya no cuentan como faltantes.
- **Otra computadora:** los artículos, torneos y exámenes nuevos ya se reciben en los demás aparatos de dueño o recepción.
- Pruebas: core 142, app 188.

## [1.12.0] · Exámenes en Tatami y la marca de la academia (19 dic)
- **Tatami › Exámenes:** nueva sección con Evaluar examen, Nuevo examen, Sinodal e Historial. "Evaluar" y "Sinodal" salen de Asistencia. La organización y el cobro siguen en Recepción › Exámenes. Dueño e instructor la ven.
- **Historial de exámenes:** todos los exámenes, del más reciente al más antiguo, con alumnos y aprobados. Cada uno abre su resumen (se vuelve a compartir como imagen con el logo de la academia y como texto) y la lista de alumnos con su formato.
- **Ficha del alumno (Integrantes):** "Exámenes que ha presentado" con promedio, resultado y su formato (calificaciones, comentarios y firma).
- **Logos:** encabezados de celular y PC, Inicio, Sinodal y el QR de inscripción muestran solo el logo y nombre de la academia; sin logo propio se ven sus iniciales. Mi Doyang queda en la pantalla de iniciar sesión y como firma chica "Hecho con Mi Doyang" al pie de PDF, imágenes y QR.
- Pruebas: core 140, app 177.

## [1.11.0] · Por fila sin avance automático y resumen del examen (19 dic)
- **Por fila:** al calificar ya no pasa solo a los siguientes alumnos; se cambia de fila deslizando o con "Siguiente".
- **Resumen al terminar el examen:** al firmar el último bloque, la pantalla de reconocimientos muestra cuántos presentaron (todos los bloques, sin contar faltas), cuántos fue su primer examen (los que iban desde la primera cinta) y el grado más avanzado con cuántos lo presentaron. "Compartir resumen" lo manda como texto (por ejemplo, por WhatsApp).
- Pruebas: core 140, app 175.

## [1.10.1] · Ajustes a la 1.10.0 (19 dic)
- **QR "No autorizado":** la sesión de correo y contraseña duraba 12 horas y la app la seguía usando vencida. Ahora dura 30 días y, si vence, la app lo dice y pide entrar otra vez.
- **Menú interno igual al de Tatami:** Recepción e Integrantes usan los mismos botones claros con palomita, en una sola fila (Caja, Equipo y Tienda, Nómina, Exámenes, Precios).
- **Sin rol en el encabezado:** debajo del nombre de la academia va si está sincronizado.
- **Sinodal con el encabezado de la app:** sin flecha ni encabezado propio; en el examen solo queda una barra delgada con enviar y terminar.
- Pruebas: app 173, backend 54.

## [1.10.0] · Menús por área, Sinodal y QR (19 dic)
- **Recepción solo con Caja, Nómina y Exámenes:** Equipo y Tienda es una pestaña dentro de Caja y Precios una pestaña dentro de Exámenes. Igual en celular, tablet y PC.
- **Integrantes:** reemplaza a "General" y junta Integrantes y Familias con Grupos y Horarios. Ajustes queda en el engrane.
- **Tatami:** pase de lista, evaluar examen, Torneos CUPA y Grupos (solo consulta). Ya no repite Integrantes ni Exámenes.
- **Sinodal:** un solo encabezado que dice "Sinodal" y la barra de abajo lo marca. La cámara se prende hasta tocar "Escanear QR". Nueva opción "Evaluar en este aparato" para calificar el examen sin QR, solo para el dueño.
- **QR arreglados:** el servidor de la nube daba códigos de 15 letras y la app pide al menos 16, así que ningún QR entraba. Ahora da códigos largos; el QR del sinodal sirve solo el día del examen, para un aparato y para ese examen; "Enlazar QR" ya guarda códigos de dueño y recepción; el aparato enlazado queda con el rol del QR. Se agregó la consulta de la vista por rol que usa la app y el sinodal solo puede calificar y firmar.
- Pruebas: app 173, backend 54.

## [1.9.0] · Modificaciones v8 (19 dic)
- **Logo de Mi Doyang en imagen (puntos 5 y 14):** la barra superior de la PC y el encabezado del celular usan el logo sin fondo. En PC queda a la derecha del nombre de la academia, separado por una línea; ya no sale repetido junto a "Sincronizado". En el celular la sesión muestra solo el rol. También se usa en la pantalla del sinodal y al pie del Inicio.
- **Grupos del examen en tablero (punto 18):** cada grupo es una columna con sus alumnos (número, nombre y cinta). En PC se arrastra la tarjeta a otro grupo; en el celular se toca y se elige "Mover a". Arriba quedan solo tres botones: Ajustes, Nuevo grupo y Agregar alumnos. Fecha, sinodal, mínima, rubros, "Usar grupos como bloques", agregar bloque y fijar números viven en Ajustes. Los grupos vacíos con nombre repetido ya no aparecen y al crear un examen no se duplican.
- **Nueva ventana de calificar (punto 19, W2):** un rubro a la vez con números grandes, ½ para medio punto y avance solo al siguiente rubro. Muestra el promedio parcial. Nada se guarda hasta "Guardar y volver"; al cerrar con cambios pregunta si se guardan. Se abre desde el Tablero y desde Por fila, y al guardar regresa a la vista que se estaba usando.
- Pruebas: core 138, app 166.

## [Sin publicar]
- **Prueba con 50 alumnos ficticios en tamaño Galaxy Tab S9:** el 10 y el +½ ya caben en la tarjeta; "QR del sinodal" está arriba, junto a "Nuevo examen"; aprobar desde recepción a quien tiene bloque pide confirmar. Al pedir las notas de 0 a 4 se cambian por las de 5 a 10, sin recortarse. Los avisos de la tablet ya no recorren la pantalla.
- **Hermanos menores:** cada alta pide su propia declaración de patria potestad.
- **Fechas reales:** asistencia, recibos, gastos, mensualidades, recargos y meses en la cinta usan el día de hoy. Antes usaban fechas fijas de noviembre de 2026.
- **Fechas como se escriben en México:** el alta y los exámenes aceptan `15/08/2016`. El recibo lleva día y hora local.
- **Corte de caja del día:** ahora solo suma lo de hoy; antes sumaba todo lo cobrado.
- **Preparar un examen de principio a fin:**
  - **Nuevo examen:** recepción crea los que haga falta y elige cuál ver. Sin elegir, se ve el próximo.
  - **Inscribir:** siempre pide la autorización del padre o tutor. El dueño puede inscribir a quien no cumple clases, meses o pagos, con su motivo; queda en la bitácora.
  - **Alta de alumnos:** se captura la cinta, desde cuándo la tiene, sus clases, rama y grupo. Antes todos entraban en cinta blanca y los campos vacíos se llenaban con datos inventados.
  - **Consentimientos:** ninguna casilla viene marcada, y se limpian después de cada familia.
  - **Empezar con mi academia** (Ajustes): quita los datos de ejemplo, conserva cintas y tarifas y guarda una copia.
- **Servidor central, Fase 2b (la app usa los varios aparatos):**
  - El servidor reparte un prefijo único por aparato (`POST /api/v1/aparatos/prefijo`, tabla `prefijos_aparatos`, migración `006`). La computadora de siempre conserva el de la caja (`CAJA1`) si ya emitió folios con él; otra computadora recibe `CAJA2`; las tablets cuentan aparte (`TAB1`, `TAB2`…). Un servidor 1.1.0 sin esta ruta se deja como estaba.
  - Con prefijo dado por el servidor, el aparato reconoce lo propio por el prefijo aunque ya no esté en su cola de envíos.
  - La app pide su prefijo la primera vez, trae también lo de otras cajas (`recepcion=1`), y sube su estado completo hasta después de juntar lo de los demás. Los avisos de pago de más salen en pantalla como algo que atender.
  - La vuelta automática cada 30 s corre también en una tablet o celular mientras está en el rol de dueño o recepción; en la computadora sigue siempre encendida.
  - Pruebas: core 102, backend 49 en SQLite y en Postgres, app 104. Probado de punta a punta con el servidor local: dos cajas (CAJA1 y TAB1) abonan al mismo cargo y las dos terminan con los dos tickets y $500.00 pagados.
- **Servidor central, Fase 2a (varios aparatos de recepción):**
  - Cada aparato (computadora o tablet de recepción) tiene su propio prefijo para ids y folios (`asignarPrefijoAparato`), así dos cajas sin internet nunca repiten folio. Sin prefijo propio se usa el de la caja de la academia, como antes. El prefijo no viaja al servidor.
  - El núcleo aplica lo que llega de otro aparato de recepción: tutores, alumnos, cargos, tickets, cancelaciones de ticket, gastos y asistencias. Lo pagado de cada cargo se vuelve a sumar de los tickets vigentes, así un abono nunca se pierde; si dos cajas cobraron lo mismo, se guardan los dos tickets y se avisa del pago de más. En datos de alumnos y tutores gana el último cambio, salvo que este aparato tenga uno más nuevo sin subir.
  - El servidor guarda en su registro también lo que manda recepción y lo entrega con `GET /sync/cambios?recepcion=1`. Sin ese parámetro responde igual que antes, para no afectar a la app 1.1.0.
- **Servidor central en la nube, Fase 1:**
  - El servidor ya funciona con Postgres de verdad: se agregó el paquete `pg`, que faltaba, y las pruebas del backend pasan en los dos motores: 46 en SQLite y 47 en Postgres (la de migraciones solo corre con `MI_DOYANG_TEST_DATABASE_URL`).
  - Al arrancar con Postgres aplica solo las migraciones que falten; también con `npm run migrar`.
  - Las cuentas de demostración también existen en Postgres para desarrollo; en la red siguen prohibidas.
  - Con Postgres la clave de sesiones es obligatoria, y detrás del proxy de la nube se usa la dirección real de cada aparato para frenar a quien prueba contraseñas (`MI_DOYANG_PROXIES_CONFIANZA`).
  - Arreglo: una tablet que mandaba más de 1 MB se quedaba esperando en vez de recibir el aviso de "demasiado grande".
  - `Dockerfile` para desplegar el servidor y guía en `backend/README.md`.

## [1.1.0] · 2026-12-14
- **Puerta de calidad:** pasan código, cazador de bugs, seguridad y diseño, sin hallazgos críticos ni altos abiertos. Pruebas: core 88, backend 42, escritorio 3 y app 101. Sin probar: tablet real por Wi-Fi y Postgres. No usar con alumnos reales hasta cerrar HTTPS local y los pendientes legales.
- **Segunda vuelta de la revisión (14 dic 2026):**
  - **Datos a salvo:** para saber si dos equipos tienen lo mismo se compara el contenido, no solo los ids. Si el archivo no se deja leer, la app reintenta y, mientras no pueda, no guarda encima ni sube nada. Al elegir "los de aquí" ya no se aplican cambios viejos del servidor.
  - **Exámenes:** un examen sin costo sube de grado al firmar. La mínima queda fija desde la primera firma. No se acepta una fecha que ya pasó. Cancelar el cobro de un examen avisa que la cinta se conserva.
  - **Pregunta de datos distintos:** ahora sale en cualquier pantalla. Antes, si aparecía en Inicio, nadie la veía y la sincronización se quedaba detenida. Al contestar se usa lo último del servidor.
  - **Servidor restaurado de un respaldo:** lo nuevo de las tablets vuelve a llegar.
  - **Alumno correcto:** la tablet manda de quién es cada calificación; si los datos cambiaron, no cae en otra persona.
  - **Firma del bloque:** también dice a quiénes cubre; si los datos cambiaron, ya no firma ni sube de grado a otros alumnos.
  - **Datos del servidor:** si se registra algo mientras llegan, no se descarta: la app avisa y se vuelve a elegir. Mientras falte elegir, el botón de Recepción dice "Elegir datos".
  - **Tablet:** lo rechazado deja de verse como hecho; no se ofrece firmar un bloque sin presentes; avisa si su hora está adelantada; antes de borrar calificaciones sin enviar le pregunta al servidor, y las conserva 30 días como máximo.
  - **Seguridad:** un aparato que falla la contraseña ya no deja fuera a recepción; un QR nuevo, o cambiar la fecha, anula el que nadie usó; verificar un recibo exige el código impreso en él.
- **Arreglos de la revisión de la tablet del sinodal (14 dic 2026):**
  - **Datos a salvo:** la app instalada guarda en el disco (con respaldo y copia del archivo dañado). Una computadora nueva trae los datos del servidor en vez de borrarlos; si los dos lados tienen datos distintos, pregunta con cuáles seguir y guarda copia de los otros.
  - **Envíos que no se pierden ni se atoran:** lo que el servidor rechaza se aparta y se muestra; repetir el QR tras un corte funciona; una página de bienvenida del Wi-Fi ya no cuenta como "enviado".
  - **Seguridad:** sin cuentas ni contraseñas de fábrica en la app; cada computadora crea su clave; las tablets solo entran si alguien lo permite en recepción; cuentas de demostración apagadas en red. Nuevo comando `npm run crear-dueno`.
  - **Exámenes:** quien aprobó y debía sube de grado al pagar. Recepción puede cambiar fecha, sinodal y mínima, armar bloques, acomodar alumnos, marcar faltas y fijar números.
  - **Pantalla del sinodal:** 5, 3 o 1 alumno según el ancho; calificaciones de 0 a 10; comentarios antes de calificar; al firmar dice a quién le falta y qué.
- **Rediseño Minimalista del Dashboard (Opción A), Navbar Ampliada, Personalización en Ajustes y Terminología "Integrantes":**
  - **Dominio financiero en `core/` (`academia.dart`, `motor_doyang.dart`):** se agregaron `instructoresActivosCount` y `nominaMensualSueldosCentavos` a `AcademiaConfig` (retrocompatibles en JSON) y los cálculos `totalIntegrantesActivos`, `colegiaturasMensualesEstimadasCentavos` (aplicando descuentos familiares por 2.º y 3.er hermano), `sueldosMensualesEstimadosCentavos`, `ingresosEstimadosNetosCentavos` e `ingresosObtenidosCentavos`.
  - **Dashboard minimalista Opción A (`pantalla_inicio_doyang.dart` + `tema_doyang.dart`):** barra superior ampliada (`88 dp` en escritorio) con navegación centrada (`Inicio`, `Recepción y Caja`, `Integrantes`, `Portal Padres`, `Tatami`) y acceso directo a `Ajustes`, cabecera con el nombre de la academia y 3 indicadores limpios (*Cantidad de alumnos + total de integrantes*, *Ingresos estimados* netos tras sueldos e *Ingresos obtenidos (Cobrado)* con barra de progreso), además de paneles de *Integrantes* y *Actividad reciente y agenda*.
  - **Personalización centralizada en Ajustes y reemplazo de "Padrón" por "Integrantes":** se eliminaron todos los selectores de color del Dashboard/Navbar para concentrar color, marca, sueldos mensuales e instructores exclusivamente en **Ajustes** (`controlador_doyang.dart`, `pantalla_principal.dart`, `vista_recepcion_windows.dart`).
- **Escuadrón de Agentes/Subagentes de Diseño, QA y Control + Rediseño Integral `UI UX Pro Max` / `Frontend Design` y Cierre de `BUG-006` a `BUG-019`:**
  - **7 agentes especializados** definidos en `.claude/agents/` y orquestados mediante `.agents/skills/escuadron-calidad-ui/SKILL.md`: `arquitecto-ui-ux` (integrando `ui-ux-pro-max`, `frontend-design` y `diseno-con-criterio`), `cazador-qa-adversarial`, `corrector-bugs-ui` y los 4 guardianes de control (`guardian-tokens-accesibilidad`, `auditor-caja-sincronizacion`, `auditor-privacidad-arco` y `guardian-compilacion-entrega`).
  - **Rediseño visual y operativo completo** de las 5 pantallas de **Mi Doyang by Cupa**:
    - `tema_doyang.dart` y `ticket_termico_widget.dart`: jerarquía tipográfica sin saturación de mayúsculas, botones secundarios con borde neutro *white-label*, `EtiquetasDominioDoyang` legibles, `EstilosBotonDoyang` semánticos y recibo con corte térmico y `QrDeterministaDoyang`.
    - `pantalla_inicio_doyang.dart`: *Mesa de mando del Sabonim* con banda ejecutiva protagonista (*Balance neto en caja* oscuro + 3 métricas de soporte), muestras rápidas de color en el encabezado, validación en línea y cancelación auditable de gastos.
    - `pantalla_principal.dart` y `vista_recepcion_windows.dart`: buscador instantáneo conectado a `[F3]`, doble columna independiente en Caja, selector de hermano en Equipo y en Alta de familia, barra de filtros real en Exámenes con cintas minimalistas y edición completa de datos de ticket en Ajustes.
    - `vista_padre_android.dart` y `vista_instructor_android.dart`: credencial QR escaneable de entrada al tatami, recibos seleccionables, elección de modalidad en torneos y nuevo **Modo de Evaluación de Exámenes en Tatami** para instructores.
  - **14 bugs críticos/altos/medios resueltos (`BUG-006` a `BUG-019`)** y verificados con **62/62 pruebas automatizadas en verde** (`7` en `backend/`, `40` en `core/` y `15` en `app/`).
- **Backend Propio Node.js / TypeScript + SQLite y PostgreSQL (`D-04`) y Diseño Minimalista de Alumnos:**
  - Reemplazo de Supabase por el nuevo servidor propio `backend/` homologado con `OVR-CUPA-V2` (`Node.js >= 22.16` + TypeScript, doble adaptador `RepositorioSqliteDoyang` sobre `node:sqlite` y `RepositorioPostgresDoyang` con migración `backend/sql/001_esquema_postgres.sql`, JWT `HS256` + `scrypt`, aislamiento multi-tenant, RBAC, cola `outbox` idempotente y bloqueo anti-PAN/CVV), conectado a `SincronizadorBackendDoyang` en `app/`.
  - Rediseño minimalista y limpio de las filas de **Alumnos en la academia**, **Caja** y **Padrón** eliminando la barra sólida de ancho completo y reemplazándola por avatar de iniciales, indicador limpio de estado y `BeltWidget(minimalista: true)` (pastilla discreta con miniatura real de la cinta Kup/Poom/Dan).
- **Suite Oficial `MI DOYANG` recreando los 9 formatos maestros de `OVR CUPA` (`marca/` + `LogoMiDoyang` Halo):**
  - Generación de las 8 variantes maestras vectoriales/PNG en `marca/` (`01_oscuro_doble_linea` a `08_halo_transparente`) con los colores exactos `#031D38`, `#B20602`, `#111111`, `#F2F2F2`, `#111827` y `#041F3C`, tanto en formato **doble línea** (*PVC Reverso*) como en **barra única degradada** (*v2*) y **filete blanco + halo difuminado** sobre oscuro.
- **Reajuste de Logo Bicolor + Alineación Izquierda de `"BY CUPA"` y Rediseño de Encabezado / Ajustes de Academia:**
  - Actualización de `LogoMiDoyang` y kit `marca/` con `"MI"` en negro/claro, `"D"` en rojo, `"O"` partida azul/roja, `"YANG"` en azul y `"BY CUPA"` alineado al lado izquierdo del logo, además de serie de 6 bocetos comparativos.
  - Corrección de botones de navegación superior (`Dashboard`, `Recepción`, `Padres`, `Instructor`) a pastillas compactas en una sola fila horizontal y rediseño completo de la vista **Ajustes de Academia** (`Identidad y Reglas` sin truncamientos + tabla estructurada de 14 cintas Kup/Poom/Dan con franja continua de extremo a extremo y edición por grado).
- **Dashboard Ejecutivo de Inicio, Control de Gastos Operativos (`GastoAcademia`) y Encabezado Institucional:**
  - Encabezado institucional en toda la aplicación con el logo oficial **`MI DOYANG / BY CUPA`** en la esquina superior izquierda y el **nombre de la academia centrado** en el encabezado.
  - Regeneración de los 3 botones principales en **pequeños módulos principales compactos** de acceso inmediato (*Recepción y Caja*, *Portal de Padres*, *Instructor en Tatami*).
  - Nuevo modelo de dominio `GastoAcademia` y `CategoriaGasto` en `core/lib/src/gastos.dart` integrado a `MotorDoyang` (`totalGastosVigentesCentavos`, `saldoPorCobrarTotalCentavos`, `balanceNetoCentavos`, bitácora y `outbox`).
  - Dashboard operativo de inicio con los 4 indicadores clave del dojang y 4 paneles en tiempo real: **Alumnos en la academia** (con `BeltWidget`, asistencias y adeudos), **Historial de ingresos**, **Sección interactiva de gastos** (`+ Registrar gasto`) y **Eventos próximos** (exámenes de cinta Kup/Poom/Dan y torneos).
- **Identidad Corporativa CUPA (`marca/` + `LogoMiDoyang`), Pantalla de Inicio y Progresión de 14 Cintas Kup:**
  - Kit oficial de marca en `marca/` (`mi-doyang-fondo-blanco.svg/.png`, `mi-doyang-fondo-oscuro.svg/.png`, `mi-doyang-transparente.svg/.png`, `mi-doyang-transparente-texto-claro.svg/.png`, `icono.svg`, `icono-play-512.png`) y widget vectorial exacto `LogoMiDoyang` (`app/lib/theme/logo_mi_doyang.dart`) respetando el formato oficial de **LOGOS CUPA** (`OVR CUPA` / `OSS CUPA` / `CUPA Taekwondo` / `OSS CUPA Pocket`): tipografía geométrica **Inter Bold** en mayúsculas, `"O"` como círculo sólido partido verticalmente azul/rojo sin anillo exterior, doble línea horizontal corporativa azul/roja de extremo a extremo y subtítulo centrado **`B Y   C U P A`**.
  - Pantalla de Inicio con fondo fotográfico de academia de Taekwondo, colores editables por academia (con verificación WCAG 2.1 AA) y tarjetas de acceso rápido por perfil.
  - Terminología oficial **Kup** y progresión de 14 cintas (`Blanca` a `Negra 1er Poom / 1er Dan`), dibujando las cintas avanzadas con franja horizontal al centro del color de la siguiente cinta (`BeltWidget`).
- **Backend Multi-Tenant Supabase + Tickets Térmicos ESC/POS y Comprobante Digital HTML/PDF:**
  - Migración SQL completa de las 20 tablas multi-tenant con Row Level Security (RLS) por `academia_id` y rol (`dueno`, `recepcion`, `instructor`, `tutor`) más RPC idempotente `procesar_pago_offline` (`supabase/migrations/0001_esquema_inicial.sql` y `supabase/README.md`).
  - Generador binario **ESC/POS** para impresoras térmicas de 58 mm y 80 mm con código QR nativo (`GS ( k`) y corte de papel (`core/lib/src/escpos_ticket.dart`), más comprobante digital HTML autocontenido listo para imprimir a PDF o compartir por WhatsApp.
  - Servicio `SincronizadorSupabase` y exportador local en `app/lib/servicios/servicio_tickets_y_sync.dart` conectados a Caja en Recepción.
  - Compilación y publicación del APK `mi-doyang-by-cupa-0.1.0.apk` en Google Drive.
- **App Flutter Multiplataforma (`app/`, Windows + Android) y Puerta de Calidad aprobada:**
  - Tema propio (`app/lib/theme/tema_doyang.dart`) con paleta *Papel Dobok / Chung / Hong*, validación WCAG 2.1 AA en personalización y fuente **Oswald (OFL)** empaquetada offline.
  - Componentes propios de Taekwondo: `BeltWidget` (faja `5:1` con costura, punta reservada en 20% derecho y cinta Poom rojinegra) y `TicketTermicoWidget` (80 mm / 58 mm con cifras tabulares, leyenda `(IMPORTES EN MXN)`, sello `PAGADO`/`CANCELADO` y QR verificable).
  - Las 3 experiencias vinculadas al mismo estado reactivo (`ControladorDoyang` + persistencia local atómica offline-first): **Recepción y Administración (Windows)** con los 6 módulos (`M1`–`M6`) y atajos `F2`/`F3`/`F4`, **Portal del Padre de Familia (Android)** multi-hijo con bandeja de tickets, grados, torneos y tienda de equipo, e **Instructor en Tatami (Android)** con pase de lista QR y alertas médicas autorizadas.
  - Revisiones pasadas: `revisor-diseno`, `revisor-codigo`, `legal-privacidad-mx`, `seguridad` y `cazador-de-bugs` (`flutter analyze` sin errores y **10/10 pruebas** en verde, incluyendo pantallas extremas `360×640 @ 130%` y `1024×720 @ 130%`).
- **Motor de Dominio (`core/`, Dart puro `mi_doyang_core`) y Puerta de Calidad aprobada:**
  - Implementación completa de `M1`–`M6` en centavos enteros (`int`), RBAC de 4 roles, protección anti-PAN/CVV, derechos ARCO (`exportarExpedienteArcoJson` y `ejecutarBajaArcoTutorOAlumno` con disociación contable y saneamiento de `colaOutbox`), verificación QR de tickets y exportación JSON/CSV para sistemas CUPA.
  - Resueltos `BUG-001` a `BUG-005` reportados por `cazador-de-bugs` y hallazgos de `seguridad` y `revisor-codigo` (`dart analyze` sin errores y **35/35 pruebas** en verde).
- **Bases del proyecto creadas** con la skill `nuevo-proyecto`:
  - Investigación de mercado y precios en México (`investigador` → `docs/research/competencia-precios.md`).
  - PRD v0.1 con los 6 módulos del sistema y criterios de aceptación (`producto` → `docs/prd.md`).
  - Decisiones arquitectónicas D-01 a D-12, arquitectura de 20 tablas multi-tenant con caja offline-first y matriz de riesgos (`arquitecto` → `docs/decisiones.md`, `docs/arquitectura.md`, `docs/riesgos.md`).
  - Plan de diseño visual y tokens verificados bajo WCAG 2.1 AA (`diseno-con-criterio` + `revisor-diseno` → `docs/diseno.md`).
  - Inventario de datos personales, avisos de privacidad (integral y simplificado) y contrato de encargo conforme a la LFPDPPP 2025 y Profeco (`legal-privacidad-mx` → `docs/privacidad.md`, `legal/`).
