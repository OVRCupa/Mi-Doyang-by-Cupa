import type { RolUsuarioDoyang } from './auth.ts';
import { vistaSinodal } from './examen_sinodal.ts';

/**
 * Recorta el estado completo de la academia a lo que cada rol puede ver.
 *
 * - Dueño y recepción: todo.
 * - Tutor (papá/mamá): solo su ficha, sus hijos y lo de sus hijos. Nunca gastos,
 *   bitácora ni la cola interna. Lo público de la academia (grados, convocatorias,
 *   tienda, torneos) sí lo ve.
 * - Sinodal: solo su examen del día y los alumnos inscritos (nombre, edad y grado).
 * - Instructor: alumnos, asistencias, exámenes e historial de grados, sin nada de
 *   dinero. Los datos de salud de un alumno solo salen si su tutor dio el
 *   consentimiento expreso. De los tutores solo ve nombre, parentesco y WhatsApp.
 *
 * Nota: hoy no existe la asignación de clases a instructores, así que el instructor
 * ve a todos los alumnos de la academia. Cuando exista, aquí se filtra por clase.
 */

type Fila = Record<string, unknown>;

export interface SesionParaVista {
  rol: RolUsuarioDoyang;
  tutorId?: string;
  convocatoriaId?: string;
}

const CAMPOS_SALUD = [
  'tipoSangreOpcional',
  'alergiasCuidadosOpcional',
  'telefonoEmergenciaOpcional',
] as const;

const CAMPOS_TUTOR_PARA_INSTRUCTOR = ['id', 'nombreCompleto', 'parentesco', 'telefonoWhatsapp'] as const;

function lista(valor: unknown): Fila[] {
  return Array.isArray(valor)
    ? valor.filter((x): x is Fila => typeof x === 'object' && x !== null && !Array.isArray(x))
    : [];
}

function texto(valor: unknown): string | undefined {
  return typeof valor === 'string' ? valor : undefined;
}

function vistaTutor(snapshot: Fila, tutorId: string | undefined): Fila {
  if (!tutorId) {
    return vistaVacia(snapshot);
  }
  const alumnos = lista(snapshot.alumnos).filter((a) => a.tutorId === tutorId);
  const idsAlumnos = new Set(alumnos.map((a) => texto(a.id)).filter(Boolean));
  const deMisHijos = (f: Fila) => idsAlumnos.has(texto(f.alumnoId));
  const deMiFamilia = (f: Fila) => f.tutorId === tutorId || deMisHijos(f);

  return {
    ...snapshot,
    tutores: lista(snapshot.tutores).filter((t) => t.id === tutorId),
    alumnos,
    asistencias: lista(snapshot.asistencias).filter(deMisHijos),
    cargos: lista(snapshot.cargos).filter(deMiFamilia),
    tickets: lista(snapshot.tickets).filter((t) => t.tutorId === tutorId),
    gastos: [],
    inscripcionesExamen: lista(snapshot.inscripcionesExamen).filter(deMisHijos),
    historialGrados: lista(snapshot.historialGrados).filter(deMisHijos),
    pedidosEquipo: lista(snapshot.pedidosEquipo).filter(deMiFamilia),
    inscripcionesTorneo: lista(snapshot.inscripcionesTorneo).filter(deMiFamilia),
    colaOutbox: [],
    bitacoraAuditoria: [],
  };
}

function vistaInstructor(snapshot: Fila): Fila {
  const tutores = lista(snapshot.tutores);
  const conConsentimientoSalud = new Set(
    tutores
      .filter((t) => {
        const c = t.consentimiento;
        return typeof c === 'object' && c !== null && (c as Fila).consentimientoSaludExpreso === true;
      })
      .map((t) => texto(t.id)),
  );

  const alumnos = lista(snapshot.alumnos).map((a) => {
    if (conConsentimientoSalud.has(texto(a.tutorId))) {
      return a;
    }
    const copia: Fila = { ...a };
    for (const campo of CAMPOS_SALUD) {
      copia[campo] = null;
    }
    return copia;
  });

  const tutoresReducidos = tutores.map((t) => {
    const reducido: Fila = {};
    for (const campo of CAMPOS_TUTOR_PARA_INSTRUCTOR) {
      if (campo in t) reducido[campo] = t[campo];
    }
    return reducido;
  });

  return {
    ...snapshot,
    tutores: tutoresReducidos,
    alumnos,
    cargos: [],
    tickets: [],
    gastos: [],
    productosEquipo: [],
    pedidosEquipo: [],
    colaOutbox: [],
    bitacoraAuditoria: [],
  };
}

function vistaVacia(snapshot: Fila): Fila {
  return {
    ...snapshot,
    tutores: [],
    alumnos: [],
    asistencias: [],
    cargos: [],
    tickets: [],
    gastos: [],
    inscripcionesExamen: [],
    historialGrados: [],
    pedidosEquipo: [],
    inscripcionesTorneo: [],
    colaOutbox: [],
    bitacoraAuditoria: [],
  };
}

export function filtrarSnapshotPorRol(snapshot: Fila, sesion: SesionParaVista): Fila {
  switch (sesion.rol) {
    case 'dueno':
    case 'recepcion':
      return snapshot;
    case 'tutor':
      return vistaTutor(snapshot, sesion.tutorId);
    case 'instructor':
      return vistaInstructor(snapshot);
    case 'sinodal':
      return vistaSinodal(snapshot, sesion.convocatoriaId);
    default:
      return vistaVacia(snapshot);
  }
}

/** Roles que pueden ver el estado completo, el dinero y administrar celulares. */
export function esRolAdministrativo(rol: RolUsuarioDoyang): boolean {
  return rol === 'dueno' || rol === 'recepcion';
}
