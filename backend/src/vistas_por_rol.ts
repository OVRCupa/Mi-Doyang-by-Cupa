import type { RolUsuarioDoyang } from './auth.ts';
import { vistaSinodal } from './examen_sinodal.ts';

/**
 * Recorta el estado completo de la academia a lo que cada rol puede ver.
 *
 * - Dueño y recepción: todo.
 * - Tutor (papá/mamá): solo su ficha, sus hijos y lo de sus hijos. Nunca gastos,
 *   bitácora ni la cola interna. Lo público de la academia (grados, convocatorias,
 *   tienda, torneos) sí lo ve.
 * - Sinodal: solo su examen del día y los alumnos inscritos (nombre y grado).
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
  sub?: string;
}

/*
 * Listas permitidas: lo que no está aquí no sale. Así, un dato nuevo en el estado
 * de la academia (por ejemplo, un sueldo) no llega a los celulares por descuido.
 */
const ACADEMIA_PARA_TUTOR = [
  'id',
  'nombre',
  'lema',
  'telefono',
  'direccion',
  'colorPrimarioHex',
  'prefijoCaja',
  'diaLimitePago',
  'mensualidadBaseCentavos',
  'inscripcionCentavos',
  'recargoMoraCentavos',
  'descuentoSegundoHermanoPct',
  'descuentoTercerHermanoPct',
  'leyendaTicket',
  'logoBase64Opcional',
] as const;

const ACADEMIA_PARA_INSTRUCTOR = [
  'id',
  'nombre',
  'lema',
  'telefono',
  'direccion',
  'colorPrimarioHex',
  'logoBase64Opcional',
] as const;

const GRADO = [
  'id',
  'orden',
  'codigo',
  'nombre',
  'colorBaseHex',
  'colorPuntaHex',
  'esPoom',
  'mesesMinimos',
  'asistenciasMinimas',
  'porcentajeAsistenciaMinimo',
] as const;

const CAMPOS_SALUD = [
  'tipoSangreOpcional',
  'alergiasCuidadosOpcional',
  'tipoSeguroOpcional',
  'numeroSeguroOpcional',
  'diagnosticoOpcional',
  'infoMedicaImportanteOpcional',
  'telefonoEmergenciaOpcional',
] as const;

const ALUMNO = [
  'id',
  'academiaId',
  'tutorId',
  'nombre',
  'apellidos',
  'fechaNacimientoIso',
  'sexoRama',
  'pesoKgOpcional',
  'gradoActualId',
  'fechaUltimoGradoIso',
  'asistenciasEnGradoActual',
  'horarioGrupo',
  'gruposIds',
  'activo',
  'bloqueadoArco',
  ...CAMPOS_SALUD,
  'codigoQr',
] as const;

/** Lo que paga cada hijo: lo ve su familia, no el instructor. */
const ALUMNO_PARA_FAMILIA = [
  ...ALUMNO,
  'cuotaMensualCentavosOpcional',
  'cuotaExamenCentavosOpcional',
  'cuotaTorneoCentavosOpcional',
] as const;

const TUTOR = [
  'id',
  'academiaId',
  'nombreCompleto',
  'telefonoWhatsapp',
  'correo',
  'parentesco',
  'consentimiento',
  'bloqueadoArco',
] as const;

const CAMPOS_TUTOR_PARA_INSTRUCTOR = ['id', 'nombreCompleto', 'parentesco', 'telefonoWhatsapp'] as const;

const ASISTENCIA = [
  'id',
  'academiaId',
  'alumnoId',
  'fechaDiaIso',
  'registradaEnIso',
  'metodo',
  'estado',
  'grupoIdOpcional',
] as const;

const CARGO = [
  'id',
  'academiaId',
  'tutorId',
  'alumnoId',
  'tipo',
  'concepto',
  'periodoOpcional',
  'subtotalCentavos',
  'descuentoCentavos',
  'recargoCentavos',
  'totalCentavos',
  'pagadoCentavos',
  'saldoCentavos',
  'fechaVencimientoIso',
  'referenciaOrigenId',
  'estado',
] as const;

const TICKET = [
  'id',
  'folio',
  'academiaId',
  'tutorId',
  'emitidoEnIso',
  'metodoPago',
  'referenciaPagoOpcional',
  'lineas',
  'totalPagadoCentavos',
  'cancelado',
  'motivoCancelacionOpcional',
  'folioReversoOpcional',
  'codigoVerificacionQr',
] as const;

const CONVOCATORIA = [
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

const INSCRIPCION_EXAMEN = [
  'id',
  'convocatoriaId',
  'alumnoId',
  'gradoActualId',
  'gradoAspiradoId',
  'consentimientoTutorAceptado',
  'evaluacionOpcional',
  'bloque',
  'numero',
  'presente',
] as const;

const HISTORIAL = ['id', 'alumnoId', 'gradoId', 'obtenidoEnIso', 'sinodal', 'convocatoriaIdOpcional'] as const;

const PRODUCTO = [
  'id',
  'academiaId',
  'nombre',
  'categoria',
  'talla',
  'precioCentavos',
  'existencias',
  'activo',
] as const;

const PEDIDO = [
  'id',
  'academiaId',
  'alumnoId',
  'tutorId',
  'productoId',
  'nombreProductoSnapshot',
  'tallaSnapshot',
  'cantidad',
  'precioUnitarioCentavos',
  'totalCentavos',
  'cargoId',
  'estadoEntrega',
  'creadoEnIso',
  'entregadoEnIsoOpcional',
] as const;

const TORNEO = [
  'id',
  'academiaId',
  'nombre',
  'sede',
  'fechaEventoIso',
  'fechaLimiteInscripcionIso',
  'cuotaCentavos',
  'abierto',
] as const;

const TORNEO_PARA_INSTRUCTOR = TORNEO.filter((c) => c !== 'cuotaCentavos');

const INSCRIPCION_TORNEO = [
  'id',
  'torneoId',
  'alumnoId',
  'tutorId',
  'modalidad',
  'pesoKgRegistrado',
  'gradoIdAlInscribir',
  'categoriaDivision',
  'responsivaTutorAceptada',
  'responsivaAceptadaEnIso',
  'medalla',
  'notasResultado',
] as const;

function recortar(fila: unknown, campos: readonly string[]): Fila {
  const r: Fila = {};
  if (typeof fila !== 'object' || fila === null) return r;
  for (const c of campos) {
    if (c in fila) r[c] = (fila as Fila)[c];
  }
  return r;
}

function recortarTodos(valor: unknown, campos: readonly string[], filtro: (f: Fila) => boolean = () => true): Fila[] {
  return lista(valor)
    .filter(filtro)
    .map((f) => recortar(f, campos));
}

function lista(valor: unknown): Fila[] {
  return Array.isArray(valor)
    ? valor.filter((x): x is Fila => typeof x === 'object' && x !== null && !Array.isArray(x))
    : [];
}

function texto(valor: unknown): string | undefined {
  return typeof valor === 'string' ? valor : undefined;
}

const sinBloqueoArco = (f: Fila) => f.bloqueadoArco !== true;

const GRUPO_PARA_FAMILIA = [
  'id',
  'academiaId',
  'nombre',
  'nivel',
  'diasTexto',
  'horaInicio',
  'horaFin',
  'horarioPorDia',
  'alumnosIds',
  'activo',
] as const;

function vistaTutor(snapshot: Fila, tutorId: string | undefined): Fila {
  const tutor = lista(snapshot.tutores).find((t) => t.id === tutorId);
  if (!tutorId || !tutor || !sinBloqueoArco(tutor)) {
    return vistaVacia(snapshot);
  }
  const alumnos = recortarTodos(
    snapshot.alumnos,
    ALUMNO_PARA_FAMILIA,
    (a) => a.tutorId === tutorId && sinBloqueoArco(a),
  );
  const idsAlumnos = new Set(alumnos.map((a) => texto(a.id)).filter(Boolean));
  const deMisHijos = (f: Fila) => idsAlumnos.has(texto(f.alumnoId));
  const deMiFamilia = (f: Fila) => f.tutorId === tutorId || deMisHijos(f);
  // De cada grupo, solo sus hijos: nunca quién más entrena ahí.
  const gruposAcademia = recortarTodos(
    snapshot.gruposAcademia,
    GRUPO_PARA_FAMILIA,
    (g) =>
      g.activo !== false &&
      Array.isArray(g.alumnosIds) &&
      g.alumnosIds.some((id) => idsAlumnos.has(texto(id))),
  ).map((g) => ({
    ...g,
    alumnosIds: (g.alumnosIds as unknown[]).filter((id) => idsAlumnos.has(texto(id))),
  }));
  const gruposHijosIds = new Set(gruposAcademia.map((g) => texto(g.id)).filter(Boolean));
  const eventosCalendario = lista(snapshot.eventosCalendario)
    .filter((e) => {
      if (e.destino === 'general') return true;
      if (e.destino === 'grupos' && Array.isArray(e.gruposIds)) {
        return e.gruposIds.some((id) => gruposHijosIds.has(texto(id)));
      }
      if (e.destino === 'alumnos' && Array.isArray(e.alumnosIds)) {
        return e.alumnosIds.some((id) => idsAlumnos.has(texto(id)));
      }
      return false;
    })
    .map((e) => ({
      ...e,
      gruposIds: Array.isArray(e.gruposIds)
          ? e.gruposIds.filter((id) => gruposHijosIds.has(texto(id)))
          : [],
      alumnosIds: Array.isArray(e.alumnosIds)
          ? e.alumnosIds.filter((id) => idsAlumnos.has(texto(id)))
          : [],
    }));

  return {
    ...vistaVacia(snapshot),
    academia: recortar(snapshot.academia, ACADEMIA_PARA_TUTOR),
    grados: recortarTodos(snapshot.grados, [...GRADO, 'costoExamenCentavos']),
    tutores: [recortar(tutor, TUTOR)],
    alumnos,
    asistencias: recortarTodos(snapshot.asistencias, ASISTENCIA, deMisHijos),
    cargos: recortarTodos(snapshot.cargos, CARGO, deMiFamilia),
    tickets: recortarTodos(snapshot.tickets, TICKET, (t) => t.tutorId === tutorId),
    convocatoriasExamen: recortarTodos(snapshot.convocatoriasExamen, CONVOCATORIA),
    inscripcionesExamen: recortarTodos(
      snapshot.inscripcionesExamen,
      [...INSCRIPCION_EXAMEN, 'cargoId'],
      deMisHijos,
    ),
    historialGrados: recortarTodos(snapshot.historialGrados, HISTORIAL, deMisHijos),
    productosEquipo: recortarTodos(snapshot.productosEquipo, PRODUCTO),
    pedidosEquipo: recortarTodos(snapshot.pedidosEquipo, PEDIDO, deMiFamilia),
    torneos: recortarTodos(snapshot.torneos, TORNEO),
    inscripcionesTorneo: recortarTodos(
      snapshot.inscripcionesTorneo,
      [...INSCRIPCION_TORNEO, 'cargoId'],
      deMiFamilia,
    ),
    gruposAcademia,
    eventosCalendario,
  };
}

const GRUPO_ACADEMIA = [
  'id',
  'academiaId',
  'nombre',
  'nivel',
  'ramaOpcional',
  'diasTexto',
  'horarioPorDia',
  'instructorId',
  'instructoresIds',
  'alumnosIds',
  // Nombres de versiones anteriores de la app.
  'rama',
  'dias',
  'horaInicio',
  'horaFin',
  'instructorIdOpcional',
  'instructorNombreOpcional',
  'activo',
] as const;

function vistaInstructor(snapshot: Fila, instructorUsuarioId?: string): Fila {
  const tutores = lista(snapshot.tutores).filter(sinBloqueoArco);
  const conConsentimientoSalud = new Set(
    tutores
      .filter((t) => {
        const c = t.consentimiento;
        return typeof c === 'object' && c !== null && (c as Fila).consentimientoSaludExpreso === true;
      })
      .map((t) => texto(t.id)),
  );

  const gruposTodos = lista(snapshot.gruposAcademia);
  const loDa = (g: Fila) =>
    texto(g.instructorId) === instructorUsuarioId ||
    texto(g.instructorIdOpcional) === instructorUsuarioId ||
    (Array.isArray(g.instructoresIds) && g.instructoresIds.includes(instructorUsuarioId));
  const gruposDelInstructor = instructorUsuarioId ? gruposTodos.filter(loDa) : gruposTodos;
  const idsAlumnosEnMisGrupos = new Set<string>();
  for (const g of gruposDelInstructor) {
    const ids = Array.isArray(g.alumnosIds) ? g.alumnosIds : [];
    for (const id of ids) {
      if (typeof id === 'string') idsAlumnosEnMisGrupos.add(id);
    }
  }

  const alumnos = recortarTodos(snapshot.alumnos, ALUMNO, sinBloqueoArco).map((a) => {
    const tienePermisoSalud = conConsentimientoSalud.has(texto(a.tutorId));
    const esDeSuGrupo =
      !instructorUsuarioId ||
      gruposTodos.length === 0 ||
      idsAlumnosEnMisGrupos.has(texto(a.id));
    if (!tienePermisoSalud || !esDeSuGrupo) {
      for (const campo of CAMPOS_SALUD) a[campo] = null;
    }
    return a;
  });
  const idsAlumnos = new Set(alumnos.map((a) => texto(a.id)));
  const visible = (f: Fila) => idsAlumnos.has(texto(f.alumnoId));
  // La app todavía no liga los grupos con la cuenta del instructor. Si ninguno
  // es suyo ve todos, para poder pasar lista; los datos de salud siguen ocultos.
  const gruposAcademia = recortarTodos(
    snapshot.gruposAcademia,
    GRUPO_ACADEMIA,
    (g) => gruposDelInstructor.length === 0 || gruposDelInstructor.includes(g),
  );
  const misGruposIds = new Set(gruposAcademia.map((g) => texto(g.id)).filter(Boolean));
  const eventosCalendario = lista(snapshot.eventosCalendario).filter((e) => {
    if (e.destino === 'general') return true;
    if (instructorUsuarioId && e.creadoPorUsuarioId === instructorUsuarioId) return true;
    if (e.destino === 'grupos' && Array.isArray(e.gruposIds)) {
      return e.gruposIds.some((id) => misGruposIds.has(texto(id)));
    }
    return false;
  });

  return {
    ...vistaVacia(snapshot),
    academia: recortar(snapshot.academia, ACADEMIA_PARA_INSTRUCTOR),
    grados: recortarTodos(snapshot.grados, GRADO),
    tutores: tutores.map((t) => recortar(t, CAMPOS_TUTOR_PARA_INSTRUCTOR)),
    alumnos,
    asistencias: recortarTodos(snapshot.asistencias, ASISTENCIA, visible),
    convocatoriasExamen: recortarTodos(snapshot.convocatoriasExamen, CONVOCATORIA),
    inscripcionesExamen: recortarTodos(snapshot.inscripcionesExamen, INSCRIPCION_EXAMEN, visible),
    historialGrados: recortarTodos(snapshot.historialGrados, HISTORIAL, visible),
    torneos: recortarTodos(snapshot.torneos, TORNEO_PARA_INSTRUCTOR),
    inscripcionesTorneo: recortarTodos(snapshot.inscripcionesTorneo, INSCRIPCION_TORNEO, visible),
    gruposAcademia,
    eventosCalendario,
  };
}

function vistaVacia(snapshot: Fila): Fila {
  return {
    academia: recortar(snapshot.academia, ['id', 'nombre', 'lema', 'colorPrimarioHex', 'logoBase64Opcional']),
    grados: [],
    tutores: [],
    alumnos: [],
    asistencias: [],
    cargos: [],
    tickets: [],
    gastos: [],
    convocatoriasExamen: [],
    inscripcionesExamen: [],
    historialGrados: [],
    productosEquipo: [],
    pedidosEquipo: [],
    torneos: [],
    inscripcionesTorneo: [],
    puestosPersonal: [],
    personalAcademia: [],
    pagosSueldo: [],
    gruposAcademia: [],
    eventosCalendario: [],
    colaOutbox: [],
    bitacoraAuditoria: [],
  };
}

export function filtrarSnapshotPorRol(snapshot: Fila, sesion: SesionParaVista): Fila {
  switch (sesion.rol) {
    case 'dueno':
      return snapshot;
    case 'recepcion':
      return {
        ...snapshot,
        puestosPersonal: [],
        personalAcademia: [],
        pagosSueldo: [],
      };
    case 'tutor':
      return vistaTutor(snapshot, sesion.tutorId);
    case 'instructor':
      return vistaInstructor(snapshot, sesion.sub);
    case 'sinodal':
      return vistaSinodal(snapshot, sesion.convocatoriaId, sesion.sub);
    default:
      return vistaVacia(snapshot);
  }
}

/** Roles que pueden ver el estado completo, el dinero y administrar celulares. */
export function esRolAdministrativo(rol: RolUsuarioDoyang): boolean {
  return rol === 'dueno' || rol === 'recepcion';
}
