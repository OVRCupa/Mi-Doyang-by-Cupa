/**
 * Acceso del sinodal el día del examen.
 *
 * El sinodal no es usuario de la academia: recepción o el dueño le muestran un QR
 * que solo sirve el día del examen y solo para esa convocatoria. Con él, la tablet
 * del sinodal ve a los alumnos inscritos a ese examen (nombre, grado y su
 * número) y puede calificar. No recibe fecha de nacimiento ni sexo: no los usa. No ve dinero, datos de salud ni datos de los papás.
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
  // `2026-02-31` se recorre solo a marzo: no es una fecha válida.
  if (new Date(`${fecha}T00:00:00Z`).toISOString().slice(0, 10) !== fecha) {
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
  'gradoActualId',
] as const;

const CAMPOS_CONVOCATORIA_PARA_SINODAL = [
  'id',
  'academiaId',
  'titulo',
  'fechaIso',
  'sinodal',
  'cerrada',
  'bloques',
  'calificacionMinima',
  'numerosFijos',
  'rubrosActivos',
  'gruposExamen',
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

interface CambioDeTablet {
  tipoOperacion: string;
  entidadId: string;
  creadoEnIso: string;
  payload: Fila;
}

const esFila = (v: unknown): v is Fila => typeof v === 'object' && v !== null && !Array.isArray(v);

/** ¿Los alumnos que cubre la firma siguen siendo los mismos? */
function cubreALosMismos(alumnos: unknown, inscripciones: Fila[]): boolean {
  if (!esFila(alumnos)) return true;
  return Object.entries(alumnos).every(([id, alumnoId]) =>
    inscripciones.some((i) => i.id === id && i.alumnoId === alumnoId),
  );
}

/**
 * Suma a la vista lo que ya mandaron las tablets y la computadora todavía no
 * aplica. Así, una tablet que vuelve a entrar ve sus propias calificaciones.
 */
export function ponerCambiosRecientes(vista: Fila, cambios: CambioDeTablet[]): Fila {
  const convocatoria = lista(vista.convocatoriasExamen)[0];
  if (!convocatoria || cambios.length === 0) return vista;
  const inscripciones = lista(vista.inscripcionesExamen).map((i) => ({ ...i }));
  let bloques = lista(convocatoria.bloques);
  for (const c of cambios) {
    if (c.payload.convocatoriaId !== convocatoria.id) continue;
    if (c.tipoOperacion === 'FIRMAR_BLOQUE_EXAMEN') {
      // La vista no trae a quien pidió ARCO: aquí solo cuenta si alguien cambió.
      const alumnos = esFila(c.payload.alumnos) ? c.payload.alumnos : {};
      if (inscripciones.some((i) => i.id in alumnos && alumnos[i.id] !== i.alumnoId)) continue;
      bloques = bloques.map((b) =>
        b.numero === c.payload.bloque && !b.firmadoEnIsoOpcional
          ? { ...b, firmadoPorOpcional: c.payload.firmadoPor, firmadoEnIsoOpcional: c.payload.firmadoEnIso }
          : b,
      );
      continue;
    }
    const insc: Fila | undefined = inscripciones.find((i) => i.id === c.entidadId);
    const cambio = c.payload.cambio;
    if (c.tipoOperacion !== 'EVALUAR_EXAMEN_GRADO' || !insc || !esFila(cambio)) continue;
    if (c.payload.alumnoId && c.payload.alumnoId !== insc.alumnoId) continue;
    const previa: Fila = esFila(insc.evaluacionOpcional) ? insc.evaluacionOpcional : {};
    const juntar = (campo: string): Fila => ({
      ...(esFila(previa[campo]) ? previa[campo] : {}),
      ...(esFila(cambio[campo]) ? cambio[campo] : {}),
    });
    insc.evaluacionOpcional = {
      ...previa,
      ...cambio,
      calificaciones: juntar('calificaciones'),
      notasPorSeccion: juntar('notasPorSeccion'),
      evaluadoEnIso: c.creadoEnIso,
    };
  }
  return {
    ...vista,
    convocatoriasExamen: [{ ...convocatoria, bloques }],
    inscripcionesExamen: inscripciones,
  };
}

/** Lo único que ve la tablet del sinodal: su examen y los alumnos inscritos. */
export function vistaSinodal(
  snapshot: Fila,
  convocatoriaId: string | undefined,
  usuarioId?: string,
): Fila {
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
  const bloqueados = new Set(
    lista(snapshot.alumnos)
      .filter((a) => a.bloqueadoArco === true)
      .map((a) => texto(a.id)),
  );
  const inscripciones = lista(snapshot.inscripcionesExamen)
    .filter((i) => i.convocatoriaId === convocatoriaId && !bloqueados.has(texto(i.alumnoId)))
    .map((i) => recortar(i, CAMPOS_INSCRIPCION_PARA_SINODAL));
  const idsAlumnos = new Set(inscripciones.map((i) => texto(i.alumnoId)).filter(Boolean));
  const alumnos = lista(snapshot.alumnos)
    .filter((a) => idsAlumnos.has(texto(a.id)) && a.bloqueadoArco !== true)
    .map((a) => recortar(a, CAMPOS_ALUMNO_PARA_SINODAL));
  return {
    academia: recortar(academia, ['id', 'nombre', 'logoUrlOpcional']),
    grados: lista(snapshot.grados),
    convocatoriasExamen: [recortar(convocatoria, CAMPOS_CONVOCATORIA_PARA_SINODAL)],
    inscripcionesExamen: inscripciones,
    alumnos,
    // Lo que mandó esta tablet y la computadora no aceptó, con su motivo.
    avisos: usuarioId
      ? lista(snapshot.cambiosOmitidos).filter((c) => c.usuarioOrigen === usuarioId)
      : [],
  };
}

export const OPERACIONES_PERMITIDAS_SINODAL = new Set<string>([
  'EVALUAR_EXAMEN_GRADO',
  'FIRMAR_BLOQUE_EXAMEN',
]);

/** Quién firma lo dice la sesión de la tablet, no lo que venga escrito en el evento. */
export function sellarFirmasSinodal<T extends { tipoOperacion: string; payload: Fila }>(
  eventos: T[],
  sesion: { nombre: string; dispositivoId?: string },
): T[] {
  return eventos.map((ev) => {
    if (ev.tipoOperacion !== 'FIRMAR_BLOQUE_EXAMEN') return ev;
    const escrito = texto(ev.payload.firmadoPor)?.trim().slice(0, 120);
    return {
      ...ev,
      payload: {
        ...ev.payload,
        firmadoPor:
          escrito && escrito !== sesion.nombre ? `${escrito} (QR de ${sesion.nombre})` : sesion.nombre,
        firmadoEnDispositivo: sesion.dispositivoId ?? null,
      },
    };
  });
}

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
  const inscripciones = lista(snapshot?.inscripcionesExamen).filter(
    (i) => i.convocatoriaId === convocatoriaId,
  );
  const inscripcionesDelExamen = new Map(inscripciones.map((i) => [texto(i.id), i.alumnoId]));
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
    // Si reemplazaron los datos, el mismo id puede ser ahora de otra persona.
    const alumno = ev.payload.alumnoId;
    if (
      ev.tipoOperacion === 'EVALUAR_EXAMEN_GRADO' &&
      alumno &&
      alumno !== inscripcionesDelExamen.get(ev.entidadId)
    ) {
      throw new Error('PERMISO_DENEGADO: Esa calificación era de otro alumno. Vuelve a entrar con un QR nuevo.');
    }
    if (
      ev.tipoOperacion === 'FIRMAR_BLOQUE_EXAMEN' &&
      !cubreALosMismos(ev.payload.alumnos, inscripciones)
    ) {
      throw new Error('PERMISO_DENEGADO: Esa firma era de un bloque con otros alumnos. Vuelve a entrar con un QR nuevo.');
    }
  }
}
