/**
 * Acceso del sinodal el día del examen.
 *
 * El sinodal no es usuario de la academia: recepción o el dueño le muestran un QR
 * que solo sirve el día del examen y solo para esa convocatoria. Con él, la tablet
 * del sinodal ve a los alumnos inscritos a ese examen (nombre, edad, grado y su
 * número) y puede calificar. No ve dinero, datos de salud ni datos de los papás.
 */

type Fila = Record<string, unknown>;

/** Margen para cubrir todos los husos horarios de México (UTC-5 a UTC-8). */
const INICIO_DIA = 'T00:00:00-05:00';
const FIN_DIA = 'T23:59:59-08:00';

const FECHA_RE = /^\d{4}-\d{2}-\d{2}$/;

export interface VentanaDiaExamen {
  validoDesdeIso: string;
  expiraEnIso: string;
}

/**
 * Ventana en la que sirve el acceso del sinodal: todo el día del examen, en
 * cualquier huso horario de México. Devuelve null si la fecha no es válida.
 */
export function ventanaDiaExamen(fechaExamen: string): VentanaDiaExamen | null {
  const fecha = fechaExamen.slice(0, 10);
  if (!FECHA_RE.test(fecha)) {
    return null;
  }
  const desde = Date.parse(`${fecha}${INICIO_DIA}`);
  const hasta = Date.parse(`${fecha}${FIN_DIA}`);
  if (!Number.isFinite(desde) || !Number.isFinite(hasta)) {
    return null;
  }
  return {
    validoDesdeIso: new Date(desde).toISOString(),
    expiraEnIso: new Date(hasta).toISOString(),
  };
}

function lista(valor: unknown): Fila[] {
  return Array.isArray(valor)
    ? valor.filter((x): x is Fila => typeof x === 'object' && x !== null && !Array.isArray(x))
    : [];
}

function texto(valor: unknown): string | undefined {
  return typeof valor === 'string' ? valor : undefined;
}

/** Busca una convocatoria abierta de la academia. */
export function buscarConvocatoria(snapshot: Fila | null, convocatoriaId: string): Fila | null {
  if (!snapshot) return null;
  return lista(snapshot.convocatoriasExamen).find((c) => c.id === convocatoriaId) ?? null;
}

const CAMPOS_ALUMNO_PARA_SINODAL = [
  'id',
  'nombre',
  'apellidos',
  'fechaNacimientoIso',
  'sexoRama',
  'gradoActualId',
] as const;

const CAMPOS_INSCRIPCION_PARA_SINODAL = [
  'id',
  'convocatoriaId',
  'alumnoId',
  'gradoActualId',
  'gradoAspiradoId',
  'bloque',
  'numero',
  'presente',
  'evaluacionOpcional',
] as const;

function recortar(fila: Fila, campos: readonly string[]): Fila {
  const r: Fila = {};
  for (const c of campos) {
    if (c in fila) r[c] = fila[c];
  }
  return r;
}

/** Lo único que ve la tablet del sinodal: su examen y los alumnos inscritos. */
export function vistaSinodal(snapshot: Fila, convocatoriaId: string | undefined): Fila {
  const convocatoria = convocatoriaId ? buscarConvocatoria(snapshot, convocatoriaId) : null;
  const academia = typeof snapshot.academia === 'object' && snapshot.academia !== null ? (snapshot.academia as Fila) : {};
  if (!convocatoria) {
    return {
      academia: recortar(academia, ['id', 'nombre']),
      grados: [],
      convocatoriasExamen: [],
      inscripcionesExamen: [],
      alumnos: [],
    };
  }
  const inscripciones = lista(snapshot.inscripcionesExamen)
    .filter((i) => i.convocatoriaId === convocatoriaId)
    .map((i) => recortar(i, CAMPOS_INSCRIPCION_PARA_SINODAL));
  const idsAlumnos = new Set(inscripciones.map((i) => texto(i.alumnoId)).filter(Boolean));
  const alumnos = lista(snapshot.alumnos)
    .filter((a) => idsAlumnos.has(texto(a.id)))
    .map((a) => recortar(a, CAMPOS_ALUMNO_PARA_SINODAL));
  return {
    academia: recortar(academia, ['id', 'nombre', 'logoUrlOpcional']),
    grados: lista(snapshot.grados),
    convocatoriasExamen: [convocatoria],
    inscripcionesExamen: inscripciones,
    alumnos,
  };
}

export const OPERACIONES_PERMITIDAS_SINODAL = new Set<string>([
  'EVALUAR_EXAMEN_GRADO',
  'FIRMAR_BLOQUE_EXAMEN',
]);

/**
 * El sinodal solo escribe calificaciones y firmas de su propio examen.
 * Lanza PERMISO_DENEGADO si algún evento toca otro examen.
 */
export function validarEventosSinodal(
  eventos: Array<{ tipoOperacion: string; entidadId: string; payload: Fila }>,
  convocatoriaId: string | undefined,
  snapshot: Fila | null,
): void {
  if (!convocatoriaId) {
    throw new Error('PERMISO_DENEGADO: La sesión del sinodal no tiene examen asignado.');
  }
  const inscripcionesDelExamen = new Set(
    lista(snapshot?.inscripcionesExamen)
      .filter((i) => i.convocatoriaId === convocatoriaId)
      .map((i) => texto(i.id)),
  );
  for (const ev of eventos) {
    if (!OPERACIONES_PERMITIDAS_SINODAL.has(ev.tipoOperacion)) {
      throw new Error(
        `PERMISO_DENEGADO: El sinodal solo califica y firma su examen, no '${ev.tipoOperacion}'.`,
      );
    }
    const convPayload = texto(ev.payload.convocatoriaId);
    if (convPayload !== convocatoriaId) {
      throw new Error('PERMISO_DENEGADO: El sinodal solo puede calificar el examen al que fue invitado.');
    }
    if (ev.tipoOperacion === 'EVALUAR_EXAMEN_GRADO' && !inscripcionesDelExamen.has(ev.entidadId)) {
      throw new Error('PERMISO_DENEGADO: Ese alumno no está inscrito al examen del sinodal.');
    }
  }
}
