// Datos médicos: qué campos son y cómo se borran cuando la familia retira su
// permiso. Lo usan el servidor local y el Worker de la nube.
type Fila = Record<string, unknown>;

const CAMPOS_MEDICOS = [
  'tipoSangreOpcional',
  'tipoSeguroOpcional',
  'numeroSeguroOpcional',
  'alergiasCuidadosOpcional',
  'diagnosticoOpcional',
  'infoMedicaImportanteOpcional',
  // Como vienen en una solicitud de inscripción.
  'alergiasOpcional',
  'infoImportanteOpcional',
  'medicamentosOpcional',
  'enfermedadesLesionesOpcional',
] as const;

export const REVOCAR_SALUD = 'REVOCAR_CONSENTIMIENTO_SALUD';

export interface CambioGuardado {
  entidadId: string;
  usuarioOrigen: string;
  payload: Fila;
}

const filas = (v: unknown): Fila[] =>
  Array.isArray(v) ? v.filter((x): x is Fila => typeof x === 'object' && x !== null) : [];

/** Una familia solo retira su propio permiso, no el de otra. */
export function puedeRevocarSalud(
  sesion: { rol: string; sub: string; tutorId?: string },
  tutorId: string,
): boolean {
  if (!tutorId) return false;
  if (sesion.rol !== 'tutor') return true;
  return sesion.tutorId === tutorId || sesion.sub === tutorId || sesion.sub === `tutor:${tutorId}`;
}

/** El payload sin datos médicos, o `null` si no traía ninguno. */
function sinDatosMedicos(payload: Fila): Fila | null {
  const limpio = { ...payload };
  let cambio = false;
  for (const campo of CAMPOS_MEDICOS) {
    if (limpio[campo] !== undefined && limpio[campo] !== null) {
      limpio[campo] = null;
      cambio = true;
    }
  }
  return cambio ? limpio : null;
}

const huellaNino = (f: Fila): string =>
  [f.nombre, f.apellidos, f.fechaNacimientoIso].map((x) => String(x ?? '').trim().toLowerCase()).join('|');

/** Los cambios guardados de esa familia que traen datos médicos, ya limpios. */
export function limpiarHistorialSalud<T extends CambioGuardado>(
  cambios: T[],
  estado: Fila | null,
  tutorId: string,
): Array<{ cambio: T; payload: Fila }> {
  const suyos = filas(estado?.alumnos).filter((a) => a.tutorId === tutorId);
  const hijos = new Set(suyos.map((a) => String(a.id)));
  // La solicitud pública llega sin familia: se reconoce por el niño.
  const ninos = new Set(suyos.map(huellaNino));
  for (const c of cambios) {
    if (c.payload.tutorId === tutorId && typeof c.payload.id === 'string') hijos.add(c.payload.id);
  }
  const salida: Array<{ cambio: T; payload: Fila }> = [];
  for (const cambio of cambios) {
    const p = cambio.payload;
    const esSuyo =
      hijos.has(cambio.entidadId) ||
      hijos.has(String(p.id ?? '')) ||
      hijos.has(String(p.alumnoId ?? '')) ||
      p.tutorId === tutorId ||
      p.tutorIdOpcional === tutorId ||
      cambio.usuarioOrigen === `tutor:${tutorId}` ||
      cambio.usuarioOrigen === tutorId ||
      ('nombreTutor' in p && ninos.has(huellaNino(p)));
    if (!esSuyo) continue;
    const payload = sinDatosMedicos(p);
    if (payload) salida.push({ cambio, payload });
  }
  return salida;
}

/** El estado completo sin los datos médicos de esa familia y con el permiso en no. */
export function limpiarEstadoSalud(estado: Fila, tutorId: string): Fila {
  const copia = { ...estado };
  if (Array.isArray(estado.alumnos)) {
    copia.alumnos = (estado.alumnos as Fila[]).map((a) =>
      a?.tutorId === tutorId ? (sinDatosMedicos(a) ?? a) : a,
    );
  }
  if (Array.isArray(estado.tutores)) {
    copia.tutores = (estado.tutores as Fila[]).map((t) =>
      t?.id === tutorId
        ? { ...t, consentimiento: { ...((t.consentimiento as Fila) ?? {}), consentimientoSaludExpreso: false } }
        : t,
    );
  }
  if (Array.isArray(estado.solicitudesInscripcion)) {
    copia.solicitudesInscripcion = (estado.solicitudesInscripcion as Fila[]).map((s) =>
      s?.tutorIdOpcional === tutorId ? { ...(sinDatosMedicos(s) ?? s), consentimientoSalud: false } : s,
    );
  }
  return copia;
}
