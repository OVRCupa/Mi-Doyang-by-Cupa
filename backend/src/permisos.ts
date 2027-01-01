// Qué puede mandar cada rol. Lo usan el servidor local y el Worker de la nube.
import type { RolUsuarioDoyang } from './auth.ts';
import { OPERACIONES_PERMITIDAS_SINODAL } from './examen_sinodal.ts';

const OPERACIONES_SOLO_DUENO = new Set<string>([
  'ACTUALIZAR_ACADEMIA',
  'GUARDAR_GRADO_CINTA',
  'EJECUTAR_BAJA_ARCO',
  'BAJA_BLOQUEO_ARCO',
  'GUARDAR_PUESTO_PERSONAL',
  'GUARDAR_PERSONAL_ACADEMIA',
  'REGISTRAR_PAGO_SUELDO',
  'DESMARCAR_PAGO_SUELDO',
  'ANULAR_CARGO',
]);

const OPERACIONES_SOLO_ADMINISTRACION = new Set<string>([
  'EMITIR_TICKET_PAGO',
  'CANCELAR_TICKET_PAGO',
  'REGISTRAR_GASTO',
  'CANCELAR_GASTO',
  'REGISTRAR_TUTOR',
  'REGISTRAR_ALUMNO',
  'REGISTRAR_CARGO',
  'GENERAR_CARGO_MENSUALIDAD',
  'APLICAR_RECARGO_MORA',
  'CERRAR_CAJA',
  'CREAR_CONVOCATORIA_EXAMEN',
  'GUARDAR_PRODUCTO_EQUIPO',
  'ENTREGAR_PEDIDO_EQUIPO',
  'CREAR_TORNEO',
  'REVOCAR_CONSENTIMIENTO_SALUD',
  'GUARDAR_GRUPO_ACADEMIA',
  'ASIGNAR_GRUPOS_ALUMNO',
  'ATENDER_SOLICITUD_INSCRIPCION',
  'GUARDAR_PROSPECTO',
]);

const OPERACIONES_PERMITIDAS_INSTRUCTOR = new Set<string>([
  'REGISTRAR_ASISTENCIA',
  'EVALUAR_EXAMEN_GRADO',
]);

const OPERACIONES_PERMITIDAS_TUTOR = new Set<string>([
  'CREAR_PEDIDO_EQUIPO',
  'INSCRIBIR_TORNEO',
  'INSCRIBIR_ALUMNO_TORNEO',
  'INSCRIBIR_ALUMNO_EXAMEN',
  'SOLICITAR_INSCRIPCION',
  'ACTUALIZAR_SALUD_ALUMNO',
  'REVOCAR_CONSENTIMIENTO_SALUD',
]);

export function validarPermisoRolOperacion(rol: RolUsuarioDoyang, tipoOperacion: string): void {
  if (!tipoOperacion || !tipoOperacion.trim()) {
    throw new Error('PERMISO_DENEGADO: Tipo de operación vacío o inválido.');
  }
  if (OPERACIONES_SOLO_DUENO.has(tipoOperacion)) {
    if (rol !== 'dueno') {
      throw new Error(
        `PERMISO_DENEGADO: Solo el rol 'dueno' está autorizado para ejecutar '${tipoOperacion}'.`,
      );
    }
    return;
  }
  // La familia también retira su propio permiso; de quién es lo revisa cada
  // servidor con `puedeRevocarSalud`.
  if (
    OPERACIONES_SOLO_ADMINISTRACION.has(tipoOperacion) &&
    !(rol === 'tutor' && OPERACIONES_PERMITIDAS_TUTOR.has(tipoOperacion))
  ) {
    if (rol !== 'dueno' && rol !== 'recepcion') {
      throw new Error(
        `PERMISO_DENEGADO: El rol '${rol}' no está autorizado para ejecutar '${tipoOperacion}'.`,
      );
    }
    return;
  }
  if (rol === 'instructor') {
    if (!OPERACIONES_PERMITIDAS_INSTRUCTOR.has(tipoOperacion)) {
      throw new Error(
        `PERMISO_DENEGADO: El rol 'instructor' solo puede ejecutar operaciones de tatami, no '${tipoOperacion}'.`,
      );
    }
    return;
  }
  if (rol === 'sinodal') {
    if (!OPERACIONES_PERMITIDAS_SINODAL.has(tipoOperacion)) {
      throw new Error(
        `PERMISO_DENEGADO: El sinodal solo califica y firma su examen, no '${tipoOperacion}'.`,
      );
    }
    return;
  }
  if (rol === 'tutor') {
    if (!OPERACIONES_PERMITIDAS_TUTOR.has(tipoOperacion)) {
      throw new Error(
        `PERMISO_DENEGADO: El rol 'tutor' no está autorizado para ejecutar '${tipoOperacion}'.`,
      );
    }
    return;
  }
  if (rol !== 'dueno' && rol !== 'recepcion') {
    throw new Error(
      `PERMISO_DENEGADO: El rol '${rol}' no está reconocido para ejecutar '${tipoOperacion}'.`,
    );
  }
}
