import { mkdirSync } from 'node:fs';
import { dirname } from 'node:path';
import { DatabaseSync } from 'node:sqlite';
import type { RolUsuarioDoyang } from './auth.ts';
import { hashPasswordScrypt, verificarPasswordScrypt } from './auth.ts';
import { OPERACIONES_PERMITIDAS_SINODAL } from './examen_sinodal.ts';

export interface EventoOutboxSync {
  id: string;
  academiaId: string;
  tipoOperacion: string;
  entidadId: string;
  creadoEnIso: string;
  payload: Record<string, unknown>;
}

export interface UsuarioRegistrado {
  id: string;
  academiaId: string;
  correo: string;
  nombre: string;
  rol: RolUsuarioDoyang;
  tutorIdOpcional?: string;
}

export interface ResumenSqlAcademia {
  academiaId: string;
  nombreAcademia: string;
  ticketsVigentesCount: number;
  totalCobradoCentavos: number;
  gastosVigentesCount: number;
  totalGastosCentavos: number;
  balanceNetoCentavos: number;
  eventosSincronizadosCount: number;
}

export interface VerificacionTicketPublica {
  encontrado: boolean;
  folio?: string;
  academiaId?: string;
  totalPagadoCentavos?: number;
  metodoPago?: string;
  emitidoEnIso?: string;
  cancelado?: boolean;
  codigoVerificacionQr?: string;
}

export interface ResultadoLoteOutbox {
  procesadosNuevos: number;
  duplicadosIgnorados: number;
  totalRecibidos: number;
}

export interface UsuarioBasico {
  id: string;
  academiaId: string;
  nombre: string;
  rol: RolUsuarioDoyang;
  activo: boolean;
}

/** De quién es un código o un celular vinculado: un instructor o una familia (tutor). */
export interface TitularVinculacion {
  rol: 'instructor' | 'tutor';
  academiaId: string;
  /** Solo instructores: su usuario en usuarios_academia. */
  usuarioId?: string;
  /** Solo familias: el tutor del estado de la academia. */
  tutorId?: string;
  nombre: string;
}

export interface DispositivoVinculado {
  id: string;
  rol: 'instructor' | 'tutor' | 'sinodal';
  usuarioId: string | null;
  tutorId: string | null;
  titular: string;
  nombre: string;
  vinculadoEnIso: string;
  revocado: boolean;
}

/** QR del sinodal: sirve solo el día del examen y solo para esa convocatoria. */
export interface NuevoAccesoSinodal {
  hashCodigo: string;
  academiaId: string;
  convocatoriaId: string;
  nombreSinodal: string;
  creadoPor: string;
  validoDesdeIso: string;
  expiraEnIso: string;
}

export interface AccesoSinodalConsumido {
  academiaId: string;
  convocatoriaId: string;
  nombreSinodal: string;
  expiraEnIso: string;
}

/** Lo que un celular o tablet mandó y la computadora todavía tiene que aplicar. */
export interface CambioParaComputadora {
  secuencia: number;
  id: string;
  tipoOperacion: string;
  entidadId: string;
  payload: Record<string, unknown>;
  rolOrigen: string;
  usuarioOrigen: string;
  creadoEnIso: string;
  recibidoEnIso: string;
}

/** Roles cuyos cambios la computadora tiene que traer y aplicar. */
const ROLES_QUE_MANDAN_CAMBIOS = new Set<string>(['instructor', 'sinodal', 'tutor']);

export interface RepositorioDoyang {
  readonly motor: 'sqlite' | 'postgres';
  inicializar(): Promise<void>;
  sembrarDemoDesarrollo(): Promise<void>;
  autenticarUsuario(correo: string, password: string): Promise<UsuarioRegistrado | null>;
  procesarLoteOutbox(
    academiaId: string,
    usuarioId: string,
    rol: RolUsuarioDoyang,
    eventos: EventoOutboxSync[],
    snapshotOpcional?: Record<string, unknown>,
  ): Promise<ResultadoLoteOutbox>;
  obtenerResumenAcademia(academiaId: string): Promise<ResumenSqlAcademia | null>;
  obtenerSnapshotAcademia(academiaId: string): Promise<Record<string, unknown> | null>;
  /**
   * Cambios que mandaron celulares y tablets (instructor, sinodal, familia)
   * después de `desdeSecuencia`, en el orden en que llegaron.
   */
  listarCambiosParaComputadora(
    academiaId: string,
    desdeSecuencia: number,
    limite: number,
  ): Promise<CambioParaComputadora[]>;
  verificarTicketPorFolio(academiaId: string, folio: string): Promise<VerificacionTicketPublica>;
  obtenerUsuario(usuarioId: string): Promise<UsuarioBasico | null>;
  /** Guarda un código de un solo uso (solo su hash) para vincular un celular. */
  guardarCodigoVinculacion(
    hashCodigo: string,
    titular: TitularVinculacion,
    creadoPor: string,
    expiraEnIso: string,
  ): Promise<void>;
  /**
   * Marca el código como usado y crea el celular vinculado en un solo paso.
   * Devuelve de quién es, o null si no existe, ya se usó o venció.
   */
  consumirCodigoVinculacion(
    hashCodigo: string,
    dispositivoId: string,
    nombreDispositivo: string,
    ahoraIso: string,
  ): Promise<TitularVinculacion | null>;
  listarDispositivos(academiaId: string): Promise<DispositivoVinculado[]>;
  revocarDispositivo(academiaId: string, dispositivoId: string, ahoraIso: string): Promise<boolean>;
  dispositivoActivo(dispositivoId: string): Promise<boolean>;
  /** Guarda el QR del sinodal (solo su hash). */
  guardarAccesoSinodal(acceso: NuevoAccesoSinodal): Promise<void>;
  /**
   * Usa el QR del sinodal una sola vez, dentro del día del examen, y deja la
   * tablet vinculada hasta que termine ese día. Devuelve null si no sirve.
   */
  consumirAccesoSinodal(
    hashCodigo: string,
    dispositivoId: string,
    nombreDispositivo: string,
    ahoraIso: string,
  ): Promise<AccesoSinodalConsumido | null>;
  cerrar(): Promise<void>;
}

// Protección estricta anti-PAN (13 a 19 dígitos de tarjeta) y códigos CVV en el servidor
const PATRON_PAN_TARJETA = /(?<!\d)(?:\d[ -]*?){13,19}(?!\d)/;
const PATRON_CVV =
  /\b(?:cvv2?|cvc2?|cid|nip|c[oó]d(?:igo)?\.?\s*(?:de\s*)?seg(?:uridad)?)\s*[:=#-]?\s*\d{3,4}\b/i;

const CLAVES_EXCLUIDAS_INSPECCION_PCI = new Set<string>([
  'id',
  'eventoId',
  'academiaId',
  'entidadId',
  'usuarioId',
  'tutorId',
  'tutorIdOpcional',
  'alumnoId',
  'cargoId',
  'folio',
  'codigoVerificacionQr',
  'codigoQr',
  'telefono',
  'telefonoAcademia',
  'telefonoWhatsapp',
  'telefonoEmergenciaOpcional',
  'emitidoEnIso',
  'creadoEnIso',
  'registradoEnIso',
  'registradaEnIso',
  'evaluadoEnIso',
  'actualizadoEnIso',
  'responsivaAceptadaEnIso',
]);

function inspeccionarValorSinDatosTarjeta(actual: unknown, visitados: WeakSet<object>): void {
  if (actual === null || actual === undefined) {
    return;
  }
  if (typeof actual === 'number' || typeof actual === 'boolean') {
    // Nunca convertir números flotantes IEEE-754 (ej. 36.300000000000004) a cadenas para anti-PAN
    return;
  }
  if (typeof actual === 'string') {
    if (PATRON_PAN_TARJETA.test(actual) || PATRON_CVV.test(actual)) {
      throw new Error(
        'VIOLACION_PCI: Prohibido enviar o almacenar números de tarjeta bancaria (PAN) o códigos CVV.',
      );
    }
    return;
  }
  if (typeof actual === 'object') {
    if (visitados.has(actual)) {
      return;
    }
    visitados.add(actual);
    if (Array.isArray(actual)) {
      for (const elemento of actual) {
        inspeccionarValorSinDatosTarjeta(elemento, visitados);
      }
      return;
    }
    for (const [clave, subvalor] of Object.entries(actual as Record<string, unknown>)) {
      if (CLAVES_EXCLUIDAS_INSPECCION_PCI.has(clave)) {
        continue;
      }
      inspeccionarValorSinDatosTarjeta(subvalor, visitados);
    }
  }
}

export function validarPayloadSinDatosTarjeta(valor: unknown): void {
  inspeccionarValorSinDatosTarjeta(valor, new WeakSet<object>());
}

const OPERACIONES_SOLO_DUENO = new Set<string>([
  'ACTUALIZAR_ACADEMIA',
  'GUARDAR_GRADO_CINTA',
  'EJECUTAR_BAJA_ARCO',
  'BAJA_BLOQUEO_ARCO',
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
  'CREAR_CONVOCATORIA_EXAMEN',
  'GUARDAR_PRODUCTO_EQUIPO',
  'ENTREGAR_PEDIDO_EQUIPO',
  'CREAR_TORNEO',
  'REVOCAR_CONSENTIMIENTO_SALUD',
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
  if (OPERACIONES_SOLO_ADMINISTRACION.has(tipoOperacion)) {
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

function extraerEnteroPositivoFinito(valor: unknown, nombreCampo: string): number {
  const num = Number(valor);
  if (!Number.isFinite(num) || Math.trunc(num) <= 0) {
    throw new Error(
      `DATOS_INVALIDOS: El campo '${nombreCampo}' debe ser un entero positivo finito en centavos.`,
    );
  }
  return Math.trunc(num);
}

function normalizarMetodoPagoSql(valor: unknown): 'efectivo' | 'transferencia' | 'terminal' {
  const metodo = String(valor ?? 'efectivo');
  if (metodo === 'efectivo' || metodo === 'transferencia' || metodo === 'terminal') {
    return metodo;
  }
  return 'efectivo';
}

/**
 * Adaptador SQLite nativo (`node:sqlite` DatabaseSync), ideal para desarrollo
 * local, pruebas automatizadas e instalaciones de escritorio autónomas.
 */
export class RepositorioSqliteDoyang implements RepositorioDoyang {
  readonly motor = 'sqlite' as const;
  private readonly db: DatabaseSync;

  constructor(rutaArchivo = ':memory:') {
    if (rutaArchivo !== ':memory:') {
      mkdirSync(dirname(rutaArchivo), { recursive: true });
    }
    this.db = new DatabaseSync(rutaArchivo);
  }

  async inicializar(): Promise<void> {
    this.db.exec(`
      PRAGMA journal_mode = WAL;
      PRAGMA foreign_keys = ON;

      CREATE TABLE IF NOT EXISTS academias (
        id TEXT PRIMARY KEY,
        nombre TEXT NOT NULL,
        lema TEXT NOT NULL DEFAULT '',
        color_primario_hex TEXT NOT NULL DEFAULT '#1644AD',
        prefijo_caja TEXT NOT NULL DEFAULT 'CAJA1',
        actualizado_en_iso TEXT NOT NULL
      );

      CREATE TABLE IF NOT EXISTS usuarios_academia (
        id TEXT PRIMARY KEY,
        academia_id TEXT NOT NULL REFERENCES academias(id) ON DELETE CASCADE,
        correo TEXT NOT NULL UNIQUE,
        nombre TEXT NOT NULL,
        rol TEXT NOT NULL,
        tutor_id_opcional TEXT,
        password_hash TEXT NOT NULL,
        activo INTEGER NOT NULL DEFAULT 1
      );

      CREATE TABLE IF NOT EXISTS tickets_pago (
        id TEXT PRIMARY KEY,
        academia_id TEXT NOT NULL REFERENCES academias(id) ON DELETE CASCADE,
        folio TEXT NOT NULL,
        tutor_id TEXT NOT NULL,
        metodo_pago TEXT NOT NULL,
        referencia_pago TEXT,
        total_pagado_centavos INTEGER NOT NULL CHECK (total_pagado_centavos > 0),
        codigo_verificacion_qr TEXT NOT NULL,
        cancelado INTEGER NOT NULL DEFAULT 0,
        motivo_cancelacion TEXT,
        folio_reverso TEXT,
        emitido_en_iso TEXT NOT NULL,
        UNIQUE (academia_id, folio)
      );

      CREATE TABLE IF NOT EXISTS gastos_academia (
        id TEXT PRIMARY KEY,
        academia_id TEXT NOT NULL REFERENCES academias(id) ON DELETE CASCADE,
        concepto TEXT NOT NULL,
        categoria TEXT NOT NULL,
        monto_centavos INTEGER NOT NULL CHECK (monto_centavos > 0),
        metodo_pago TEXT NOT NULL,
        referencia_opcional TEXT,
        fecha_iso TEXT NOT NULL,
        cancelado INTEGER NOT NULL DEFAULT 0
      );

      CREATE TABLE IF NOT EXISTS eventos_outbox_procesados (
        evento_id TEXT PRIMARY KEY,
        academia_id TEXT NOT NULL REFERENCES academias(id) ON DELETE CASCADE,
        tipo_operacion TEXT NOT NULL,
        entidad_id TEXT NOT NULL,
        creado_en_iso TEXT NOT NULL,
        payload_json TEXT NOT NULL,
        recibido_en_iso TEXT NOT NULL
      );

      CREATE TABLE IF NOT EXISTS snapshots_academia (
        academia_id TEXT PRIMARY KEY REFERENCES academias(id) ON DELETE CASCADE,
        estado_json TEXT NOT NULL,
        actualizado_en_iso TEXT NOT NULL
      );

      CREATE TABLE IF NOT EXISTS codigos_vinculacion (
        hash_codigo TEXT PRIMARY KEY,
        academia_id TEXT NOT NULL REFERENCES academias(id) ON DELETE CASCADE,
        rol TEXT NOT NULL CHECK (rol IN ('instructor', 'tutor')),
        usuario_id TEXT REFERENCES usuarios_academia(id) ON DELETE CASCADE,
        tutor_id TEXT,
        nombre_titular TEXT NOT NULL,
        creado_por TEXT NOT NULL,
        expira_en_iso TEXT NOT NULL,
        usado_en_iso TEXT
      );

      CREATE TABLE IF NOT EXISTS dispositivos_vinculados (
        id TEXT PRIMARY KEY,
        academia_id TEXT NOT NULL REFERENCES academias(id) ON DELETE CASCADE,
        rol TEXT NOT NULL CHECK (rol IN ('instructor', 'tutor')),
        usuario_id TEXT REFERENCES usuarios_academia(id) ON DELETE CASCADE,
        tutor_id TEXT,
        nombre_titular TEXT NOT NULL,
        nombre TEXT NOT NULL,
        vinculado_en_iso TEXT NOT NULL,
        revocado_en_iso TEXT
      );

      CREATE TABLE IF NOT EXISTS accesos_sinodal (
        hash_codigo TEXT PRIMARY KEY,
        academia_id TEXT NOT NULL REFERENCES academias(id) ON DELETE CASCADE,
        convocatoria_id TEXT NOT NULL,
        nombre_sinodal TEXT NOT NULL,
        creado_por TEXT NOT NULL,
        valido_desde_iso TEXT NOT NULL,
        expira_en_iso TEXT NOT NULL,
        dispositivo_id TEXT UNIQUE,
        nombre_dispositivo TEXT,
        usado_en_iso TEXT,
        revocado_en_iso TEXT
      );

      CREATE TABLE IF NOT EXISTS cambios_para_computadora (
        secuencia INTEGER PRIMARY KEY AUTOINCREMENT,
        academia_id TEXT NOT NULL REFERENCES academias(id) ON DELETE CASCADE,
        evento_id TEXT NOT NULL,
        tipo_operacion TEXT NOT NULL,
        entidad_id TEXT NOT NULL,
        payload_json TEXT NOT NULL,
        rol_origen TEXT NOT NULL,
        usuario_origen TEXT NOT NULL,
        creado_en_iso TEXT NOT NULL,
        recibido_en_iso TEXT NOT NULL
      );

      CREATE INDEX IF NOT EXISTS idx_cambios_para_computadora
        ON cambios_para_computadora(academia_id, secuencia);

      CREATE TABLE IF NOT EXISTS bitacora_auditoria (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        academia_id TEXT NOT NULL,
        usuario_id TEXT NOT NULL,
        rol TEXT NOT NULL,
        accion TEXT NOT NULL,
        detalle TEXT NOT NULL,
        creado_en_iso TEXT NOT NULL
      );
    `);
  }

  async sembrarDemoDesarrollo(): Promise<void> {
    const ahora = new Date().toISOString();
    this.db
      .prepare(
        `INSERT OR IGNORE INTO academias (id, nombre, lema, color_primario_hex, prefijo_caja, actualizado_en_iso)
         VALUES (?, ?, ?, ?, ?, ?)`,
      )
      .run(
        'acad-leones-tkd',
        'Doyang Leones TKD',
        'Disciplina, Honor y Perseverancia',
        '#1644AD',
        'CAJA1',
        ahora,
      );

    this.db
      .prepare(
        `INSERT OR IGNORE INTO academias (id, nombre, lema, color_primario_hex, prefijo_caja, actualizado_en_iso)
         VALUES (?, ?, ?, ?, ?, ?)`,
      )
      .run(
        'academia-otra-2',
        'Academia Tigres Norte',
        'Espíritu Indomable',
        '#BC2220',
        'CAJA2',
        ahora,
      );

    const usuariosSemilla: Array<{
      id: string;
      academiaId: string;
      correo: string;
      nombre: string;
      rol: RolUsuarioDoyang;
      password: string;
      tutorId?: string;
    }> = [
      {
        id: 'dueno-1',
        academiaId: 'acad-leones-tkd',
        correo: 'sabonim@leones.tkd',
        nombre: 'Sabonim Carlos (Dueño)',
        rol: 'dueno',
        password: 'DemoPassword2026!',
      },
      {
        id: 'recepcion-1',
        academiaId: 'acad-leones-tkd',
        correo: 'recepcion@leones.tkd',
        nombre: 'Recepción Mostrador',
        rol: 'recepcion',
        password: 'DemoPassword2026!',
      },
      {
        id: 'tutor-laura',
        academiaId: 'acad-leones-tkd',
        correo: 'laura@familia.mx',
        nombre: 'Laura López',
        rol: 'tutor',
        tutorId: 'tutor-laura',
        password: 'DemoPassword2026!',
      },
      {
        id: 'instructor-kim',
        academiaId: 'acad-leones-tkd',
        correo: 'kim@leones.tkd',
        nombre: 'Instructor Kim',
        rol: 'instructor',
        password: 'DemoPassword2026!',
      },
      {
        id: 'dueno-otra-2',
        academiaId: 'academia-otra-2',
        correo: 'director@tigres.tkd',
        nombre: 'Director Tigres',
        rol: 'dueno',
        password: 'DemoPassword2026!',
      },
    ];

    const stmtUsuario = this.db.prepare(
      `INSERT OR IGNORE INTO usuarios_academia
        (id, academia_id, correo, nombre, rol, tutor_id_opcional, password_hash, activo)
       VALUES (?, ?, ?, ?, ?, ?, ?, 1)`,
    );
    for (const u of usuariosSemilla) {
      stmtUsuario.run(
        u.id,
        u.academiaId,
        u.correo.toLowerCase(),
        u.nombre,
        u.rol,
        u.tutorId ?? null,
        hashPasswordScrypt(u.password),
      );
    }
  }

  async autenticarUsuario(correo: string, password: string): Promise<UsuarioRegistrado | null> {
    const fila = this.db
      .prepare(
        `SELECT id, academia_id, correo, nombre, rol, tutor_id_opcional, password_hash, activo
         FROM usuarios_academia WHERE correo = ?`,
      )
      .get(correo.trim().toLowerCase()) as
      | {
          id: string;
          academia_id: string;
          correo: string;
          nombre: string;
          rol: RolUsuarioDoyang;
          tutor_id_opcional: string | null;
          password_hash: string;
          activo: number;
        }
      | undefined;

    if (!fila || fila.activo !== 1) {
      return null;
    }
    if (!verificarPasswordScrypt(password, fila.password_hash)) {
      return null;
    }
    return {
      id: fila.id,
      academiaId: fila.academia_id,
      correo: fila.correo,
      nombre: fila.nombre,
      rol: fila.rol,
      tutorIdOpcional: fila.tutor_id_opcional ?? undefined,
    };
  }

  async procesarLoteOutbox(
    academiaId: string,
    usuarioId: string,
    rol: RolUsuarioDoyang,
    eventos: EventoOutboxSync[],
    snapshotOpcional?: Record<string, unknown>,
  ): Promise<ResultadoLoteOutbox> {
    for (const ev of eventos) {
      if (ev.academiaId !== academiaId) {
        throw new Error(
          `AISLAMIENTO_TENANT: El evento '${ev.id}' pertenece a '${ev.academiaId}' y no a '${academiaId}'.`,
        );
      }
      validarPermisoRolOperacion(rol, ev.tipoOperacion);
      validarPayloadSinDatosTarjeta(ev.payload);
    }
    if (snapshotOpcional) {
      validarPayloadSinDatosTarjeta(snapshotOpcional);
    }

    const ahora = new Date().toISOString();
    let procesadosNuevos = 0;
    let duplicadosIgnorados = 0;

    this.db.exec('BEGIN IMMEDIATE');
    try {
      this.db
        .prepare(
          `INSERT OR IGNORE INTO academias (id, nombre, lema, color_primario_hex, prefijo_caja, actualizado_en_iso)
           VALUES (?, ?, '', '#1644AD', 'CAJA1', ?)`,
        )
        .run(academiaId, academiaId, ahora);

      const stmtExiste = this.db.prepare(
        `SELECT 1 FROM eventos_outbox_procesados WHERE evento_id = ?`,
      );
      const stmtInsertOutbox = this.db.prepare(
        `INSERT INTO eventos_outbox_procesados
          (evento_id, academia_id, tipo_operacion, entidad_id, creado_en_iso, payload_json, recibido_en_iso)
         VALUES (?, ?, ?, ?, ?, ?, ?)`,
      );

      const stmtInsertCambio = this.db.prepare(
        `INSERT INTO cambios_para_computadora
          (academia_id, evento_id, tipo_operacion, entidad_id, payload_json, rol_origen, usuario_origen, creado_en_iso, recibido_en_iso)
         VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)`,
      );

      for (const ev of eventos) {
        const ya = stmtExiste.get(ev.id);
        if (ya) {
          duplicadosIgnorados++;
          continue;
        }

        this.aplicarEfectoRelacionalSqlite(academiaId, ev, ahora);

        stmtInsertOutbox.run(
          ev.id,
          academiaId,
          ev.tipoOperacion,
          ev.entidadId,
          ev.creadoEnIso,
          JSON.stringify(ev.payload),
          ahora,
        );
        if (ROLES_QUE_MANDAN_CAMBIOS.has(rol)) {
          stmtInsertCambio.run(
            academiaId,
            ev.id,
            ev.tipoOperacion,
            ev.entidadId,
            JSON.stringify(ev.payload),
            rol,
            usuarioId,
            ev.creadoEnIso,
            ahora,
          );
        }
        procesadosNuevos++;
      }

      if (snapshotOpcional && (rol === 'dueno' || rol === 'recepcion')) {
        this.db
          .prepare(
            `INSERT INTO snapshots_academia (academia_id, estado_json, actualizado_en_iso)
             VALUES (?, ?, ?)
             ON CONFLICT(academia_id) DO UPDATE SET
               estado_json = excluded.estado_json,
               actualizado_en_iso = excluded.actualizado_en_iso`,
          )
          .run(academiaId, JSON.stringify(snapshotOpcional), ahora);
      }

      if (procesadosNuevos > 0) {
        this.db
          .prepare(
            `INSERT INTO bitacora_auditoria (academia_id, usuario_id, rol, accion, detalle, creado_en_iso)
             VALUES (?, ?, ?, 'SYNC_OUTBOX_LOTE', ?, ?)`,
          )
          .run(
            academiaId,
            usuarioId,
            rol,
            `Sincronizados ${procesadosNuevos} evento(s) nuevos (${duplicadosIgnorados} idempotentes ignorados).`,
            ahora,
          );
      }

      this.db.exec('COMMIT');
    } catch (err) {
      this.db.exec('ROLLBACK');
      throw err;
    }

    return {
      procesadosNuevos,
      duplicadosIgnorados,
      totalRecibidos: eventos.length,
    };
  }

  async listarCambiosParaComputadora(
    academiaId: string,
    desdeSecuencia: number,
    limite: number,
  ): Promise<CambioParaComputadora[]> {
    const filas = this.db
      .prepare(
        `SELECT secuencia, evento_id, tipo_operacion, entidad_id, payload_json,
                rol_origen, usuario_origen, creado_en_iso, recibido_en_iso
         FROM cambios_para_computadora
         WHERE academia_id = ? AND secuencia > ?
         ORDER BY secuencia ASC
         LIMIT ?`,
      )
      .all(academiaId, desdeSecuencia, limite) as Array<Record<string, unknown>>;
    return filas.map((f) => ({
      secuencia: Number(f.secuencia),
      id: String(f.evento_id),
      tipoOperacion: String(f.tipo_operacion),
      entidadId: String(f.entidad_id),
      payload: JSON.parse(String(f.payload_json)) as Record<string, unknown>,
      rolOrigen: String(f.rol_origen),
      usuarioOrigen: String(f.usuario_origen),
      creadoEnIso: String(f.creado_en_iso),
      recibidoEnIso: String(f.recibido_en_iso),
    }));
  }

  private aplicarEfectoRelacionalSqlite(
    academiaId: string,
    ev: EventoOutboxSync,
    ahoraIso: string,
  ): void {
    const p = ev.payload;
    if (ev.tipoOperacion === 'ACTUALIZAR_ACADEMIA') {
      this.db
        .prepare(
          `UPDATE academias
           SET nombre = ?, lema = ?, color_primario_hex = ?, actualizado_en_iso = ?
           WHERE id = ?`,
        )
        .run(
          String(p.nombre ?? 'Mi Academia'),
          String(p.lema ?? ''),
          String(p.colorPrimarioHex ?? '#1644AD'),
          ahoraIso,
          academiaId,
        );
    } else if (ev.tipoOperacion === 'EMITIR_TICKET_PAGO') {
      const totalPagadoCentavos = extraerEnteroPositivoFinito(
        p.totalPagadoCentavos,
        'totalPagadoCentavos',
      );
      const folio = String(p.folio ?? '').trim();
      if (!folio) {
        throw new Error('DATOS_INVALIDOS: El folio del ticket es obligatorio.');
      }
      this.db
        .prepare(
          `INSERT INTO tickets_pago
            (id, academia_id, folio, tutor_id, metodo_pago, referencia_pago, total_pagado_centavos, codigo_verificacion_qr, cancelado, emitido_en_iso)
           VALUES (?, ?, ?, ?, ?, ?, ?, ?, 0, ?)
           ON CONFLICT DO NOTHING`,
        )
        .run(
          String(p.id ?? ev.entidadId),
          academiaId,
          folio,
          String(p.tutorId ?? ''),
          normalizarMetodoPagoSql(p.metodoPago),
          p.referenciaPagoOpcional != null ? String(p.referenciaPagoOpcional) : null,
          totalPagadoCentavos,
          String(p.codigoVerificacionQr ?? ''),
          String(p.emitidoEnIso ?? ev.creadoEnIso),
        );
    } else if (ev.tipoOperacion === 'CANCELAR_TICKET_PAGO') {
      this.db
        .prepare(
          `UPDATE tickets_pago
           SET cancelado = 1, motivo_cancelacion = ?, folio_reverso = ?
           WHERE id = ? AND academia_id = ?`,
        )
        .run(
          p.motivoCancelacionOpcional != null ? String(p.motivoCancelacionOpcional) : 'Cancelado',
          p.folioReversoOpcional != null ? String(p.folioReversoOpcional) : null,
          String(p.id ?? p.ticketId ?? ev.entidadId),
          academiaId,
        );
    } else if (ev.tipoOperacion === 'REGISTRAR_GASTO') {
      const montoCentavos = extraerEnteroPositivoFinito(p.montoCentavos, 'montoCentavos');
      this.db
        .prepare(
          `INSERT INTO gastos_academia
            (id, academia_id, concepto, categoria, monto_centavos, metodo_pago, referencia_opcional, fecha_iso, cancelado)
           VALUES (?, ?, ?, ?, ?, ?, ?, ?, 0)
           ON CONFLICT(id) DO NOTHING`,
        )
        .run(
          String(p.id ?? ev.entidadId),
          academiaId,
          String(p.concepto ?? 'Gasto operativo'),
          String(p.categoria ?? 'otros'),
          montoCentavos,
          normalizarMetodoPagoSql(p.metodoPago),
          p.referenciaOpcional != null ? String(p.referenciaOpcional) : null,
          String(p.fechaIso ?? ev.creadoEnIso.slice(0, 10)),
        );
    } else if (ev.tipoOperacion === 'CANCELAR_GASTO') {
      this.db
        .prepare(
          `UPDATE gastos_academia
           SET cancelado = 1
           WHERE id = ? AND academia_id = ?`,
        )
        .run(String(p.id ?? p.gastoId ?? ev.entidadId), academiaId);
    }
  }

  async obtenerResumenAcademia(academiaId: string): Promise<ResumenSqlAcademia | null> {
    const acad = this.db
      .prepare(`SELECT id, nombre FROM academias WHERE id = ?`)
      .get(academiaId) as { id: string; nombre: string } | undefined;
    if (!acad) {
      return null;
    }

    const tkt = this.db
      .prepare(
        `SELECT COUNT(*) AS cnt, COALESCE(SUM(total_pagado_centavos), 0) AS suma
         FROM tickets_pago WHERE academia_id = ? AND cancelado = 0`,
      )
      .get(academiaId) as { cnt: number; suma: number };

    const gst = this.db
      .prepare(
        `SELECT COUNT(*) AS cnt, COALESCE(SUM(monto_centavos), 0) AS suma
         FROM gastos_academia WHERE academia_id = ? AND cancelado = 0`,
      )
      .get(academiaId) as { cnt: number; suma: number };

    const out = this.db
      .prepare(
        `SELECT COUNT(*) AS cnt FROM eventos_outbox_procesados WHERE academia_id = ?`,
      )
      .get(academiaId) as { cnt: number };

    const cobrado = Number(tkt.suma ?? 0);
    const gastos = Number(gst.suma ?? 0);

    return {
      academiaId: acad.id,
      nombreAcademia: acad.nombre,
      ticketsVigentesCount: Number(tkt.cnt ?? 0),
      totalCobradoCentavos: cobrado,
      gastosVigentesCount: Number(gst.cnt ?? 0),
      totalGastosCentavos: gastos,
      balanceNetoCentavos: cobrado - gastos,
      eventosSincronizadosCount: Number(out.cnt ?? 0),
    };
  }

  async obtenerSnapshotAcademia(academiaId: string): Promise<Record<string, unknown> | null> {
    const fila = this.db
      .prepare(`SELECT estado_json FROM snapshots_academia WHERE academia_id = ?`)
      .get(academiaId) as { estado_json: string } | undefined;
    if (!fila) {
      return null;
    }
    return JSON.parse(fila.estado_json) as Record<string, unknown>;
  }

  async verificarTicketPorFolio(
    academiaId: string,
    folio: string,
  ): Promise<VerificacionTicketPublica> {
    const fila = this.db
      .prepare(
        `SELECT folio, academia_id, total_pagado_centavos, metodo_pago, emitido_en_iso, cancelado, codigo_verificacion_qr
         FROM tickets_pago WHERE academia_id = ? AND folio = ?`,
      )
      .get(academiaId, folio) as
      | {
          folio: string;
          academia_id: string;
          total_pagado_centavos: number;
          metodo_pago: string;
          emitido_en_iso: string;
          cancelado: number;
          codigo_verificacion_qr: string;
        }
      | undefined;

    if (!fila) {
      return { encontrado: false };
    }
    return {
      encontrado: true,
      folio: fila.folio,
      academiaId: fila.academia_id,
      totalPagadoCentavos: Number(fila.total_pagado_centavos),
      metodoPago: fila.metodo_pago,
      emitidoEnIso: fila.emitido_en_iso,
      cancelado: fila.cancelado === 1,
      codigoVerificacionQr: fila.codigo_verificacion_qr,
    };
  }

  async obtenerUsuario(usuarioId: string): Promise<UsuarioBasico | null> {
    const fila = this.db
      .prepare(`SELECT id, academia_id, nombre, rol, activo FROM usuarios_academia WHERE id = ?`)
      .get(usuarioId) as
      | { id: string; academia_id: string; nombre: string; rol: RolUsuarioDoyang; activo: number }
      | undefined;
    if (!fila) return null;
    return {
      id: fila.id,
      academiaId: fila.academia_id,
      nombre: fila.nombre,
      rol: fila.rol,
      activo: fila.activo === 1,
    };
  }

  async guardarCodigoVinculacion(
    hashCodigo: string,
    titular: TitularVinculacion,
    creadoPor: string,
    expiraEnIso: string,
  ): Promise<void> {
    this.db
      .prepare(
        `INSERT INTO codigos_vinculacion
          (hash_codigo, academia_id, rol, usuario_id, tutor_id, nombre_titular, creado_por, expira_en_iso)
         VALUES (?, ?, ?, ?, ?, ?, ?, ?)`,
      )
      .run(
        hashCodigo,
        titular.academiaId,
        titular.rol,
        titular.usuarioId ?? null,
        titular.tutorId ?? null,
        titular.nombre,
        creadoPor,
        expiraEnIso,
      );
  }

  async consumirCodigoVinculacion(
    hashCodigo: string,
    dispositivoId: string,
    nombreDispositivo: string,
    ahoraIso: string,
  ): Promise<TitularVinculacion | null> {
    this.db.exec('BEGIN IMMEDIATE');
    try {
      const marcado = this.db
        .prepare(
          `UPDATE codigos_vinculacion SET usado_en_iso = ?
           WHERE hash_codigo = ? AND usado_en_iso IS NULL AND expira_en_iso > ?`,
        )
        .run(ahoraIso, hashCodigo, ahoraIso);
      if (Number(marcado.changes) !== 1) {
        this.db.exec('ROLLBACK');
        return null;
      }
      const c = this.db
        .prepare(
          `SELECT academia_id, rol, usuario_id, tutor_id, nombre_titular
           FROM codigos_vinculacion WHERE hash_codigo = ?`,
        )
        .get(hashCodigo) as {
        academia_id: string;
        rol: 'instructor' | 'tutor';
        usuario_id: string | null;
        tutor_id: string | null;
        nombre_titular: string;
      };
      if (c.rol === 'instructor') {
        const usuario = c.usuario_id ? await this.obtenerUsuario(c.usuario_id) : null;
        if (!usuario || !usuario.activo || usuario.rol !== 'instructor' || usuario.academiaId !== c.academia_id) {
          this.db.exec('ROLLBACK');
          return null;
        }
      } else if (!c.tutor_id) {
        this.db.exec('ROLLBACK');
        return null;
      }
      this.db
        .prepare(
          `INSERT INTO dispositivos_vinculados
            (id, academia_id, rol, usuario_id, tutor_id, nombre_titular, nombre, vinculado_en_iso)
           VALUES (?, ?, ?, ?, ?, ?, ?, ?)`,
        )
        .run(dispositivoId, c.academia_id, c.rol, c.usuario_id, c.tutor_id, c.nombre_titular, nombreDispositivo, ahoraIso);
      this.db.exec('COMMIT');
      return {
        rol: c.rol,
        academiaId: c.academia_id,
        usuarioId: c.usuario_id ?? undefined,
        tutorId: c.tutor_id ?? undefined,
        nombre: c.nombre_titular,
      };
    } catch (err) {
      try {
        this.db.exec('ROLLBACK');
      } catch {
        // la transacción ya estaba cerrada
      }
      throw err;
    }
  }

  async listarDispositivos(academiaId: string): Promise<DispositivoVinculado[]> {
    const filas = this.db
      .prepare(
        `SELECT id, rol, usuario_id, tutor_id, nombre_titular, nombre, vinculado_en_iso, revocado_en_iso
         FROM dispositivos_vinculados WHERE academia_id = ? ORDER BY vinculado_en_iso DESC`,
      )
      .all(academiaId) as Array<{
      id: string;
      rol: 'instructor' | 'tutor';
      usuario_id: string | null;
      tutor_id: string | null;
      nombre_titular: string;
      nombre: string;
      vinculado_en_iso: string;
      revocado_en_iso: string | null;
    }>;
    const sinodales = this.db
      .prepare(
        `SELECT dispositivo_id, nombre_sinodal, nombre_dispositivo, usado_en_iso, revocado_en_iso, expira_en_iso
         FROM accesos_sinodal WHERE academia_id = ? AND dispositivo_id IS NOT NULL`,
      )
      .all(academiaId) as Array<{
      dispositivo_id: string;
      nombre_sinodal: string;
      nombre_dispositivo: string;
      usado_en_iso: string;
      revocado_en_iso: string | null;
      expira_en_iso: string;
    }>;
    const ahoraIso = new Date().toISOString();
    const lista: DispositivoVinculado[] = filas.map((f) => ({
      id: f.id,
      rol: f.rol,
      usuarioId: f.usuario_id,
      tutorId: f.tutor_id,
      titular: f.nombre_titular,
      nombre: f.nombre,
      vinculadoEnIso: f.vinculado_en_iso,
      revocado: f.revocado_en_iso !== null,
    }));
    for (const s of sinodales) {
      lista.push({
        id: s.dispositivo_id,
        rol: 'sinodal',
        usuarioId: null,
        tutorId: null,
        titular: s.nombre_sinodal,
        nombre: s.nombre_dispositivo,
        vinculadoEnIso: s.usado_en_iso,
        revocado: s.revocado_en_iso !== null || s.expira_en_iso <= ahoraIso,
      });
    }
    return lista.sort((a, b) => b.vinculadoEnIso.localeCompare(a.vinculadoEnIso));
  }

  async revocarDispositivo(academiaId: string, dispositivoId: string, ahoraIso: string): Promise<boolean> {
    const res = this.db
      .prepare(
        `UPDATE dispositivos_vinculados SET revocado_en_iso = ?
         WHERE id = ? AND academia_id = ? AND revocado_en_iso IS NULL`,
      )
      .run(ahoraIso, dispositivoId, academiaId);
    if (Number(res.changes) === 1) return true;
    const sin = this.db
      .prepare(
        `UPDATE accesos_sinodal SET revocado_en_iso = ?
         WHERE dispositivo_id = ? AND academia_id = ? AND revocado_en_iso IS NULL`,
      )
      .run(ahoraIso, dispositivoId, academiaId);
    return Number(sin.changes) === 1;
  }

  async dispositivoActivo(dispositivoId: string): Promise<boolean> {
    const fila = this.db
      .prepare(
        `SELECT 1 AS ok FROM dispositivos_vinculados d
         LEFT JOIN usuarios_academia u ON u.id = d.usuario_id
         WHERE d.id = ? AND d.revocado_en_iso IS NULL AND (d.usuario_id IS NULL OR u.activo = 1)`,
      )
      .get(dispositivoId);
    if (fila) return true;
    const sinodal = this.db
      .prepare(
        `SELECT 1 AS ok FROM accesos_sinodal
         WHERE dispositivo_id = ? AND revocado_en_iso IS NULL AND expira_en_iso > ?`,
      )
      .get(dispositivoId, new Date().toISOString());
    return Boolean(sinodal);
  }

  async guardarAccesoSinodal(acceso: NuevoAccesoSinodal): Promise<void> {
    this.db
      .prepare(
        `INSERT INTO accesos_sinodal
          (hash_codigo, academia_id, convocatoria_id, nombre_sinodal, creado_por, valido_desde_iso, expira_en_iso)
         VALUES (?, ?, ?, ?, ?, ?, ?)`,
      )
      .run(
        acceso.hashCodigo,
        acceso.academiaId,
        acceso.convocatoriaId,
        acceso.nombreSinodal,
        acceso.creadoPor,
        acceso.validoDesdeIso,
        acceso.expiraEnIso,
      );
  }

  async consumirAccesoSinodal(
    hashCodigo: string,
    dispositivoId: string,
    nombreDispositivo: string,
    ahoraIso: string,
  ): Promise<AccesoSinodalConsumido | null> {
    const res = this.db
      .prepare(
        `UPDATE accesos_sinodal
         SET usado_en_iso = ?, dispositivo_id = ?, nombre_dispositivo = ?
         WHERE hash_codigo = ? AND usado_en_iso IS NULL AND revocado_en_iso IS NULL
           AND valido_desde_iso <= ? AND expira_en_iso > ?`,
      )
      .run(ahoraIso, dispositivoId, nombreDispositivo, hashCodigo, ahoraIso, ahoraIso);
    if (Number(res.changes) !== 1) return null;
    const f = this.db
      .prepare(
        `SELECT academia_id, convocatoria_id, nombre_sinodal, expira_en_iso
         FROM accesos_sinodal WHERE hash_codigo = ?`,
      )
      .get(hashCodigo) as {
      academia_id: string;
      convocatoria_id: string;
      nombre_sinodal: string;
      expira_en_iso: string;
    };
    return {
      academiaId: f.academia_id,
      convocatoriaId: f.convocatoria_id,
      nombreSinodal: f.nombre_sinodal,
      expiraEnIso: f.expira_en_iso,
    };
  }

  async cerrar(): Promise<void> {
    this.db.close();
  }
}

/**
 * Interfaz mínima de cliente PostgreSQL (`pg.Pool` / `pg.PoolClient`) para producción
 * sin acoplar el arranque en modo SQLite a binarios externos.
 */
export interface ClienteSqlPg {
  query<T = Record<string, unknown>>(
    sql: string,
    params?: unknown[],
  ): Promise<{ rows: T[]; rowCount: number | null }>;
  connect(): Promise<ClienteSqlPg & { release(): void }>;
  end(): Promise<void>;
}

export class RepositorioPostgresDoyang implements RepositorioDoyang {
  readonly motor = 'postgres' as const;
  private readonly pool: ClienteSqlPg;

  constructor(pool: ClienteSqlPg) {
    this.pool = pool;
  }

  async inicializar(): Promise<void> {
    // Las migraciones de producción se ejecutan con sql/001_esquema_postgres.sql, sql/002_dispositivos_vinculados.sql, sql/003_accesos_sinodal.sql y sql/004_cambios_para_computadora.sql
    await this.pool.query('SELECT 1');
  }

  async sembrarDemoDesarrollo(): Promise<void> {
    // En PostgreSQL productivo no se insertan semillas demo automáticamente.
  }

  async autenticarUsuario(correo: string, password: string): Promise<UsuarioRegistrado | null> {
    const res = await this.pool.query<{
      id: string;
      academia_id: string;
      correo: string;
      nombre: string;
      rol: RolUsuarioDoyang;
      tutor_id_opcional: string | null;
      password_hash: string;
      activo: boolean;
    }>(
      `SELECT id, academia_id, correo, nombre, rol, tutor_id_opcional, password_hash, activo
       FROM usuarios_academia WHERE correo = $1`,
      [correo.trim().toLowerCase()],
    );
    const fila = res.rows[0];
    if (!fila || !fila.activo || !verificarPasswordScrypt(password, fila.password_hash)) {
      return null;
    }
    return {
      id: fila.id,
      academiaId: fila.academia_id,
      correo: fila.correo,
      nombre: fila.nombre,
      rol: fila.rol,
      tutorIdOpcional: fila.tutor_id_opcional ?? undefined,
    };
  }

  async procesarLoteOutbox(
    academiaId: string,
    usuarioId: string,
    rol: RolUsuarioDoyang,
    eventos: EventoOutboxSync[],
    snapshotOpcional?: Record<string, unknown>,
  ): Promise<ResultadoLoteOutbox> {
    for (const ev of eventos) {
      if (ev.academiaId !== academiaId) {
        throw new Error(`AISLAMIENTO_TENANT: Academia inválida en evento ${ev.id}`);
      }
      validarPermisoRolOperacion(rol, ev.tipoOperacion);
      validarPayloadSinDatosTarjeta(ev.payload);
    }
    if (snapshotOpcional) {
      validarPayloadSinDatosTarjeta(snapshotOpcional);
    }

    const cliente = await this.pool.connect();
    let procesadosNuevos = 0;
    let duplicadosIgnorados = 0;

    try {
      await cliente.query('BEGIN');
      await cliente.query(
        `INSERT INTO academias (id, nombre) VALUES ($1, $2) ON CONFLICT (id) DO NOTHING`,
        [academiaId, academiaId],
      );

      for (const ev of eventos) {
        const ins = await cliente.query(
          `INSERT INTO eventos_outbox_procesados
            (evento_id, academia_id, tipo_operacion, entidad_id, creado_en_iso, payload_json)
           VALUES ($1, $2, $3, $4, $5, $6::jsonb)
           ON CONFLICT (evento_id) DO NOTHING`,
          [
            ev.id,
            academiaId,
            ev.tipoOperacion,
            ev.entidadId,
            ev.creadoEnIso,
            JSON.stringify(ev.payload),
          ],
        );
        if ((ins.rowCount ?? 0) === 0) {
          duplicadosIgnorados++;
          continue;
        }
        procesadosNuevos++;
        if (ROLES_QUE_MANDAN_CAMBIOS.has(rol)) {
          await cliente.query(
            `INSERT INTO cambios_para_computadora
              (academia_id, evento_id, tipo_operacion, entidad_id, payload_json, rol_origen, usuario_origen, creado_en_iso)
             VALUES ($1, $2, $3, $4, $5::jsonb, $6, $7, $8)`,
            [
              academiaId,
              ev.id,
              ev.tipoOperacion,
              ev.entidadId,
              JSON.stringify(ev.payload),
              rol,
              usuarioId,
              ev.creadoEnIso,
            ],
          );
        }

        const p = ev.payload;
        if (ev.tipoOperacion === 'ACTUALIZAR_ACADEMIA') {
          await cliente.query(
            `UPDATE academias
             SET nombre = $1, lema = $2, color_primario_hex = $3, actualizado_en = NOW()
             WHERE id = $4`,
            [
              String(p.nombre ?? 'Mi Academia'),
              String(p.lema ?? ''),
              String(p.colorPrimarioHex ?? '#1644AD'),
              academiaId,
            ],
          );
        } else if (ev.tipoOperacion === 'EMITIR_TICKET_PAGO') {
          const totalPagadoCentavos = extraerEnteroPositivoFinito(
            p.totalPagadoCentavos,
            'totalPagadoCentavos',
          );
          const folio = String(p.folio ?? '').trim();
          if (!folio) {
            throw new Error('DATOS_INVALIDOS: El folio del ticket es obligatorio.');
          }
          await cliente.query(
            `INSERT INTO tickets_pago
              (id, academia_id, folio, tutor_id, metodo_pago, referencia_pago, total_pagado_centavos, codigo_verificacion_qr, cancelado, emitido_en_iso)
             VALUES ($1, $2, $3, $4, $5, $6, $7, $8, FALSE, $9)
             ON CONFLICT (academia_id, folio) DO NOTHING`,
            [
              String(p.id ?? ev.entidadId),
              academiaId,
              folio,
              String(p.tutorId ?? ''),
              normalizarMetodoPagoSql(p.metodoPago),
              p.referenciaPagoOpcional != null ? String(p.referenciaPagoOpcional) : null,
              totalPagadoCentavos,
              String(p.codigoVerificacionQr ?? ''),
              String(p.emitidoEnIso ?? ev.creadoEnIso),
            ],
          );
        } else if (ev.tipoOperacion === 'CANCELAR_TICKET_PAGO') {
          await cliente.query(
            `UPDATE tickets_pago
             SET cancelado = TRUE, motivo_cancelacion = $1, folio_reverso = $2
             WHERE id = $3 AND academia_id = $4`,
            [
              p.motivoCancelacionOpcional != null
                ? String(p.motivoCancelacionOpcional)
                : 'Cancelado',
              p.folioReversoOpcional != null ? String(p.folioReversoOpcional) : null,
              String(p.id ?? p.ticketId ?? ev.entidadId),
              academiaId,
            ],
          );
        } else if (ev.tipoOperacion === 'REGISTRAR_GASTO') {
          const montoCentavos = extraerEnteroPositivoFinito(p.montoCentavos, 'montoCentavos');
          await cliente.query(
            `INSERT INTO gastos_academia
              (id, academia_id, concepto, categoria, monto_centavos, metodo_pago, referencia_opcional, fecha_iso, cancelado)
             VALUES ($1, $2, $3, $4, $5, $6, $7, $8, FALSE)
             ON CONFLICT (id) DO NOTHING`,
            [
              String(p.id ?? ev.entidadId),
              academiaId,
              String(p.concepto ?? 'Gasto operativo'),
              String(p.categoria ?? 'otros'),
              montoCentavos,
              normalizarMetodoPagoSql(p.metodoPago),
              p.referenciaOpcional != null ? String(p.referenciaOpcional) : null,
              String(p.fechaIso ?? ev.creadoEnIso.slice(0, 10)),
            ],
          );
        } else if (ev.tipoOperacion === 'CANCELAR_GASTO') {
          await cliente.query(
            `UPDATE gastos_academia
             SET cancelado = TRUE
             WHERE id = $1 AND academia_id = $2`,
            [String(p.id ?? p.gastoId ?? ev.entidadId), academiaId],
          );
        }
      }

      if (snapshotOpcional && (rol === 'dueno' || rol === 'recepcion')) {
        await cliente.query(
          `INSERT INTO snapshots_academia (academia_id, estado_json, actualizado_en)
           VALUES ($1, $2::jsonb, NOW())
           ON CONFLICT (academia_id) DO UPDATE
           SET estado_json = EXCLUDED.estado_json, actualizado_en = NOW()`,
          [academiaId, JSON.stringify(snapshotOpcional)],
        );
      }

      if (procesadosNuevos > 0) {
        await cliente.query(
          `INSERT INTO bitacora_auditoria (academia_id, usuario_id, rol, accion, detalle)
           VALUES ($1, $2, $3, 'SYNC_OUTBOX_LOTE', $4)`,
          [
            academiaId,
            usuarioId,
            rol,
            `Sincronizados ${procesadosNuevos} evento(s) nuevos.`,
          ],
        );
      }

      await cliente.query('COMMIT');
      return { procesadosNuevos, duplicadosIgnorados, totalRecibidos: eventos.length };
    } catch (err) {
      await cliente.query('ROLLBACK');
      throw err;
    } finally {
      cliente.release();
    }
  }

  async obtenerResumenAcademia(academiaId: string): Promise<ResumenSqlAcademia | null> {
    const acadRes = await this.pool.query<{ id: string; nombre: string }>(
      `SELECT id, nombre FROM academias WHERE id = $1`,
      [academiaId],
    );
    const acad = acadRes.rows[0];
    if (!acad) return null;

    const tktRes = await this.pool.query<{ cnt: string; suma: string }>(
      `SELECT COUNT(*)::text AS cnt, COALESCE(SUM(total_pagado_centavos), 0)::text AS suma
       FROM tickets_pago WHERE academia_id = $1 AND cancelado = FALSE`,
      [academiaId],
    );
    const gstRes = await this.pool.query<{ cnt: string; suma: string }>(
      `SELECT COUNT(*)::text AS cnt, COALESCE(SUM(monto_centavos), 0)::text AS suma
       FROM gastos_academia WHERE academia_id = $1 AND cancelado = FALSE`,
      [academiaId],
    );
    const outRes = await this.pool.query<{ cnt: string }>(
      `SELECT COUNT(*)::text AS cnt FROM eventos_outbox_procesados WHERE academia_id = $1`,
      [academiaId],
    );

    const cobrado = Number(tktRes.rows[0]?.suma ?? 0);
    const gastos = Number(gstRes.rows[0]?.suma ?? 0);

    return {
      academiaId: acad.id,
      nombreAcademia: acad.nombre,
      ticketsVigentesCount: Number(tktRes.rows[0]?.cnt ?? 0),
      totalCobradoCentavos: cobrado,
      gastosVigentesCount: Number(gstRes.rows[0]?.cnt ?? 0),
      totalGastosCentavos: gastos,
      balanceNetoCentavos: cobrado - gastos,
      eventosSincronizadosCount: Number(outRes.rows[0]?.cnt ?? 0),
    };
  }

  async listarCambiosParaComputadora(
    academiaId: string,
    desdeSecuencia: number,
    limite: number,
  ): Promise<CambioParaComputadora[]> {
    const res = await this.pool.query<{
      secuencia: string | number;
      evento_id: string;
      tipo_operacion: string;
      entidad_id: string;
      payload_json: Record<string, unknown>;
      rol_origen: string;
      usuario_origen: string;
      creado_en_iso: string;
      recibido_en: Date | string;
    }>(
      `SELECT secuencia, evento_id, tipo_operacion, entidad_id, payload_json,
              rol_origen, usuario_origen, creado_en_iso, recibido_en
       FROM cambios_para_computadora
       WHERE academia_id = $1 AND secuencia > $2
       ORDER BY secuencia ASC
       LIMIT $3`,
      [academiaId, desdeSecuencia, limite],
    );
    return res.rows.map((f) => ({
      secuencia: Number(f.secuencia),
      id: f.evento_id,
      tipoOperacion: f.tipo_operacion,
      entidadId: f.entidad_id,
      payload: f.payload_json,
      rolOrigen: f.rol_origen,
      usuarioOrigen: f.usuario_origen,
      creadoEnIso: f.creado_en_iso,
      recibidoEnIso: f.recibido_en instanceof Date ? f.recibido_en.toISOString() : String(f.recibido_en),
    }));
  }

  async obtenerSnapshotAcademia(academiaId: string): Promise<Record<string, unknown> | null> {
    const res = await this.pool.query<{ estado_json: Record<string, unknown> }>(
      `SELECT estado_json FROM snapshots_academia WHERE academia_id = $1`,
      [academiaId],
    );
    return res.rows[0]?.estado_json ?? null;
  }

  async verificarTicketPorFolio(
    academiaId: string,
    folio: string,
  ): Promise<VerificacionTicketPublica> {
    const res = await this.pool.query<{
      folio: string;
      academia_id: string;
      total_pagado_centavos: number;
      metodo_pago: string;
      emitido_en_iso: string;
      cancelado: boolean;
      codigo_verificacion_qr: string;
    }>(
      `SELECT folio, academia_id, total_pagado_centavos, metodo_pago, emitido_en_iso, cancelado, codigo_verificacion_qr
       FROM tickets_pago WHERE academia_id = $1 AND folio = $2`,
      [academiaId, folio],
    );
    const fila = res.rows[0];
    if (!fila) return { encontrado: false };
    return {
      encontrado: true,
      folio: fila.folio,
      academiaId: fila.academia_id,
      totalPagadoCentavos: Number(fila.total_pagado_centavos),
      metodoPago: fila.metodo_pago,
      emitidoEnIso: fila.emitido_en_iso,
      cancelado: Boolean(fila.cancelado),
      codigoVerificacionQr: fila.codigo_verificacion_qr,
    };
  }

  async obtenerUsuario(usuarioId: string): Promise<UsuarioBasico | null> {
    const res = await this.pool.query<{
      id: string;
      academia_id: string;
      nombre: string;
      rol: RolUsuarioDoyang;
      activo: boolean;
    }>(`SELECT id, academia_id, nombre, rol, activo FROM usuarios_academia WHERE id = $1`, [usuarioId]);
    const fila = res.rows[0];
    if (!fila) return null;
    return {
      id: fila.id,
      academiaId: fila.academia_id,
      nombre: fila.nombre,
      rol: fila.rol,
      activo: Boolean(fila.activo),
    };
  }

  async guardarCodigoVinculacion(
    hashCodigo: string,
    titular: TitularVinculacion,
    creadoPor: string,
    expiraEnIso: string,
  ): Promise<void> {
    await this.pool.query(
      `INSERT INTO codigos_vinculacion
        (hash_codigo, academia_id, rol, usuario_id, tutor_id, nombre_titular, creado_por, expira_en)
       VALUES ($1, $2, $3, $4, $5, $6, $7, $8)`,
      [
        hashCodigo,
        titular.academiaId,
        titular.rol,
        titular.usuarioId ?? null,
        titular.tutorId ?? null,
        titular.nombre,
        creadoPor,
        expiraEnIso,
      ],
    );
  }

  async consumirCodigoVinculacion(
    hashCodigo: string,
    dispositivoId: string,
    nombreDispositivo: string,
    ahoraIso: string,
  ): Promise<TitularVinculacion | null> {
    const cliente = await this.pool.connect();
    try {
      await cliente.query('BEGIN');
      const marcado = await cliente.query<{
        academia_id: string;
        rol: 'instructor' | 'tutor';
        usuario_id: string | null;
        tutor_id: string | null;
        nombre_titular: string;
      }>(
        `UPDATE codigos_vinculacion SET usado_en = $1
         WHERE hash_codigo = $2 AND usado_en IS NULL AND expira_en > $1
         RETURNING academia_id, rol, usuario_id, tutor_id, nombre_titular`,
        [ahoraIso, hashCodigo],
      );
      const c = marcado.rows[0];
      if (!c) {
        await cliente.query('ROLLBACK');
        return null;
      }
      if (c.rol === 'instructor') {
        const res = await cliente.query<{ academia_id: string; rol: RolUsuarioDoyang; activo: boolean }>(
          `SELECT academia_id, rol, activo FROM usuarios_academia WHERE id = $1`,
          [c.usuario_id],
        );
        const u = res.rows[0];
        if (!u || !u.activo || u.rol !== 'instructor' || u.academia_id !== c.academia_id) {
          await cliente.query('ROLLBACK');
          return null;
        }
      } else if (!c.tutor_id) {
        await cliente.query('ROLLBACK');
        return null;
      }
      await cliente.query(
        `INSERT INTO dispositivos_vinculados
          (id, academia_id, rol, usuario_id, tutor_id, nombre_titular, nombre, vinculado_en)
         VALUES ($1, $2, $3, $4, $5, $6, $7, $8)`,
        [dispositivoId, c.academia_id, c.rol, c.usuario_id, c.tutor_id, c.nombre_titular, nombreDispositivo, ahoraIso],
      );
      await cliente.query('COMMIT');
      return {
        rol: c.rol,
        academiaId: c.academia_id,
        usuarioId: c.usuario_id ?? undefined,
        tutorId: c.tutor_id ?? undefined,
        nombre: c.nombre_titular,
      };
    } catch (err) {
      await cliente.query('ROLLBACK').catch(() => undefined);
      throw err;
    } finally {
      cliente.release();
    }
  }

  async listarDispositivos(academiaId: string): Promise<DispositivoVinculado[]> {
    const res = await this.pool.query<{
      id: string;
      rol: 'instructor' | 'tutor';
      usuario_id: string | null;
      tutor_id: string | null;
      nombre_titular: string;
      nombre: string;
      vinculado_en: string | Date;
      revocado_en: string | Date | null;
    }>(
      `SELECT id, rol, usuario_id, tutor_id, nombre_titular, nombre, vinculado_en, revocado_en
       FROM dispositivos_vinculados WHERE academia_id = $1 ORDER BY vinculado_en DESC`,
      [academiaId],
    );
    const sinodales = await this.pool.query<{
      dispositivo_id: string;
      nombre_sinodal: string;
      nombre_dispositivo: string;
      usado_en: string | Date;
      revocado_en: string | Date | null;
      expira_en: string | Date;
    }>(
      `SELECT dispositivo_id, nombre_sinodal, nombre_dispositivo, usado_en, revocado_en, expira_en
       FROM accesos_sinodal WHERE academia_id = $1 AND dispositivo_id IS NOT NULL`,
      [academiaId],
    );
    const ahora = Date.now();
    const lista: DispositivoVinculado[] = res.rows.map((f) => ({
      id: f.id,
      rol: f.rol,
      usuarioId: f.usuario_id,
      tutorId: f.tutor_id,
      titular: f.nombre_titular,
      nombre: f.nombre,
      vinculadoEnIso: new Date(f.vinculado_en).toISOString(),
      revocado: f.revocado_en !== null,
    }));
    for (const s of sinodales.rows) {
      lista.push({
        id: s.dispositivo_id,
        rol: 'sinodal',
        usuarioId: null,
        tutorId: null,
        titular: s.nombre_sinodal,
        nombre: s.nombre_dispositivo,
        vinculadoEnIso: new Date(s.usado_en).toISOString(),
        revocado: s.revocado_en !== null || new Date(s.expira_en).getTime() <= ahora,
      });
    }
    return lista.sort((a, b) => b.vinculadoEnIso.localeCompare(a.vinculadoEnIso));
  }

  async revocarDispositivo(academiaId: string, dispositivoId: string, ahoraIso: string): Promise<boolean> {
    const res = await this.pool.query(
      `UPDATE dispositivos_vinculados SET revocado_en = $1
       WHERE id = $2 AND academia_id = $3 AND revocado_en IS NULL`,
      [ahoraIso, dispositivoId, academiaId],
    );
    if ((res.rowCount ?? 0) === 1) return true;
    const sin = await this.pool.query(
      `UPDATE accesos_sinodal SET revocado_en = $1
       WHERE dispositivo_id = $2 AND academia_id = $3 AND revocado_en IS NULL`,
      [ahoraIso, dispositivoId, academiaId],
    );
    return (sin.rowCount ?? 0) === 1;
  }

  async dispositivoActivo(dispositivoId: string): Promise<boolean> {
    const res = await this.pool.query(
      `SELECT 1 FROM dispositivos_vinculados d
       LEFT JOIN usuarios_academia u ON u.id = d.usuario_id
       WHERE d.id = $1 AND d.revocado_en IS NULL AND (d.usuario_id IS NULL OR u.activo = TRUE)`,
      [dispositivoId],
    );
    if (res.rows.length > 0) return true;
    const sinodal = await this.pool.query(
      `SELECT 1 FROM accesos_sinodal
       WHERE dispositivo_id = $1 AND revocado_en IS NULL AND expira_en > NOW()`,
      [dispositivoId],
    );
    return sinodal.rows.length > 0;
  }

  async guardarAccesoSinodal(acceso: NuevoAccesoSinodal): Promise<void> {
    await this.pool.query(
      `INSERT INTO accesos_sinodal
        (hash_codigo, academia_id, convocatoria_id, nombre_sinodal, creado_por, valido_desde, expira_en)
       VALUES ($1, $2, $3, $4, $5, $6, $7)`,
      [
        acceso.hashCodigo,
        acceso.academiaId,
        acceso.convocatoriaId,
        acceso.nombreSinodal,
        acceso.creadoPor,
        acceso.validoDesdeIso,
        acceso.expiraEnIso,
      ],
    );
  }

  async consumirAccesoSinodal(
    hashCodigo: string,
    dispositivoId: string,
    nombreDispositivo: string,
    ahoraIso: string,
  ): Promise<AccesoSinodalConsumido | null> {
    const res = await this.pool.query<{
      academia_id: string;
      convocatoria_id: string;
      nombre_sinodal: string;
      expira_en: string | Date;
    }>(
      `UPDATE accesos_sinodal
       SET usado_en = $1, dispositivo_id = $2, nombre_dispositivo = $3
       WHERE hash_codigo = $4 AND usado_en IS NULL AND revocado_en IS NULL
         AND valido_desde <= $1 AND expira_en > $1
       RETURNING academia_id, convocatoria_id, nombre_sinodal, expira_en`,
      [ahoraIso, dispositivoId, nombreDispositivo, hashCodigo],
    );
    const f = res.rows[0];
    if (!f) return null;
    return {
      academiaId: f.academia_id,
      convocatoriaId: f.convocatoria_id,
      nombreSinodal: f.nombre_sinodal,
      expiraEnIso: new Date(f.expira_en).toISOString(),
    };
  }

  async cerrar(): Promise<void> {
    await this.pool.end();
  }
}
