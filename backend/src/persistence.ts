import { candidatosPrefijo } from './prefijos.ts';
import { randomUUID, timingSafeEqual } from 'node:crypto';
import { mkdirSync } from 'node:fs';
import { dirname } from 'node:path';
import { DatabaseSync } from 'node:sqlite';
import type { RolUsuarioDoyang } from './auth.ts';
import { hashPasswordScrypt, verificarPasswordScrypt } from './auth.ts';
import { validarPermisoRolOperacion } from './permisos.ts';
import { limpiarEstadoSalud, limpiarHistorialSalud, puedeRevocarSalud, REVOCAR_SALUD } from './salud.ts';

export { validarPermisoRolOperacion };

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
  /** Solo con `permitirParcial`: lo que no se guardó y por qué. */
  rechazados: EventoRechazado[];
}

export type CodigoRechazo =
  | 'PERMISO_DENEGADO'
  | 'AISLAMIENTO_TENANT'
  | 'VIOLACION_PCI'
  | 'DATOS_INVALIDOS'
  | 'CONFLICTO_ID';

export interface EventoRechazado {
  id: string;
  codigo: CodigoRechazo;
  motivo: string;
}

/** Datos para dar de alta o actualizar a la persona dueña de una academia. */
export interface NuevoDueno {
  academiaId: string;
  nombreAcademia: string;
  correo: string;
  nombre: string;
  password: string;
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
  rol: 'dueno' | 'recepcion' | 'instructor' | 'tutor';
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

/**
 * Al terminar el día del examen la tablet ya no puede ver a los alumnos, pero
 * todavía puede mandar lo que calificó sin señal durante estos días.
 */
export const GRACIA_ENVIO_SINODAL_MS = 7 * 24 * 60 * 60 * 1000;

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

export interface OpcionesLoteOutbox {
  /** Guarda lo válido y devuelve lo demás en `rechazados`, sin tirar el lote. */
  permitirParcial?: boolean;
}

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
    opciones?: OpcionesLoteOutbox,
  ): Promise<ResultadoLoteOutbox>;
  /**
   * Identidad de esta base de datos. Si la base se vuelve a crear cambia, y la
   * computadora sabe que tiene que pedir los cambios desde el principio.
   */
  obtenerIdentidad(): Promise<string>;
  /** Crea a la persona dueña o le cambia nombre y contraseña si ya existe. */
  guardarDueno(dueno: NuevoDueno): Promise<void>;
  /** Apaga las cuentas que todavía abren con la contraseña de demostración. */
  desactivarCuentasDemo(): Promise<number>;
  /** ¿Hay al menos una persona dueña activa que pueda entrar? */
  hayDuenoActivo(): Promise<boolean>;
  obtenerResumenAcademia(academiaId: string): Promise<ResumenSqlAcademia | null>;
  obtenerSnapshotAcademia(academiaId: string): Promise<Record<string, unknown> | null>;
  /**
   * Cambios que mandaron celulares y tablets (instructor, sinodal, familia)
   * después de `desdeSecuencia`, en el orden en que llegaron. Con
   * `incluirRecepcion`, también los de las computadoras y tablets de recepción
   * (dueño y recepción), para que cada aparato reciba lo de los demás.
   */
  listarCambiosParaComputadora(
    academiaId: string,
    desdeSecuencia: number,
    limite: number,
    opciones?: { incluirRecepcion?: boolean },
  ): Promise<CambioParaComputadora[]>;
  /** Número del último cambio guardado para la computadora; 0 si no hay. */
  obtenerSecuenciaCambios(academiaId: string): Promise<number>;
  /** Id del cambio que tiene esa secuencia. Sirve para notar si el servidor se restauró. */
  obtenerIdDeCambio(academiaId: string, secuencia: number): Promise<string | null>;
  /**
   * Aparta un prefijo para un aparato de recepción: el sugerido si nadie lo usa
   * (ni otro aparato ni folios ya subidos), si no el siguiente número libre.
   * [yaLoUsaba]: el aparato ya emitió folios con el sugerido antes de que
   * existieran los prefijos repartidos (la computadora de siempre); esos folios
   * no le impiden quedárselo.
   */
  reservarPrefijoAparato(
    academiaId: string,
    sugerido: string,
    usuarioId: string,
    ahoraIso: string,
    yaLoUsaba?: boolean,
  ): Promise<string>;
  verificarTicketPorFolio(
    academiaId: string,
    folio: string,
    codigo: string,
  ): Promise<VerificacionTicketPublica>;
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
  /**
   * ¿La sesión de ese aparato sigue sirviendo? Con `soloEnvio`, la tablet del
   * sinodal tiene unos días más después del examen para mandar lo pendiente.
   */
  dispositivoActivo(dispositivoId: string, opciones?: { soloEnvio?: boolean }): Promise<boolean>;
  /** Guarda el QR del sinodal (solo su hash). */
  guardarAccesoSinodal(acceso: NuevoAccesoSinodal): Promise<void>;
  /**
   * Usa el QR del sinodal una sola vez, dentro del día del examen, y deja la
   * tablet vinculada hasta que termine ese día. Devuelve null si no sirve.
   * La misma tablet (mismo `dispositivoId`) puede repetir el canje: si se cortó
   * la señal antes de recibir la respuesta, el QR no queda quemado.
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

/** El QR del recibo es `dojang://verify/<academia>/<folio>/<código>`. */
function mismoCodigo(qr: string, dado: string): boolean {
  const a = Buffer.from(qr.split('/').pop() ?? '');
  const b = Buffer.from(dado);
  return a.length > 0 && a.length === b.length && timingSafeEqual(a, b);
}

export function validarPayloadSinDatosTarjeta(valor: unknown): void {
  inspeccionarValorSinDatosTarjeta(valor, new WeakSet<object>());
}

const TEXTO_OCULTO = '[dato de tarjeta oculto]';

/**
 * Copia del estado con cualquier número de tarjeta o CVV tapado. Un texto libre
 * con esos datos no se guarda nunca, pero tampoco debe frenar todo lo demás.
 */
export function ocultarDatosTarjeta(valor: unknown): { limpio: unknown; ocultados: number } {
  let ocultados = 0;
  const limpiar = (actual: unknown): unknown => {
    if (typeof actual === 'string') {
      if (!PATRON_PAN_TARJETA.test(actual) && !PATRON_CVV.test(actual)) return actual;
      ocultados++;
      return TEXTO_OCULTO;
    }
    if (Array.isArray(actual)) return actual.map(limpiar);
    if (typeof actual === 'object' && actual !== null) {
      return Object.fromEntries(
        Object.entries(actual as Record<string, unknown>).map(([clave, v]) => [
          clave,
          CLAVES_EXCLUIDAS_INSPECCION_PCI.has(clave) ? v : limpiar(v),
        ]),
      );
    }
    return actual;
  };
  return { limpio: limpiar(valor), ocultados };
}

export const PASSWORD_DEMO = 'DemoPassword2026!';

/**
 * Llave interna de un evento. Los ids los pone cada aparato, así que se separan
 * por academia y, si vienen de un celular o tablet, también por su sesión: nadie
 * puede ocupar el id que va a usar otro.
 */
function llaveEvento(academiaId: string, usuarioId: string, rol: RolUsuarioDoyang, id: string): string {
  return ROLES_QUE_MANDAN_CAMBIOS.has(rol)
    ? `${academiaId}/${usuarioId}/${id}`
    : `${academiaId}/${id}`;
}

function conLlavesOrdenadas(valor: unknown): unknown {
  if (Array.isArray(valor)) return valor.map(conLlavesOrdenadas);
  if (typeof valor === 'object' && valor !== null) {
    const fila = valor as Record<string, unknown>;
    return Object.fromEntries(
      Object.keys(fila)
        .sort()
        .map((k) => [k, conLlavesOrdenadas(fila[k])]),
    );
  }
  return valor;
}

function mismoEvento(
  previo: { tipo_operacion: string; entidad_id: string; payload: unknown },
  ev: EventoOutboxSync,
): boolean {
  return (
    previo.tipo_operacion === ev.tipoOperacion &&
    previo.entidad_id === ev.entidadId &&
    JSON.stringify(conLlavesOrdenadas(previo.payload)) ===
      JSON.stringify(conLlavesOrdenadas(JSON.parse(JSON.stringify(ev.payload))))
  );
}

function errorConflicto(ev: EventoOutboxSync): Error {
  return new Error(
    `CONFLICTO_ID: El movimiento '${ev.id}' ya existe en el servidor con otro contenido. No se guardó para no perder ninguno de los dos.`,
  );
}

const CODIGOS_RECHAZO: readonly CodigoRechazo[] = [
  'PERMISO_DENEGADO',
  'AISLAMIENTO_TENANT',
  'VIOLACION_PCI',
  'DATOS_INVALIDOS',
  'CONFLICTO_ID',
];

/** Convierte un error de validación en un rechazo; null si es una falla real. */
export function comoRechazo(id: string, err: unknown): EventoRechazado | null {
  const texto = err instanceof Error ? err.message : String(err);
  const codigo = CODIGOS_RECHAZO.find((c) => texto.startsWith(`${c}:`));
  return codigo ? { id, codigo, motivo: texto.slice(codigo.length + 1).trim() } : null;
}

function validarEvento(
  academiaId: string,
  usuarioId: string,
  rol: RolUsuarioDoyang,
  ev: EventoOutboxSync,
): void {
  if (ev.academiaId !== academiaId) {
    throw new Error(
      `AISLAMIENTO_TENANT: El evento '${ev.id}' pertenece a '${ev.academiaId}' y no a '${academiaId}'.`,
    );
  }
  validarPermisoRolOperacion(rol, ev.tipoOperacion);
  if (ev.tipoOperacion === REVOCAR_SALUD && !puedeRevocarSalud({ rol, sub: usuarioId }, ev.entidadId)) {
    throw new Error('PERMISO_DENEGADO: Solo la propia familia retira su permiso.');
  }
  validarPayloadSinDatosTarjeta(ev.payload);
}

/** Separa los eventos válidos de los rechazados (o lanza si no se permite parcial). */
function validarLote(
  academiaId: string,
  usuarioId: string,
  rol: RolUsuarioDoyang,
  eventos: EventoOutboxSync[],
  permitirParcial: boolean,
): { validos: EventoOutboxSync[]; rechazados: EventoRechazado[] } {
  const validos: EventoOutboxSync[] = [];
  const rechazados: EventoRechazado[] = [];
  for (const ev of eventos) {
    try {
      validarEvento(academiaId, usuarioId, rol, ev);
      validos.push(ev);
    } catch (err) {
      const rechazo = permitirParcial ? comoRechazo(ev.id, err) : null;
      if (!rechazo) throw err;
      rechazados.push(rechazo);
    }
  }
  return { validos, rechazados };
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

function validarImportes(ev: EventoOutboxSync): void {
  if (ev.tipoOperacion === 'EMITIR_TICKET_PAGO') {
    extraerEnteroPositivoFinito(ev.payload.totalPagadoCentavos, 'totalPagadoCentavos');
    if (!String(ev.payload.folio ?? '').trim()) {
      throw new Error('DATOS_INVALIDOS: El folio del ticket es obligatorio.');
    }
  } else if (ev.tipoOperacion === 'REGISTRAR_GASTO') {
    extraerEnteroPositivoFinito(ev.payload.montoCentavos, 'montoCentavos');
  }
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
/** Academias y cuentas de demostración (solo con MI_DOYANG_SEED_DEMO=true). */
const ACADEMIAS_DEMO = [
  {
    id: 'acad-leones-tkd',
    nombre: 'Doyang Leones TKD',
    lema: 'Disciplina, Honor y Perseverancia',
    colorPrimarioHex: '#1644AD',
    prefijoCaja: 'CAJA1',
  },
  {
    id: 'academia-otra-2',
    nombre: 'Academia Tigres Norte',
    lema: 'Espíritu Indomable',
    colorPrimarioHex: '#BC2220',
    prefijoCaja: 'CAJA2',
  },
] as const;

const USUARIOS_DEMO: ReadonlyArray<{
  id: string;
  academiaId: string;
  correo: string;
  nombre: string;
  rol: RolUsuarioDoyang;
  tutorId?: string;
}> = [
  {
    id: 'dueno-1',
    academiaId: 'acad-leones-tkd',
    correo: 'sabonim@leones.tkd',
    nombre: 'Sabonim Carlos (Dueño)',
    rol: 'dueno',
  },
  {
    id: 'recepcion-1',
    academiaId: 'acad-leones-tkd',
    correo: 'recepcion@leones.tkd',
    nombre: 'Recepción Mostrador',
    rol: 'recepcion',
  },
  {
    id: 'tutor-laura',
    academiaId: 'acad-leones-tkd',
    correo: 'laura@familia.mx',
    nombre: 'Laura López',
    rol: 'tutor',
    tutorId: 'tutor-laura',
  },
  {
    id: 'instructor-kim',
    academiaId: 'acad-leones-tkd',
    correo: 'kim@leones.tkd',
    nombre: 'Instructor Kim',
    rol: 'instructor',
  },
  {
    id: 'dueno-otra-2',
    academiaId: 'academia-otra-2',
    correo: 'director@tigres.tkd',
    nombre: 'Director Tigres',
    rol: 'dueno',
  },
];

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
        rol TEXT NOT NULL CHECK (rol IN ('dueno', 'recepcion', 'instructor', 'tutor')),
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
        rol TEXT NOT NULL CHECK (rol IN ('dueno', 'recepcion', 'instructor', 'tutor')),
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

      CREATE TABLE IF NOT EXISTS ajustes_servidor (
        clave TEXT PRIMARY KEY,
        valor TEXT NOT NULL
      );

      CREATE TABLE IF NOT EXISTS prefijos_aparatos (
        academia_id TEXT NOT NULL REFERENCES academias(id) ON DELETE CASCADE,
        prefijo TEXT NOT NULL,
        usuario_id TEXT NOT NULL,
        creado_en_iso TEXT NOT NULL,
        PRIMARY KEY (academia_id, prefijo)
      );
    `);
    this.db
      .prepare(`INSERT OR IGNORE INTO ajustes_servidor (clave, valor) VALUES ('identidad', ?)`)
      .run(randomUUID());
  }

  async obtenerIdentidad(): Promise<string> {
    const fila = this.db
      .prepare(`SELECT valor FROM ajustes_servidor WHERE clave = 'identidad'`)
      .get() as { valor: string };
    return fila.valor;
  }

  async reservarPrefijoAparato(
    academiaId: string,
    sugerido: string,
    usuarioId: string,
    ahoraIso: string,
    yaLoUsaba = false,
  ): Promise<string> {
    const conFolios = this.db.prepare(
      `SELECT 1 FROM tickets_pago WHERE academia_id = ? AND folio LIKE ? LIMIT 1`,
    );
    const apartar = this.db.prepare(
      `INSERT OR IGNORE INTO prefijos_aparatos (academia_id, prefijo, usuario_id, creado_en_iso)
       VALUES (?, ?, ?, ?)`,
    );
    const propio = sugerido.trim().toUpperCase();
    for (const prefijo of candidatosPrefijo(sugerido)) {
      const perdonar = yaLoUsaba && prefijo === propio;
      if (!perdonar && conFolios.get(academiaId, `${prefijo}-%`)) continue;
      const r = apartar.run(academiaId, prefijo, usuarioId, ahoraIso);
      if (Number(r.changes) === 1) return prefijo;
    }
    throw new Error('Ya no hay prefijos libres para más aparatos en esta academia.');
  }

  async obtenerSecuenciaCambios(academiaId: string): Promise<number> {
    const fila = this.db
      .prepare(`SELECT MAX(secuencia) AS n FROM cambios_para_computadora WHERE academia_id = ?`)
      .get(academiaId) as { n: number | null };
    return Number(fila.n ?? 0);
  }

  async obtenerIdDeCambio(academiaId: string, secuencia: number): Promise<string | null> {
    const fila = this.db
      .prepare(`SELECT evento_id FROM cambios_para_computadora WHERE academia_id = ? AND secuencia = ?`)
      .get(academiaId, secuencia) as { evento_id: string } | undefined;
    return fila?.evento_id ?? null;
  }

  async guardarDueno(dueno: NuevoDueno): Promise<void> {
    const ahora = new Date().toISOString();
    const correo = dueno.correo.trim().toLowerCase();
    const previo = this.db
      .prepare(`SELECT id, academia_id FROM usuarios_academia WHERE correo = ?`)
      .get(correo) as { id: string; academia_id: string } | undefined;
    if (previo && previo.academia_id !== dueno.academiaId) {
      throw new Error('DATOS_INVALIDOS: Ese correo ya pertenece a otra academia.');
    }
    this.db
      .prepare(`INSERT OR IGNORE INTO academias (id, nombre, actualizado_en_iso) VALUES (?, ?, ?)`)
      .run(dueno.academiaId, dueno.nombreAcademia, ahora);
    const hash = hashPasswordScrypt(dueno.password);
    if (previo) {
      this.db
        .prepare(
          `UPDATE usuarios_academia SET nombre = ?, rol = 'dueno', password_hash = ?, activo = 1 WHERE id = ?`,
        )
        .run(dueno.nombre, hash, previo.id);
      return;
    }
    this.db
      .prepare(
        `INSERT INTO usuarios_academia (id, academia_id, correo, nombre, rol, password_hash, activo)
         VALUES (?, ?, ?, ?, 'dueno', ?, 1)`,
      )
      .run(`dueno-${randomUUID()}`, dueno.academiaId, correo, dueno.nombre, hash);
  }

  async desactivarCuentasDemo(): Promise<number> {
    const filas = this.db
      .prepare(`SELECT id, password_hash FROM usuarios_academia WHERE activo = 1`)
      .all() as Array<{ id: string; password_hash: string }>;
    let apagadas = 0;
    for (const f of filas) {
      if (!verificarPasswordScrypt(PASSWORD_DEMO, f.password_hash)) continue;
      this.db.prepare(`UPDATE usuarios_academia SET activo = 0 WHERE id = ?`).run(f.id);
      apagadas++;
    }
    return apagadas;
  }

  async hayDuenoActivo(): Promise<boolean> {
    return Boolean(
      this.db.prepare(`SELECT 1 FROM usuarios_academia WHERE rol = 'dueno' AND activo = 1 LIMIT 1`).get(),
    );
  }

  async sembrarDemoDesarrollo(): Promise<void> {
    const ahora = new Date().toISOString();
    const stmtAcademia = this.db.prepare(
      `INSERT OR IGNORE INTO academias (id, nombre, lema, color_primario_hex, prefijo_caja, actualizado_en_iso)
       VALUES (?, ?, ?, ?, ?, ?)`,
    );
    for (const a of ACADEMIAS_DEMO) {
      stmtAcademia.run(a.id, a.nombre, a.lema, a.colorPrimarioHex, a.prefijoCaja, ahora);
    }

    const stmtUsuario = this.db.prepare(
      `INSERT OR IGNORE INTO usuarios_academia
        (id, academia_id, correo, nombre, rol, tutor_id_opcional, password_hash, activo)
       VALUES (?, ?, ?, ?, ?, ?, ?, 1)`,
    );
    for (const u of USUARIOS_DEMO) {
      stmtUsuario.run(
        u.id,
        u.academiaId,
        u.correo.toLowerCase(),
        u.nombre,
        u.rol,
        u.tutorId ?? null,
        hashPasswordScrypt(PASSWORD_DEMO),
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

  /** Quita del historial y del estado guardado los datos médicos de una familia. */
  private borrarSaludSqlite(academiaId: string, tutorId: string): void {
    const fila = this.db
      .prepare('SELECT estado_json FROM snapshots_academia WHERE academia_id = ?')
      .get(academiaId) as { estado_json: string } | undefined;
    const estado = fila ? (JSON.parse(fila.estado_json) as Record<string, unknown>) : null;
    for (const [tabla, llave, origen] of [
      ['cambios_para_computadora', 'secuencia', 'usuario_origen'],
      ['eventos_outbox_procesados', 'evento_id', "''"],
    ]) {
      const filas = this.db
        .prepare(
          `SELECT ${llave} AS llave, entidad_id, ${origen} AS origen, payload_json
           FROM ${tabla} WHERE academia_id = ? AND payload_json LIKE '%Opcional%'`,
        )
        .all(academiaId) as Array<{ llave: number | string; entidad_id: string; origen: string; payload_json: string }>;
      const cambios = filas.map((f) => ({
        llave: f.llave,
        entidadId: f.entidad_id,
        usuarioOrigen: f.origen,
        payload: JSON.parse(f.payload_json) as Record<string, unknown>,
      }));
      const escribir = this.db.prepare(
        `UPDATE ${tabla} SET payload_json = ? WHERE academia_id = ? AND ${llave} = ?`,
      );
      for (const { cambio, payload } of limpiarHistorialSalud(cambios, estado, tutorId)) {
        escribir.run(JSON.stringify(payload), academiaId, cambio.llave);
      }
    }
    if (estado) {
      this.db
        .prepare('UPDATE snapshots_academia SET estado_json = ? WHERE academia_id = ?')
        .run(JSON.stringify(limpiarEstadoSalud(estado, tutorId)), academiaId);
    }
  }

  async procesarLoteOutbox(
    academiaId: string,
    usuarioId: string,
    rol: RolUsuarioDoyang,
    eventos: EventoOutboxSync[],
    snapshotOpcional?: Record<string, unknown>,
    opciones: OpcionesLoteOutbox = {},
  ): Promise<ResultadoLoteOutbox> {
    const permitirParcial = opciones.permitirParcial === true;
    const { validos, rechazados } = validarLote(academiaId, usuarioId, rol, eventos, permitirParcial);
    if (snapshotOpcional) {
      if (permitirParcial) {
        snapshotOpcional = ocultarDatosTarjeta(snapshotOpcional).limpio as Record<string, unknown>;
      } else {
        validarPayloadSinDatosTarjeta(snapshotOpcional);
      }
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

      // Antes de separar las llaves se guardaba el id tal cual: se sigue reconociendo.
      const stmtExiste = this.db.prepare(
        `SELECT tipo_operacion, entidad_id, payload_json FROM eventos_outbox_procesados
         WHERE academia_id = ? AND (evento_id = ? OR evento_id = ?)`,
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

      for (const ev of validos) {
        const llave = llaveEvento(academiaId, usuarioId, rol, ev.id);
        const ya = stmtExiste.get(
          academiaId,
          llave,
          ROLES_QUE_MANDAN_CAMBIOS.has(rol) ? llave : ev.id,
        ) as { tipo_operacion: string; entidad_id: string; payload_json: string } | undefined;
        if (ya) {
          if (mismoEvento({ ...ya, payload: JSON.parse(ya.payload_json) }, ev)) {
            duplicadosIgnorados++;
            continue;
          }
          const conflicto = errorConflicto(ev);
          if (!permitirParcial) throw conflicto;
          rechazados.push(comoRechazo(ev.id, conflicto) as EventoRechazado);
          continue;
        }

        this.db.exec('SAVEPOINT evento');
        try {
          this.aplicarEfectoRelacionalSqlite(academiaId, ev, ahora);
          this.db.exec('RELEASE evento');
        } catch (err) {
          this.db.exec('ROLLBACK TO evento');
          this.db.exec('RELEASE evento');
          const rechazo = permitirParcial ? comoRechazo(ev.id, err) : null;
          if (!rechazo) throw err;
          rechazados.push(rechazo);
          continue;
        }

        stmtInsertOutbox.run(
          llave,
          academiaId,
          ev.tipoOperacion,
          ev.entidadId,
          ev.creadoEnIso,
          JSON.stringify(ev.payload),
          ahora,
        );
        if (ev.tipoOperacion === REVOCAR_SALUD) this.borrarSaludSqlite(academiaId, ev.entidadId);
        // Todo cambio queda en el registro: también lo de una computadora o
        // tablet de recepción, para que los demás aparatos lo reciban.
        {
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
      rechazados,
    };
  }

  async listarCambiosParaComputadora(
    academiaId: string,
    desdeSecuencia: number,
    limite: number,
    opciones: { incluirRecepcion?: boolean } = {},
  ): Promise<CambioParaComputadora[]> {
    const filas = this.db
      .prepare(
        `SELECT secuencia, evento_id, tipo_operacion, entidad_id, payload_json,
                rol_origen, usuario_origen, creado_en_iso, recibido_en_iso
         FROM cambios_para_computadora
         WHERE academia_id = ? AND secuencia > ?
           AND (? = 1 OR rol_origen NOT IN ('dueno', 'recepcion'))
         ORDER BY secuencia ASC
         LIMIT ?`,
      )
      .all(academiaId, desdeSecuencia, opciones.incluirRecepcion ? 1 : 0, limite) as Array<
      Record<string, unknown>
    >;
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
    codigo: string,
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

    if (!fila || !mismoCodigo(fila.codigo_verificacion_qr, codigo)) {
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
        rol: 'dueno' | 'recepcion' | 'instructor' | 'tutor';
        usuario_id: string | null;
        tutor_id: string | null;
        nombre_titular: string;
      };
      if (c.rol === 'instructor') {
        // Sin `await` dentro de la transacción: otra petición se metería a la mitad.
        const usuario = this.db
          .prepare(
            `SELECT 1 FROM usuarios_academia
             WHERE id = ? AND academia_id = ? AND rol = 'instructor' AND activo = 1`,
          )
          .get(c.usuario_id, c.academia_id);
        if (!usuario) {
          this.db.exec('ROLLBACK');
          return null;
        }
      } else if (c.rol === 'tutor' && !c.tutor_id) {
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

  async dispositivoActivo(
    dispositivoId: string,
    opciones: { soloEnvio?: boolean } = {},
  ): Promise<boolean> {
    const limite = new Date(Date.now() - (opciones.soloEnvio ? GRACIA_ENVIO_SINODAL_MS : 0)).toISOString();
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
      .get(dispositivoId, limite);
    return Boolean(sinodal);
  }

  async guardarAccesoSinodal(acceso: NuevoAccesoSinodal): Promise<void> {
    // Un QR nuevo deja sin efecto los anteriores que nadie usó.
    this.db
      .prepare(
        `UPDATE accesos_sinodal SET revocado_en_iso = ?
         WHERE academia_id = ? AND convocatoria_id = ? AND usado_en_iso IS NULL AND revocado_en_iso IS NULL`,
      )
      .run(new Date().toISOString(), acceso.academiaId, acceso.convocatoriaId);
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
         WHERE hash_codigo = ? AND revocado_en_iso IS NULL
           AND (usado_en_iso IS NULL OR dispositivo_id = ?)
           AND valido_desde_iso <= ? AND expira_en_iso > ?`,
      )
      .run(ahoraIso, dispositivoId, nombreDispositivo, hashCodigo, dispositivoId, ahoraIso, ahoraIso);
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
    // Las migraciones de producción se ejecutan en orden: sql/001 … sql/005.
    await this.pool.query('SELECT 1');
  }

  async obtenerIdentidad(): Promise<string> {
    const res = await this.pool.query<{ valor: string }>(
      `SELECT valor FROM ajustes_servidor WHERE clave = 'identidad'`,
    );
    const valor = res.rows[0]?.valor;
    if (!valor) throw new Error('Falta correr sql/005_identidad_servidor.sql.');
    return valor;
  }

  async reservarPrefijoAparato(
    academiaId: string,
    sugerido: string,
    usuarioId: string,
    ahoraIso: string,
    yaLoUsaba = false,
  ): Promise<string> {
    const propio = sugerido.trim().toUpperCase();
    for (const prefijo of candidatosPrefijo(sugerido)) {
      const perdonar = yaLoUsaba && prefijo === propio;
      // Una sola sentencia: si dos aparatos piden a la vez, solo uno se lo queda.
      const res = await this.pool.query<{ prefijo: string }>(
        `INSERT INTO prefijos_aparatos (academia_id, prefijo, usuario_id, creado_en_iso)
         SELECT $1, $2, $3, $4
         WHERE $6::boolean OR NOT EXISTS (
           SELECT 1 FROM tickets_pago WHERE academia_id = $1 AND folio LIKE $5
         )
         ON CONFLICT DO NOTHING
         RETURNING prefijo`,
        [academiaId, prefijo, usuarioId, ahoraIso, `${prefijo}-%`, perdonar],
      );
      if (res.rows.length === 1) return prefijo;
    }
    throw new Error('Ya no hay prefijos libres para más aparatos en esta academia.');
  }

  async obtenerSecuenciaCambios(academiaId: string): Promise<number> {
    const res = await this.pool.query<{ n: string | number | null }>(
      `SELECT MAX(secuencia) AS n FROM cambios_para_computadora WHERE academia_id = $1`,
      [academiaId],
    );
    return Number(res.rows[0]?.n ?? 0);
  }

  async obtenerIdDeCambio(academiaId: string, secuencia: number): Promise<string | null> {
    const res = await this.pool.query<{ evento_id: string }>(
      `SELECT evento_id FROM cambios_para_computadora WHERE academia_id = $1 AND secuencia = $2`,
      [academiaId, secuencia],
    );
    return res.rows[0]?.evento_id ?? null;
  }

  async guardarDueno(dueno: NuevoDueno): Promise<void> {
    const correo = dueno.correo.trim().toLowerCase();
    await this.pool.query(
      `INSERT INTO academias (id, nombre) VALUES ($1, $2) ON CONFLICT (id) DO NOTHING`,
      [dueno.academiaId, dueno.nombreAcademia],
    );
    const res = await this.pool.query(
      `INSERT INTO usuarios_academia (id, academia_id, correo, nombre, rol, password_hash, activo)
       VALUES ($1, $2, $3, $4, 'dueno', $5, TRUE)
       ON CONFLICT (correo) DO UPDATE
       SET nombre = EXCLUDED.nombre, rol = 'dueno', password_hash = EXCLUDED.password_hash, activo = TRUE
       WHERE usuarios_academia.academia_id = EXCLUDED.academia_id`,
      [`dueno-${randomUUID()}`, dueno.academiaId, correo, dueno.nombre, hashPasswordScrypt(dueno.password)],
    );
    if ((res.rowCount ?? 0) !== 1) {
      throw new Error('DATOS_INVALIDOS: Ese correo ya pertenece a otra academia.');
    }
  }

  async desactivarCuentasDemo(): Promise<number> {
    const res = await this.pool.query<{ id: string; password_hash: string }>(
      `SELECT id, password_hash FROM usuarios_academia WHERE activo = TRUE`,
    );
    const demo = res.rows.filter((f) => verificarPasswordScrypt(PASSWORD_DEMO, f.password_hash));
    for (const f of demo) {
      await this.pool.query(`UPDATE usuarios_academia SET activo = FALSE WHERE id = $1`, [f.id]);
    }
    return demo.length;
  }

  async hayDuenoActivo(): Promise<boolean> {
    const res = await this.pool.query(
      `SELECT 1 FROM usuarios_academia WHERE rol = 'dueno' AND activo = TRUE LIMIT 1`,
    );
    return res.rows.length > 0;
  }

  async sembrarDemoDesarrollo(): Promise<void> {
    // Solo se llama con MI_DOYANG_SEED_DEMO=true; el servidor en red se niega a
    // arrancar con cuentas de demostración.
    for (const a of ACADEMIAS_DEMO) {
      await this.pool.query(
        `INSERT INTO academias (id, nombre, lema, color_primario_hex, prefijo_caja)
         VALUES ($1, $2, $3, $4, $5) ON CONFLICT (id) DO NOTHING`,
        [a.id, a.nombre, a.lema, a.colorPrimarioHex, a.prefijoCaja],
      );
    }
    for (const u of USUARIOS_DEMO) {
      await this.pool.query(
        `INSERT INTO usuarios_academia
           (id, academia_id, correo, nombre, rol, tutor_id_opcional, password_hash, activo)
         VALUES ($1, $2, $3, $4, $5, $6, $7, TRUE) ON CONFLICT DO NOTHING`,
        [u.id, u.academiaId, u.correo.toLowerCase(), u.nombre, u.rol, u.tutorId ?? null, hashPasswordScrypt(PASSWORD_DEMO)],
      );
    }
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

  /** Igual que en SQLite; va dentro de la transacción del lote. */
  private async borrarSaludPostgres(
    cliente: { query: (texto: string, valores?: unknown[]) => Promise<{ rows: Array<Record<string, unknown>> }> },
    academiaId: string,
    tutorId: string,
  ): Promise<void> {
    const previo = await cliente.query(
      'SELECT estado_json FROM snapshots_academia WHERE academia_id = $1 FOR UPDATE',
      [academiaId],
    );
    const estado = (previo.rows[0]?.estado_json ?? null) as Record<string, unknown> | null;
    for (const [tabla, llave, origen] of [
      ['cambios_para_computadora', 'secuencia', 'usuario_origen'],
      ['eventos_outbox_procesados', 'evento_id', "''"],
    ]) {
      const res = await cliente.query(
        `SELECT ${llave} AS llave, entidad_id, ${origen} AS origen, payload_json
         FROM ${tabla} WHERE academia_id = $1 AND payload_json::text LIKE '%Opcional%'`,
        [academiaId],
      );
      const cambios = res.rows.map((f) => ({
        llave: f.llave,
        entidadId: String(f.entidad_id),
        usuarioOrigen: String(f.origen),
        payload: (f.payload_json ?? {}) as Record<string, unknown>,
      }));
      for (const { cambio, payload } of limpiarHistorialSalud(cambios, estado, tutorId)) {
        await cliente.query(
          `UPDATE ${tabla} SET payload_json = $1::jsonb WHERE academia_id = $2 AND ${llave} = $3`,
          [JSON.stringify(payload), academiaId, cambio.llave],
        );
      }
    }
    if (estado) {
      await cliente.query('UPDATE snapshots_academia SET estado_json = $1::jsonb WHERE academia_id = $2', [
        JSON.stringify(limpiarEstadoSalud(estado, tutorId)),
        academiaId,
      ]);
    }
  }

  async procesarLoteOutbox(
    academiaId: string,
    usuarioId: string,
    rol: RolUsuarioDoyang,
    eventos: EventoOutboxSync[],
    snapshotOpcional?: Record<string, unknown>,
    opciones: OpcionesLoteOutbox = {},
  ): Promise<ResultadoLoteOutbox> {
    const permitirParcial = opciones.permitirParcial === true;
    const { validos, rechazados } = validarLote(academiaId, usuarioId, rol, eventos, permitirParcial);
    if (snapshotOpcional) {
      if (permitirParcial) {
        snapshotOpcional = ocultarDatosTarjeta(snapshotOpcional).limpio as Record<string, unknown>;
      } else {
        validarPayloadSinDatosTarjeta(snapshotOpcional);
      }
    }

    const cliente = await this.pool.connect();
    let procesadosNuevos = 0;
    let duplicadosIgnorados = 0;

    try {
      await cliente.query('BEGIN');
      // Un lote a la vez por academia: si dos se cruzan, la computadora podría
      // saltarse la secuencia que se confirmó después.
      await cliente.query('SELECT pg_advisory_xact_lock(hashtext($1))', [academiaId]);
      await cliente.query(
        `INSERT INTO academias (id, nombre) VALUES ($1, $2) ON CONFLICT (id) DO NOTHING`,
        [academiaId, academiaId],
      );

      for (const ev of validos) {
        const llave = llaveEvento(academiaId, usuarioId, rol, ev.id);
        const previo = await cliente.query<{
          tipo_operacion: string;
          entidad_id: string;
          payload_json: unknown;
        }>(
          `SELECT tipo_operacion, entidad_id, payload_json FROM eventos_outbox_procesados
           WHERE academia_id = $1 AND (evento_id = $2 OR evento_id = $3)`,
          [academiaId, llave, ROLES_QUE_MANDAN_CAMBIOS.has(rol) ? llave : ev.id],
        );
        const ya = previo.rows[0];
        if (ya) {
          if (mismoEvento({ ...ya, payload: ya.payload_json }, ev)) {
            duplicadosIgnorados++;
            continue;
          }
          const conflicto = errorConflicto(ev);
          if (!permitirParcial) throw conflicto;
          rechazados.push(comoRechazo(ev.id, conflicto) as EventoRechazado);
          continue;
        }
        // Se validan antes de escribir: en PostgreSQL un error anula toda la transacción.
        try {
          validarImportes(ev);
        } catch (err) {
          const rechazo = permitirParcial ? comoRechazo(ev.id, err) : null;
          if (!rechazo) throw err;
          rechazados.push(rechazo);
          continue;
        }
        const ins = await cliente.query(
          `INSERT INTO eventos_outbox_procesados
            (evento_id, academia_id, tipo_operacion, entidad_id, creado_en_iso, payload_json)
           VALUES ($1, $2, $3, $4, $5, $6::jsonb)
           ON CONFLICT (evento_id) DO NOTHING`,
          [
            llave,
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
        if (ev.tipoOperacion === REVOCAR_SALUD) {
          await this.borrarSaludPostgres(cliente, academiaId, ev.entidadId);
        }
        // Todo cambio queda en el registro (ver la versión SQLite).
        {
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
      return { procesadosNuevos, duplicadosIgnorados, totalRecibidos: eventos.length, rechazados };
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
    opciones: { incluirRecepcion?: boolean } = {},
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
         AND ($4 OR rol_origen NOT IN ('dueno', 'recepcion'))
       ORDER BY secuencia ASC
       LIMIT $3`,
      [academiaId, desdeSecuencia, limite, opciones.incluirRecepcion === true],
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
    codigo: string,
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
    if (!fila || !mismoCodigo(fila.codigo_verificacion_qr, codigo)) return { encontrado: false };
    return {
      encontrado: true,
      folio: fila.folio,
      academiaId: fila.academia_id,
      totalPagadoCentavos: Number(fila.total_pagado_centavos),
      metodoPago: fila.metodo_pago,
      emitidoEnIso: fila.emitido_en_iso,
      cancelado: Boolean(fila.cancelado),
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
        rol: 'dueno' | 'recepcion' | 'instructor' | 'tutor';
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
      } else if (c.rol === 'tutor' && !c.tutor_id) {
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

  async dispositivoActivo(
    dispositivoId: string,
    opciones: { soloEnvio?: boolean } = {},
  ): Promise<boolean> {
    const limite = new Date(Date.now() - (opciones.soloEnvio ? GRACIA_ENVIO_SINODAL_MS : 0)).toISOString();
    const res = await this.pool.query(
      `SELECT 1 FROM dispositivos_vinculados d
       LEFT JOIN usuarios_academia u ON u.id = d.usuario_id
       WHERE d.id = $1 AND d.revocado_en IS NULL AND (d.usuario_id IS NULL OR u.activo = TRUE)`,
      [dispositivoId],
    );
    if (res.rows.length > 0) return true;
    const sinodal = await this.pool.query(
      `SELECT 1 FROM accesos_sinodal
       WHERE dispositivo_id = $1 AND revocado_en IS NULL AND expira_en > $2`,
      [dispositivoId, limite],
    );
    return sinodal.rows.length > 0;
  }

  async guardarAccesoSinodal(acceso: NuevoAccesoSinodal): Promise<void> {
    await this.pool.query(
      `UPDATE accesos_sinodal SET revocado_en = now()
       WHERE academia_id = $1 AND convocatoria_id = $2 AND usado_en IS NULL AND revocado_en IS NULL`,
      [acceso.academiaId, acceso.convocatoriaId],
    );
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
       WHERE hash_codigo = $4 AND revocado_en IS NULL AND (usado_en IS NULL OR dispositivo_id = $2)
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

export { candidatosPrefijo, PATRON_PREFIJO_APARATO } from './prefijos.ts';
