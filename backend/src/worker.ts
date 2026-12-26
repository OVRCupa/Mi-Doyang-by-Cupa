/**
 * Punto de entrada de Mi Doyang API para Cloudflare Workers + Neon Serverless.
 * Usa las tablas reales de Neon (`usuarios_academia`, `snapshots_academia`).
 */
// @ts-ignore - dependencia instalada en backend
import { neon } from '@neondatabase/serverless';
import { createHash, randomBytes } from 'node:crypto';
import { validarPermisoRolOperacion } from './permisos.ts';
import { limpiarEstadoSalud, limpiarHistorialSalud, puedeRevocarSalud, REVOCAR_SALUD } from './salud.ts';
import { huellaCodigoRecuperacion, nuevoCodigoRecuperacion } from './recuperacion.ts';
import { candidatosPrefijo, PATRON_PREFIJO_APARATO } from './prefijos.ts';
import { esRolAdministrativo, filtrarSnapshotPorRol, type SesionParaVista } from './vistas_por_rol.ts';
import {
  buscarConvocatoria,
  ponerCambiosRecientes,
  sellarFirmasSinodal,
  validarEventosSinodal,
  ventanaDiaExamen,
  vistaSinodal,
} from './examen_sinodal.ts';
import {
  firmarJwtDoyang,
  type ClaimsSesionDoyang,
  hashPasswordScrypt,
  verificarJwtDoyang,
  verificarPasswordScrypt,
} from './auth.ts';

export interface Env {
  DATABASE_URL: string;
  JWT_SECRET: string;
  ORIGEN_CORS?: string;
}

function corsHeaders(env: Env, origin: string | null): Record<string, string> {
  const permitido = env.ORIGEN_CORS || '*';
  return {
    'Access-Control-Allow-Origin': origin && permitido !== '*' ? origin : permitido,
    'Access-Control-Allow-Methods': 'GET,POST,PATCH,OPTIONS',
    'Access-Control-Allow-Headers': 'Content-Type,Authorization',
  };
}

function json(data: unknown, status: number, env: Env, origin: string | null): Response {
  return new Response(JSON.stringify(data), {
    status,
    headers: {
      'Content-Type': 'application/json; charset=utf-8',
      ...corsHeaders(env, origin),
    },
  });
}

/** Consulta SQL con plantilla, como la de Neon: regresa las filas. */
export type ConsultaSql = (
  partes: TemplateStringsArray,
  ...valores: unknown[]
) => Promise<Record<string, unknown>[]>;

/** Los QR viejos vencen solos; el día del examen se le dan 7 días más para subir. */
const GRACIA_ENVIO_SINODAL_MS = 7 * 24 * 60 * 60 * 1000;
const VIGENCIA_QR_DISPOSITIVO_MS = 15 * 60 * 1000;
const VIGENCIA_QR_INSTRUCTOR_MS = 5 * 60 * 1000;
const MAX_SOLICITUDES_POR_DIA = 100;
const VIGENCIA_INVITACION_FAMILIA_MS = 72 * 60 * 60 * 1000;
const DURACION_SESION_CELULAR_S = 60 * 60 * 24 * 180;
/** Sesión con correo y contraseña: 30 días (decisión del 19 dic 2026). */
const DURACION_SESION_CORREO_S = 60 * 60 * 24 * 30;

/**
 * Código de un solo uso para los QR. Antes salía `LINK-` + 10 letras (15 en
 * total) y la app solo acepta de 16 a 200: ningún QR se podía leer.
 */
export function nuevoCodigoQr(): string {
  return randomBytes(32).toString('base64url');
}

function hashCodigo(codigo: string): string {
  return createHash('sha256').update(codigo).digest('hex');
}

/**
 * La base de la nube no siempre corrió todas las migraciones: aquí se dejan
 * listas las tablas y reglas que usan los QR. Todo es idempotente y corre una
 * vez por instancia del Worker.
 */
let esquemaQrListo: Promise<void> | null = null;
async function asegurarEsquemaQr(sql: ConsultaSql): Promise<void> {
  esquemaQrListo ??= (async () => {
    await sql`
      CREATE TABLE IF NOT EXISTS accesos_sinodal (
        hash_codigo TEXT PRIMARY KEY,
        academia_id TEXT NOT NULL,
        convocatoria_id TEXT NOT NULL,
        nombre_sinodal TEXT NOT NULL,
        creado_por TEXT NOT NULL,
        creado_en TIMESTAMPTZ NOT NULL DEFAULT NOW(),
        valido_desde TIMESTAMPTZ NOT NULL,
        expira_en TIMESTAMPTZ NOT NULL,
        dispositivo_id TEXT UNIQUE,
        nombre_dispositivo TEXT,
        usado_en TIMESTAMPTZ,
        revocado_en TIMESTAMPTZ,
        CHECK (expira_en > valido_desde)
      )
    `;
    // La regla original solo dejaba códigos de instructor o de familia: los de
    // dueño y recepción (Enlazar QR) fallaban al guardarse.
    await sql`ALTER TABLE codigos_vinculacion DROP CONSTRAINT IF EXISTS codigos_vinculacion_check`;
    const reglas = await sql`
      SELECT pg_get_constraintdef(oid) AS def FROM pg_constraint
      WHERE conrelid = 'codigos_vinculacion'::regclass AND conname = 'codigos_vinculacion_rol_check'
    `;
    if (!String(reglas[0]?.def ?? '').includes('dueno')) {
      await sql`ALTER TABLE codigos_vinculacion DROP CONSTRAINT IF EXISTS codigos_vinculacion_rol_check`;
      try {
        await sql`
          ALTER TABLE codigos_vinculacion ADD CONSTRAINT codigos_vinculacion_rol_check
          CHECK (rol IN ('dueno', 'recepcion', 'instructor', 'tutor'))
        `;
      } catch (err) {
        // Otra instancia la acaba de crear al mismo tiempo: ya quedó.
        if (!/already exists/i.test(String((err as Error)?.message))) throw err;
      }
    }
  })().catch((err) => {
    esquemaQrListo = null;
    throw err;
  });
  return esquemaQrListo;
}

let esquemaCuentasListo: Promise<void> | null = null;
async function asegurarEsquemaCuentas(sql: ConsultaSql): Promise<void> {
  esquemaCuentasListo ??= (async () => {
    await sql`
      CREATE TABLE IF NOT EXISTS prefijos_aparatos (
        academia_id TEXT NOT NULL,
        prefijo TEXT NOT NULL,
        usuario_id TEXT NOT NULL,
        creado_en_iso TEXT NOT NULL,
        PRIMARY KEY (academia_id, prefijo)
      )
    `;
    // Desde cuándo valen las sesiones de una cuenta: así se saca un aparato perdido.
    await sql`ALTER TABLE usuarios_academia ADD COLUMN IF NOT EXISTS sesiones_desde BIGINT`;
    await sql`ALTER TABLE usuarios_academia ADD COLUMN IF NOT EXISTS recuperacion_hash TEXT`;
  })().catch((err) => {
    esquemaCuentasListo = null;
    throw err;
  });
  return esquemaCuentasListo;
}

let esquemaAparatosListo: Promise<void> | null = null;
async function asegurarEsquemaAparatos(sql: ConsultaSql): Promise<void> {
  esquemaAparatosListo ??= (async () => {
    await sql`
      CREATE TABLE IF NOT EXISTS dispositivos_vinculados (
        id TEXT PRIMARY KEY,
        academia_id TEXT NOT NULL,
        rol TEXT NOT NULL,
        usuario_id TEXT,
        tutor_id TEXT,
        nombre_titular TEXT NOT NULL,
        nombre TEXT NOT NULL,
        vinculado_en TIMESTAMPTZ NOT NULL,
        revocado_en TIMESTAMPTZ
      )
    `;
    // Si la tabla viene de la primera versión, no acepta dueño ni recepción.
    const reglas = await sql`
      SELECT conname, pg_get_constraintdef(oid) AS def FROM pg_constraint
      WHERE conrelid = 'dispositivos_vinculados'::regclass AND contype = 'c'
    `;
    if (reglas.some((r) => !String(r.def).includes('dueno'))) {
      await sql`ALTER TABLE dispositivos_vinculados DROP CONSTRAINT IF EXISTS dispositivos_vinculados_check`;
      await sql`ALTER TABLE dispositivos_vinculados DROP CONSTRAINT IF EXISTS dispositivos_vinculados_rol_check`;
    }
  })().catch((err) => {
    esquemaAparatosListo = null;
    throw err;
  });
  return esquemaAparatosListo;
}

/** Los enlazados antes de que hubiera lista se anotan la primera vez que entran. */
async function anotarAparato(
  sql: ConsultaSql,
  a: {
    id: string;
    academiaId: string;
    rol: string;
    usuarioId: string | null;
    tutorId: string | null;
    titular: string;
    nombre: string;
    vinculadoEnIso: string;
  },
): Promise<void> {
  await sql`
    INSERT INTO dispositivos_vinculados
      (id, academia_id, rol, usuario_id, tutor_id, nombre_titular, nombre, vinculado_en)
    VALUES (${a.id}, ${a.academiaId}, ${a.rol}, ${a.usuarioId}, ${a.tutorId}, ${a.titular}, ${a.nombre}, ${a.vinculadoEnIso})
    ON CONFLICT (id) DO NOTHING
  `;
}

/** Un aparato desvinculado por el dueño ya no entra, aunque su sesión no venza. */
async function aparatoVigente(sql: ConsultaSql, sesion: ClaimsSesionDoyang, conCuenta: boolean): Promise<boolean> {
  const id = sesion.dispositivoId;
  if (!id) return true;
  if (sesion.rol === 'sinodal') {
    const quitado = await sql`
      SELECT 1 FROM accesos_sinodal
      WHERE dispositivo_id = ${id} AND academia_id = ${sesion.academiaId} AND revocado_en IS NOT NULL LIMIT 1
    `;
    return quitado.length === 0;
  }
  await asegurarEsquemaAparatos(sql);
  const filas = await sql`
    SELECT revocado_en FROM dispositivos_vinculados
    WHERE id = ${id} AND academia_id = ${sesion.academiaId} LIMIT 1
  `;
  if (filas[0]) return !filas[0].revocado_en;
  await anotarAparato(sql, {
    id,
    academiaId: sesion.academiaId,
    rol: sesion.rol,
    usuarioId: conCuenta ? sesion.sub : null,
    tutorId: sesion.tutorId ?? null,
    titular: sesion.nombre || 'Sin nombre',
    nombre: 'Aparato enlazado antes',
    vinculadoEnIso: new Date(sesion.iat * 1000).toISOString(),
  });
  return true;
}

/** Una cuenta dada de baja, o con sus sesiones cerradas, deja de entrar. */
async function sesionVigente(sql: ConsultaSql, sesion: ClaimsSesionDoyang): Promise<boolean> {
  const filas = await sql`
    SELECT activo, to_jsonb(u)->>'sesiones_desde' AS desde FROM usuarios_academia u
    WHERE id = ${sesion.sub} AND academia_id = ${sesion.academiaId} LIMIT 1
  `;
  const cuenta = filas[0];
  // Familias, sinodales y códigos de aparato no tienen renglón de cuenta.
  if (cuenta && (cuenta.activo === false || sesion.iat < Number(cuenta.desde ?? 0))) return false;
  return aparatoVigente(sql, sesion, Boolean(cuenta));
}

/** Al cerrar las sesiones de una cuenta, sus aparatos salen también de la lista. */
async function quitarAparatosDeCuenta(
  sql: ConsultaSql,
  academiaId: string,
  usuarioId: string,
  menosEste: string,
): Promise<void> {
  await asegurarEsquemaAparatos(sql);
  await sql`
    UPDATE dispositivos_vinculados SET revocado_en = NOW()
    WHERE academia_id = ${academiaId} AND usuario_id = ${usuarioId} AND id <> ${menosEste} AND revocado_en IS NULL
  `;
  await sql`
    UPDATE codigos_vinculacion SET usado_en = NOW()
    WHERE academia_id = ${academiaId} AND usuario_id = ${usuarioId} AND usado_en IS NULL
  `;
}

const PASSWORD_MINIMO = 12;

async function leerSnapshot(sql: ConsultaSql, academiaId: string): Promise<Record<string, unknown> | null> {
  const rows = await sql`
    SELECT estado_json FROM snapshots_academia WHERE academia_id = ${academiaId} LIMIT 1
  `;
  const estado = rows[0]?.estado_json;
  return estado && typeof estado === 'object' ? (estado as Record<string, unknown>) : null;
}

/** Quita del historial y del estado guardado los datos médicos de una familia. */
async function borrarSaludDeFamilia(sql: ConsultaSql, academiaId: string, tutorId: string): Promise<void> {
  const guardados = await sql`
    SELECT secuencia, entidad_id, usuario_origen, payload_json FROM cambios_para_computadora
    WHERE academia_id = ${academiaId}
      AND payload_json::text ~ 'tipoSangre|tipoSeguro|numeroSeguro|alergias|diagnostico|infoMedica|infoImportante|medicamentos|enfermedades'
  `;
  const cambios = guardados.map((r) => ({
    secuencia: r.secuencia,
    entidadId: String(r.entidad_id),
    usuarioOrigen: String(r.usuario_origen),
    payload: (typeof r.payload_json === 'string' ? JSON.parse(r.payload_json) : (r.payload_json ?? {})) as Record<string, unknown>,
  }));
  for (const { cambio, payload } of limpiarHistorialSalud(cambios, await leerSnapshot(sql, academiaId), tutorId)) {
    await sql`
      UPDATE cambios_para_computadora SET payload_json = ${JSON.stringify(payload)}::jsonb
      WHERE academia_id = ${academiaId} AND secuencia = ${cambio.secuencia}
    `;
  }
  // Otro aparato puede subir su estado a la vez: solo se escribe si no cambió.
  for (let intento = 0; intento < 5; intento++) {
    const rows = await sql`
      SELECT estado_json, actualizado_en::text AS version FROM snapshots_academia
      WHERE academia_id = ${academiaId} LIMIT 1
    `;
    const estado = rows[0]?.estado_json;
    if (!estado || typeof estado !== 'object') return;
    const limpio = limpiarEstadoSalud(estado as Record<string, unknown>, tutorId);
    const escrito = await sql`
      UPDATE snapshots_academia SET estado_json = ${JSON.stringify(limpio)}::jsonb, actualizado_en = NOW()
      WHERE academia_id = ${academiaId} AND actualizado_en::text = ${rows[0].version}
      RETURNING academia_id
    `;
    if (escrito.length > 0) return;
  }
  throw new Error('No se pudieron borrar los datos médicos. Vuelve a intentar.');
}

/** Vista del sinodal con lo que la computadora todavía no aplica. */
async function vistaSinodalAlDia(
  sql: ConsultaSql,
  estado: Record<string, unknown>,
  sesion: { academiaId: string; convocatoriaId?: string; sub: string },
): Promise<Record<string, unknown>> {
  const aplicadosHasta = Number(estado.ultimaSecuenciaCambiosRemotos ?? 0);
  const desde = Number.isSafeInteger(aplicadosHasta) && aplicadosHasta >= 0 ? aplicadosHasta : 0;
  const rows = await sql`
    SELECT tipo_operacion, entidad_id, payload_json, creado_en_iso
    FROM cambios_para_computadora
    WHERE academia_id = ${sesion.academiaId} AND secuencia > ${desde}
      AND rol_origen NOT IN ('dueno', 'recepcion')
    ORDER BY secuencia ASC
    LIMIT 5000
  `;
  const cambios = rows.map((r) => ({
    tipoOperacion: String(r.tipo_operacion),
    entidadId: String(r.entidad_id),
    creadoEnIso: String(r.creado_en_iso),
    payload: (typeof r.payload_json === 'string'
      ? JSON.parse(r.payload_json)
      : (r.payload_json ?? {})) as Record<string, unknown>,
  }));
  return ponerCambiosRecientes(vistaSinodal(estado, sesion.convocatoriaId, sesion.sub), cambios);
}

/** Neon regresa las fechas como texto (`2026-12-20 07:59:59+00`); pg como Date. */
function aIso(valor: unknown): string {
  if (valor instanceof Date) return valor.toISOString();
  const texto = String(valor ?? '').trim().replace(' ', 'T').replace(/([+-]\d{2})$/, '$1:00');
  return new Date(texto).toISOString();
}

function sqlDeNeon(env: Env): ConsultaSql {
  return neon((env.DATABASE_URL || '').replace(/^\uFEFF/, '').trim()) as ConsultaSql;
}

/** El Worker con la base que se le dé (Neon en la nube, Postgres en las pruebas). */
export function crearWorker(fabricaSql: (env: Env) => ConsultaSql = sqlDeNeon) {
  return {
  async fetch(request: Request, env: Env): Promise<Response> {
    const origin = request.headers.get('Origin');
    if (request.method === 'OPTIONS') {
      return new Response(null, { status: 204, headers: corsHeaders(env, origin) });
    }

    const url = new URL(request.url);
    const ruta = url.pathname;
    const sql = fabricaSql(env);

    try {
      if (request.method === 'GET' && ruta === '/health') {
        await sql`SELECT 1`;
        return json({ ok: true, motor: 'neon-cloudflare-worker' }, 200, env, origin);
      }

      if (request.method === 'POST' && ruta === '/api/v1/auth/login') {
        const body = (await request.json()) as Record<string, unknown>;
        const correo = String(body.correo ?? '').trim().toLowerCase();
        const password = String(body.password ?? '');
        const filas = await sql`
          SELECT id, academia_id, nombre, correo, rol, password_hash, tutor_id_opcional, activo
          FROM usuarios_academia
          WHERE lower(correo) = ${correo} AND activo = true
          LIMIT 1
        `;
        const u = filas[0] as Record<string, unknown> | undefined;
        if (!u || !verificarPasswordScrypt(password, String(u.password_hash))) {
          return json({ error: 'Correo o contraseña incorrectos.' }, 401, env, origin);
        }
        const token = firmarJwtDoyang(
          {
            sub: String(u.id),
            academiaId: String(u.academia_id),
            rol: String(u.rol) as 'dueno' | 'recepcion' | 'instructor' | 'tutor',
            nombre: String(u.nombre),
            tutorId: u.tutor_id_opcional ? String(u.tutor_id_opcional) : undefined,
          },
          env.JWT_SECRET,
          DURACION_SESION_CORREO_S,
        );
        return json(
          {
            token,
            usuario: {
              id: u.id,
              academiaId: u.academia_id,
              nombre: u.nombre,
              correo: u.correo,
              rol: u.rol,
              tutorIdOpcional: u.tutor_id_opcional ?? null,
            },
          },
          200,
          env,
          origin,
        );
      }

      // El dueño olvidó su contraseña y tiene el código que guardó antes.
      if (request.method === 'POST' && ruta === '/api/v1/auth/recuperar') {
        const body = (await request.json()) as Record<string, unknown>;
        const correo = String(body.correo ?? '').trim().toLowerCase();
        const nueva = typeof body.nueva === 'string' ? body.nueva : '';
        const huella = huellaCodigoRecuperacion(String(body.codigo ?? '').slice(0, 100));
        if (nueva.length < PASSWORD_MINIMO) {
          return json({ error: `La contraseña debe tener al menos ${PASSWORD_MINIMO} caracteres.` }, 400, env, origin);
        }
        const mal = { error: 'El correo o el código no coinciden, o el código ya se usó.' };
        if (!correo || !huella) return json(mal, 400, env, origin);
        await asegurarEsquemaCuentas(sql);
        const cuentas = await sql`
          SELECT id, academia_id FROM usuarios_academia
          WHERE lower(correo) = ${correo} AND activo = true AND rol = 'dueno' AND recuperacion_hash = ${huella} LIMIT 1
        `;
        if (!cuentas[0]) return json(mal, 400, env, origin);
        // La huella va otra vez en la condición: el código sirve una sola vez.
        const cambiadas = await sql`
          UPDATE usuarios_academia
          SET password_hash = ${hashPasswordScrypt(nueva)}, recuperacion_hash = NULL,
              sesiones_desde = ${Math.floor(Date.now() / 1000)}::bigint
          WHERE id = ${cuentas[0].id} AND recuperacion_hash = ${huella}
          RETURNING id
        `;
        if (!cambiadas[0]) return json(mal, 400, env, origin);
        await quitarAparatosDeCuenta(sql, String(cuentas[0].academia_id), String(cuentas[0].id), '');
        return json({ ok: true }, 200, env, origin);
      }

      // OTP WhatsApp para Mi Doyang Familia y Mini Web App iPhone
      // Nadie manda los códigos por WhatsApp todavía. Antes esta ruta regresaba el
      // código a quien lo pidiera: bastaba saber un teléfono para entrar.
      if (request.method === 'POST' && ruta.startsWith('/api/v1/familia/otp/')) {
        return json(
          { error: 'Pide en recepción el QR o enlace de tu familia para entrar.' },
          410,
          env,
          origin,
        );
      }

      // Inscripción pública por QR (Mi Doyang Familia / Safari iPhone)
      if (request.method === 'GET' && ruta === '/api/v1/publico/inscripcion') {
        const academiaId = url.searchParams.get('academiaId') || 'academia-1';
        const codigo = (url.searchParams.get('codigo') || '').trim();
        const rows = await sql`SELECT estado_json FROM snapshots_academia WHERE academia_id = ${academiaId} LIMIT 1`;
        const estado = (rows[0]?.estado_json ?? null) as Record<string, unknown> | null;
        if (!estado || !codigo || estado.codigoQrInscripcion !== codigo) {
          return json({ error: 'El código QR de inscripción no es válido o ya fue renovado.' }, 404, env, origin);
        }
        const acad = (estado.academia ?? {}) as Record<string, unknown>;
        return json(
          {
            academia: {
              id: acad.id ?? academiaId,
              nombre: acad.nombre ?? 'Mi Doyang',
              lema: acad.lema ?? '',
              colorPrimarioHex: acad.colorPrimarioHex ?? '#031D38',
              logoBase64Opcional: acad.logoBase64Opcional ?? null,
            },
            grados: Array.isArray(estado.grados) ? estado.grados : [],
            // Solo nombre y horario: quién va en cada grupo no es público.
            grupos: (Array.isArray(estado.gruposAcademia)
              ? (estado.gruposAcademia as Record<string, unknown>[])
              : []
            )
              .filter((g) => g && g.activo !== false)
              .map((g) => ({
                id: g.id,
                nombre: g.nombre,
                diasTexto: g.diasTexto,
                horaInicio: g.horaInicio,
                horaFin: g.horaFin,
              })),
          },
          200,
          env,
          origin,
        );
      }

      if (request.method === 'POST' && ruta === '/api/v1/publico/inscripcion') {
        const body = (await request.json()) as Record<string, unknown>;
        const academiaId = String(body.academiaId ?? 'academia-1').trim() || 'academia-1';
        const codigo = String(body.codigo ?? '').trim();
        const rows = await sql`SELECT estado_json FROM snapshots_academia WHERE academia_id = ${academiaId} LIMIT 1`;
        const estado = (rows[0]?.estado_json ?? null) as Record<string, unknown> | null;
        if (!estado || !codigo || estado.codigoQrInscripcion !== codigo) {
          return json({ error: 'El código QR de inscripción no es válido o ya fue renovado.' }, 403, env, origin);
        }
        const whatsapp = String(body.whatsappTutor ?? '').replace(/\D/g, '');
        const nombreTutor = String(body.nombreTutor ?? '').trim();
        const nombresAlumno = String(body.nombresAlumno ?? '').trim();
        const apellidosAlumno = String(body.apellidosAlumno ?? '').trim();
        if (!nombreTutor || !nombresAlumno || !apellidosAlumno || whatsapp.length !== 10) {
          return json({ error: 'Faltan datos obligatorios o el WhatsApp no tiene 10 dígitos.' }, 400, env, origin);
        }
        if (body.aceptoAviso !== true || body.declaracionPatriaPotestad !== true) {
          return json({ error: 'Falta la autorización del papá, mamá o tutor.' }, 400, env, origin);
        }
        const recientes = await sql`
          SELECT COUNT(*) AS n FROM cambios_para_computadora
          WHERE academia_id = ${academiaId} AND rol_origen = 'publico'
            AND recibido_en > NOW() - INTERVAL '1 day'
        `;
        if (Number(recientes[0]?.n ?? 0) >= MAX_SOLICITUDES_POR_DIA) {
          return json({ error: 'Hoy ya llegaron muchas solicitudes. Avisa en recepción.' }, 429, env, origin);
        }
        const corto = (v: unknown, max = 200) =>
          typeof v === 'string' && v.trim() ? v.trim().slice(0, max) : null;
        // Los datos de salud solo se guardan con el permiso expreso del tutor.
        const conSalud = body.consentimientoSalud === true;
        const contacto = [corto(body.contactoEmergenciaNombreOpcional), corto(body.contactoEmergenciaTelefonoOpcional, 20)]
          .filter(Boolean)
          .join(' ');
        const importante = [
          corto(body.infoMedicaImportanteOpcional),
          corto(body.medicamentosOpcional) && `Medicamentos: ${corto(body.medicamentosOpcional)}`,
          contacto && `Emergencia: ${contacto}`,
        ]
          .filter(Boolean)
          .join('. ');
        const solicitud = {
          id: `sol-${crypto.randomUUID()}`,
          nombreTutor: corto(nombreTutor),
          whatsappTutor: whatsapp,
          correoTutor: corto(body.correoTutorOpcional) ?? '',
          parentesco: corto(body.parentesco, 40) ?? 'Tutor legal',
          nombre: corto(nombresAlumno),
          apellidos: corto(apellidosAlumno),
          fechaNacimientoIso: corto(body.fechaNacimientoIso, 10),
          rama: body.rama === 'femenil' ? 'femenil' : 'varonil',
          gradoIdOpcional: corto(body.gradoActualId),
          grupoIdOpcional: corto(body.grupoIdOpcional),
          declaracionPatriaPotestad: true,
          aceptoAviso: true,
          consentimientoSalud: conSalud,
          ...(conSalud
            ? {
                alergiasOpcional: corto(body.alergiasCuidadosOpcional, 500),
                diagnosticoOpcional: corto(body.enfermedadesLesionesOpcional, 500),
                infoImportanteOpcional: importante.slice(0, 500) || null,
              }
            : {}),
        };
        if (!/^\d{4}-\d{2}-\d{2}$/.test(solicitud.fechaNacimientoIso ?? '')) {
          return json({ error: 'Escribe la fecha de nacimiento del alumno.' }, 400, env, origin);
        }
        // Va por la misma fila que los demás cambios: antes se escribía sobre el
        // estado de la academia y la siguiente sincronización la borraba.
        await sql`
          INSERT INTO cambios_para_computadora
            (academia_id, evento_id, tipo_operacion, entidad_id, payload_json, rol_origen, usuario_origen, creado_en_iso)
          VALUES
            (${academiaId}, ${`publico-${solicitud.id}`}, 'SOLICITAR_INSCRIPCION', ${solicitud.id},
             ${JSON.stringify(solicitud)}::jsonb, 'publico', 'qr-inscripcion', ${new Date().toISOString()})
        `;
        return json({ ok: true, solicitudId: solicitud.id }, 201, env, origin);
      }

      if (request.method === 'POST' && ruta === '/api/v1/dispositivos/vincular') {
        const body = (await request.json()) as Record<string, unknown>;
        const codigo = String(body.codigo ?? '').trim();
        if (!codigo || codigo.length > 200) {
          return json({ error: 'Código de vinculación inválido.' }, 400, env, origin);
        }
        await asegurarEsquemaQr(sql);
        const nombreDispositivo =
          typeof body.nombreDispositivo === 'string' && body.nombreDispositivo.trim()
            ? body.nombreDispositivo.trim().slice(0, 80)
            : 'Dispositivo Mi Doyang';
        // La pantalla del sinodal solo espera su QR: así no gasta el de otra persona.
        const soloSinodal = body.rolEsperado === 'sinodal';
        // Si se corta la señal y la tablet repite con la misma clave, recibe la misma sesión.
        const claveCanje = typeof body.claveCanje === 'string' ? body.claveCanje : '';
        const dispId =
          soloSinodal && claveCanje.length >= 32 && claveCanje.length <= 200
            ? `disp-${hashCodigo(`${codigo}|${claveCanje}`).slice(0, 32)}`
            : `disp-${randomBytes(16).toString('hex')}`;
        const hash = hashCodigo(codigo);

        if (!soloSinodal) {
          const rows = await sql`
            UPDATE codigos_vinculacion SET usado_en = NOW()
            WHERE hash_codigo = ${hash} AND usado_en IS NULL AND expira_en > NOW()
            RETURNING academia_id, rol, nombre_titular, usuario_id, tutor_id
          `;
          const reg = rows[0];
          if (reg) {
            const rol = String(reg.rol) as 'dueno' | 'recepcion' | 'instructor' | 'tutor';
            const tutorId = reg.tutor_id ? String(reg.tutor_id) : undefined;
            const nombre = String(reg.nombre_titular ?? 'Dispositivo');
            await asegurarEsquemaAparatos(sql);
            await anotarAparato(sql, {
              id: dispId,
              academiaId: String(reg.academia_id),
              rol,
              usuarioId: reg.usuario_id ? String(reg.usuario_id) : null,
              tutorId: tutorId ?? null,
              titular: nombre,
              nombre: nombreDispositivo,
              vinculadoEnIso: new Date().toISOString(),
            });
            const token = firmarJwtDoyang(
              {
                sub: rol === 'tutor' && tutorId ? `tutor:${tutorId}` : String(reg.usuario_id ?? dispId),
                academiaId: String(reg.academia_id),
                rol,
                nombre,
                tutorId,
                dispositivoId: dispId,
              },
              env.JWT_SECRET,
              DURACION_SESION_CELULAR_S,
            );
            return json(
              {
                token,
                dispositivoId: dispId,
                usuario: {
                  academiaId: reg.academia_id,
                  nombre,
                  rol,
                  tutorIdOpcional: tutorId ?? null,
                },
              },
              200,
              env,
              origin,
            );
          }
        }

        // ¿Es el QR del sinodal para el día del examen?
        const accesos = await sql`
          UPDATE accesos_sinodal
          SET usado_en = NOW(), dispositivo_id = ${dispId}, nombre_dispositivo = ${soloSinodal ? nombreDispositivo : 'Tablet del sinodal'}
          WHERE hash_codigo = ${hash} AND revocado_en IS NULL
            AND (usado_en IS NULL OR dispositivo_id = ${dispId})
            AND valido_desde <= NOW() AND expira_en > NOW()
          RETURNING academia_id, convocatoria_id, nombre_sinodal, expira_en
        `;
        const acceso = accesos[0];
        if (acceso) {
          const academiaId = String(acceso.academia_id);
          const convocatoriaId = String(acceso.convocatoria_id);
          const expiraEnIso = aIso(acceso.expira_en);
          const estado = await leerSnapshot(sql, academiaId);
          // Si movieron el examen a otro día, el QR del día anterior ya no vale.
          const fechaActual = buscarConvocatoria(estado, convocatoriaId)?.fechaIso;
          if (ventanaDiaExamen(String(fechaActual ?? ''))?.expiraEnIso === expiraEnIso) {
            const segundos = Math.max(
              60,
              Math.floor((Date.parse(expiraEnIso) + GRACIA_ENVIO_SINODAL_MS - Date.now()) / 1000),
            );
            const sub = `sinodal:${dispId}`;
            const nombre = String(acceso.nombre_sinodal);
            const token = firmarJwtDoyang(
              { sub, academiaId, rol: 'sinodal', nombre, dispositivoId: dispId, convocatoriaId },
              env.JWT_SECRET,
              segundos,
            );
            return json(
              {
                token,
                dispositivoId: dispId,
                usuario: {
                  academiaId,
                  nombre,
                  rol: 'sinodal',
                  convocatoriaIdOpcional: convocatoriaId,
                  tutorIdOpcional: null,
                },
                expiraEnIso,
                snapshot: estado
                  ? await vistaSinodalAlDia(sql, estado, { academiaId, convocatoriaId, sub })
                  : null,
              },
              200,
              env,
              origin,
            );
          }
        }
        return json(
          {
            error: soloSinodal
              ? 'Este QR no es de sinodal, ya se usó, no es de hoy o cambió la fecha del examen. Pide uno nuevo en recepción.'
              : 'El código no existe, ya se usó o ya venció. Pide uno nuevo en la academia.',
          },
          400,
          env,
          origin,
        );
      }

      // Rutas autenticadas
      const auth = request.headers.get('Authorization') || '';
      const token = auth.startsWith('Bearer ') ? auth.slice(7).trim() : '';
      const sesion = token ? verificarJwtDoyang(token, env.JWT_SECRET) : null;
      if (!sesion) {
        return json({ error: 'No autorizado.' }, 401, env, origin);
      }
      if (!(await sesionVigente(sql, sesion))) {
        return json({ error: 'No autorizado.' }, 401, env, origin);
      }

      // Aparatos que entraron con QR: el dueño puede sacar uno solo.
      const matchAparato = /^\/api\/v1\/dispositivos(?:\/([^/]+)\/desvincular)?$/.exec(ruta);
      if (matchAparato && request.method === (matchAparato[1] ? 'POST' : 'GET')) {
        if (sesion.rol !== 'dueno') {
          return json({ error: 'Solo el dueño maneja los aparatos.' }, 403, env, origin);
        }
        await asegurarEsquemaAparatos(sql);
        if (!matchAparato[1]) {
          const filas = await sql`
            SELECT id, rol, usuario_id, tutor_id, nombre_titular, nombre, vinculado_en, revocado_en IS NOT NULL AS revocado
            FROM dispositivos_vinculados WHERE academia_id = ${sesion.academiaId}
          `;
          const sinodales = await sql`
            SELECT dispositivo_id AS id, 'sinodal' AS rol, nombre_sinodal AS nombre_titular, nombre_dispositivo AS nombre,
                   usado_en AS vinculado_en, (revocado_en IS NOT NULL OR expira_en <= NOW()) AS revocado
            FROM accesos_sinodal WHERE academia_id = ${sesion.academiaId} AND dispositivo_id IS NOT NULL
          `;
          const dispositivos = [...filas, ...sinodales]
            .map((f) => ({
              id: String(f.id),
              rol: String(f.rol),
              usuarioId: f.usuario_id ?? null,
              tutorId: f.tutor_id ?? null,
              titular: String(f.nombre_titular ?? ''),
              nombre: String(f.nombre ?? ''),
              vinculadoEnIso: aIso(f.vinculado_en),
              revocado: f.revocado === true,
              esEste: f.id === sesion.dispositivoId,
            }))
            .sort((a, b) => b.vinculadoEnIso.localeCompare(a.vinculadoEnIso));
          return json({ dispositivos }, 200, env, origin);
        }
        const aparatoId = decodeURIComponent(matchAparato[1]);
        if (aparatoId === sesion.dispositivoId) {
          return json({ error: 'Es el aparato que estás usando.' }, 400, env, origin);
        }
        const quitados = await sql`
          UPDATE dispositivos_vinculados SET revocado_en = NOW()
          WHERE id = ${aparatoId} AND academia_id = ${sesion.academiaId} AND revocado_en IS NULL
          RETURNING usuario_id
        `;
        if (quitados[0]?.usuario_id) {
          // Un QR recién hecho en el aparato perdido tampoco debe servir.
          await sql`
            UPDATE codigos_vinculacion SET usado_en = NOW()
            WHERE academia_id = ${sesion.academiaId} AND creado_por = ${quitados[0].usuario_id}
              AND rol <> 'tutor' AND usado_en IS NULL
          `;
        }
        if (!quitados[0]) {
          const sinodal = await sql`
            UPDATE accesos_sinodal SET revocado_en = NOW()
            WHERE dispositivo_id = ${aparatoId} AND academia_id = ${sesion.academiaId} AND revocado_en IS NULL
            RETURNING dispositivo_id
          `;
          if (!sinodal[0]) return json({ error: 'Ese aparato ya no está enlazado.' }, 404, env, origin);
        }
        return json({ ok: true, dispositivoId: aparatoId }, 200, env, origin);
      }

      // El dueño cambia su contraseña o saca su código, con la actual en la mano.
      const matchPropia = /^\/api\/v1\/cuentas\/propia\/(password|recuperacion)$/.exec(ruta);
      if (request.method === 'POST' && matchPropia) {
        if (sesion.rol !== 'dueno') {
          return json({ error: 'Pídele al dueño que cambie tu contraseña.' }, 403, env, origin);
        }
        await asegurarEsquemaCuentas(sql);
        const body = (await request.json()) as Record<string, unknown>;
        const nueva = typeof body.nueva === 'string' ? body.nueva : '';
        const filas = await sql`
          SELECT password_hash FROM usuarios_academia
          WHERE id = ${sesion.sub} AND academia_id = ${sesion.academiaId} AND rol = 'dueno' LIMIT 1
        `;
        if (!filas[0] || !verificarPasswordScrypt(String(body.actual ?? ''), String(filas[0].password_hash))) {
          return json({ error: 'La contraseña actual no es correcta.' }, 400, env, origin);
        }
        if (matchPropia[1] === 'recuperacion') {
          const codigo = nuevoCodigoRecuperacion();
          await sql`
            UPDATE usuarios_academia SET recuperacion_hash = ${huellaCodigoRecuperacion(codigo)}
            WHERE id = ${sesion.sub} AND academia_id = ${sesion.academiaId}
          `;
          return json({ codigo }, 200, env, origin);
        }
        if (nueva.length < PASSWORD_MINIMO) {
          return json({ error: `La contraseña debe tener al menos ${PASSWORD_MINIMO} caracteres.` }, 400, env, origin);
        }
        const desde = Math.floor(Date.now() / 1000) + 1;
        await sql`
          UPDATE usuarios_academia SET password_hash = ${hashPasswordScrypt(nueva)}, sesiones_desde = ${desde}::bigint
          WHERE id = ${sesion.sub} AND academia_id = ${sesion.academiaId}
        `;
        await quitarAparatosDeCuenta(sql, sesion.academiaId, sesion.sub, sesion.dispositivoId ?? '');
        const { iat: _iat, exp: _exp, ...claims } = sesion;
        return json({ token: firmarJwtDoyang(claims, env.JWT_SECRET, DURACION_SESION_CORREO_S, desde) }, 200, env, origin);
      }

      // Cuentas de recepción e instructor: solo las maneja el dueño.
      const matchCuenta = /^\/api\/v1\/cuentas(?:\/([^/]+))?$/.exec(ruta);
      if (matchCuenta) {
        if (sesion.rol !== 'dueno') {
          return json({ error: 'Solo el dueño maneja las cuentas.' }, 403, env, origin);
        }
        await asegurarEsquemaCuentas(sql);
        const cuentaId = matchCuenta[1] ? decodeURIComponent(matchCuenta[1]) : '';
        if (request.method === 'GET' && !cuentaId) {
          const cuentas = await sql`
            SELECT id, nombre, correo, rol, activo FROM usuarios_academia
            WHERE academia_id = ${sesion.academiaId} AND rol IN ('dueno', 'recepcion', 'instructor')
            ORDER BY activo DESC, rol, nombre
          `;
          const propia = await sql`
            SELECT recuperacion_hash IS NOT NULL AS lista FROM usuarios_academia
            WHERE id = ${sesion.sub} AND academia_id = ${sesion.academiaId} LIMIT 1
          `;
          return json(
            {
              cuentas: cuentas.map((c) =>
                c.id === sesion.sub ? { ...c, propia: true, conRecuperacion: propia[0]?.lista === true } : c,
              ),
            },
            200,
            env,
            origin,
          );
        }
        const body = request.method === 'GET' ? {} : ((await request.json()) as Record<string, unknown>);
        const password = typeof body.password === 'string' ? body.password : '';
        if (body.password !== undefined && password.length < PASSWORD_MINIMO) {
          return json({ error: `La contraseña debe tener al menos ${PASSWORD_MINIMO} caracteres.` }, 400, env, origin);
        }
        if (request.method === 'POST' && !cuentaId) {
          const nombre = String(body.nombre ?? '').trim().slice(0, 120);
          const correo = String(body.correo ?? '').trim().toLowerCase();
          const rol = String(body.rol ?? '');
          if (!nombre || !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(correo) || correo.length > 200) {
            return json({ error: 'Escribe el nombre y un correo válido.' }, 400, env, origin);
          }
          if (rol !== 'recepcion' && rol !== 'instructor') {
            return json({ error: 'La cuenta puede ser de recepción o de instructor.' }, 400, env, origin);
          }
          if (!password) return json({ error: 'Falta la contraseña.' }, 400, env, origin);
          const repetido = await sql`SELECT 1 FROM usuarios_academia WHERE lower(correo) = ${correo} LIMIT 1`;
          if (repetido.length > 0) return json({ error: 'Ese correo ya tiene una cuenta.' }, 409, env, origin);
          const id = `usr-${randomBytes(12).toString('hex')}`;
          await sql`
            INSERT INTO usuarios_academia (id, academia_id, correo, nombre, rol, password_hash, activo)
            VALUES (${id}, ${sesion.academiaId}, ${correo}, ${nombre}, ${rol}, ${hashPasswordScrypt(password)}, true)
          `;
          return json({ cuenta: { id, nombre, correo, rol, activo: true } }, 200, env, origin);
        }
        if (request.method === 'PATCH' && cuentaId) {
          const filas = await sql`
            SELECT id, nombre, correo, rol, activo FROM usuarios_academia
            WHERE id = ${cuentaId} AND academia_id = ${sesion.academiaId} LIMIT 1
          `;
          const cuenta = filas[0];
          if (!cuenta) return json({ error: 'Esa cuenta no existe.' }, 404, env, origin);
          const esPropia = cuentaId === sesion.sub;
          const soloSesiones = body.password === undefined && body.activo === undefined;
          // La del dueño no se desactiva ni cambia de contraseña desde aquí.
          if (cuenta.rol === 'dueno' && !(esPropia && soloSesiones)) {
            return json({ error: 'La cuenta del dueño no se cambia desde aquí.' }, 403, env, origin);
          }
          if (cuenta.rol !== 'dueno' && cuenta.rol !== 'recepcion' && cuenta.rol !== 'instructor') {
            return json({ error: 'Esa cuenta no existe.' }, 404, env, origin);
          }
          const activo = typeof body.activo === 'boolean' ? body.activo : cuenta.activo !== false;
          const huella = password ? hashPasswordScrypt(password) : null;
          const ahoraS = Math.floor(Date.now() / 1000);
          // Reactivar no saca a nadie; lo demás cierra las sesiones de antes.
          const cierra = body.activo !== true || password !== '';
          await sql`
            UPDATE usuarios_academia
            SET activo = ${activo},
                password_hash = COALESCE(${huella}, password_hash),
                sesiones_desde = CASE WHEN ${cierra}::boolean THEN ${ahoraS + 1}::bigint ELSE sesiones_desde END
            WHERE id = ${cuentaId} AND academia_id = ${sesion.academiaId}
          `;
          if (cierra) {
            await quitarAparatosDeCuenta(sql, sesion.academiaId, cuentaId, (esPropia && sesion.dispositivoId) || '');
          }
          const respuesta: Record<string, unknown> = {
            cuenta: { id: cuentaId, nombre: cuenta.nombre, correo: cuenta.correo, rol: cuenta.rol, activo },
          };
          if (esPropia) {
            // Quien lo pide sigue dentro; todos los demás aparatos salen.
            const { iat: _iat, exp: _exp, ...claims } = sesion;
            respuesta.token = firmarJwtDoyang(claims, env.JWT_SECRET, DURACION_SESION_CORREO_S, ahoraS + 1);
          }
          return json(respuesta, 200, env, origin);
        }
        return json({ error: 'Ruta no encontrada.' }, 404, env, origin);
      }

      if (request.method === 'GET' && ruta === '/api/v1/sync/mi-vista') {
        const rows = await sql`
          SELECT estado_json FROM snapshots_academia WHERE academia_id = ${sesion.academiaId} LIMIT 1
        `;
        const snapshot = (rows[0]?.estado_json ?? {}) as Record<string, unknown>;
        const vista = filtrarSnapshotPorRol(snapshot, sesion as unknown as SesionParaVista);
        return json(vista, 200, env, origin);
      }

      const matchMiVista = /^\/api\/v1\/academias\/([^/]+)\/mi-vista$/.exec(ruta);
      if (request.method === 'GET' && matchMiVista) {
        const academiaId = decodeURIComponent(matchMiVista[1]);
        if (academiaId !== sesion.academiaId) {
          return json({ error: 'Acceso denegado: aislamiento multi-tenant por academia.' }, 403, env, origin);
        }
        const estado = await leerSnapshot(sql, academiaId);
        return json(
          {
            academiaId,
            rol: sesion.rol,
            snapshot: !estado
              ? null
              : sesion.rol === 'sinodal'
                ? await vistaSinodalAlDia(sql, estado, sesion)
                : filtrarSnapshotPorRol(estado, sesion as unknown as SesionParaVista),
          },
          200,
          env,
          origin,
        );
      }

      const matchEstado = /^\/api\/v1\/academias\/([^/]+)\/estado$/.exec(ruta);
      if (request.method === 'GET' && matchEstado) {
        const academiaId = decodeURIComponent(matchEstado[1]);
        if (academiaId !== sesion.academiaId && academiaId !== 'acad-leones-tkd') {
          return json({ error: 'Acceso denegado.' }, 403, env, origin);
        }
        if (sesion.rol !== 'dueno' && sesion.rol !== 'recepcion') {
          return json({ error: 'Solo dueño o recepción pueden leer el estado completo.' }, 403, env, origin);
        }
        const rows = await sql`
          SELECT estado_json FROM snapshots_academia WHERE academia_id = ${sesion.academiaId} LIMIT 1
        `;
        return json({ snapshot: rows[0]?.estado_json ?? null }, 200, env, origin);
      }

      if (request.method === 'GET' && ruta === '/api/v1/sync/cambios') {
        // Trae cobros, sueldos y expedientes de todas las familias.
        if (!esRolAdministrativo(sesion.rol)) {
          return json({ error: 'Acceso denegado: solo la computadora de la academia trae los cambios.' }, 403, env, origin);
        }
        const desde = Number(url.searchParams.get('desde') ?? '0') || 0;
        const rows = await sql`
          SELECT secuencia, evento_id, tipo_operacion, entidad_id, payload_json, rol_origen, usuario_origen, creado_en_iso
          FROM cambios_para_computadora
          WHERE academia_id = ${sesion.academiaId} AND secuencia > ${desde}
          ORDER BY secuencia ASC
          LIMIT 201
        `;
        const hayMas = rows.length > 200;
        const pagina = hayMas ? rows.slice(0, 200) : rows;
        const cambios = pagina.map((r) => ({
          secuencia: Number(r.secuencia),
          id: r.evento_id,
          tipoOperacion: r.tipo_operacion,
          entidadId: r.entidad_id,
          payload: r.payload_json,
          rolOrigen: r.rol_origen,
          usuarioOrigen: r.usuario_origen,
          creadoEnIso: r.creado_en_iso,
        }));
        const ultima = cambios.length > 0 ? cambios[cambios.length - 1].secuencia : desde;
        // Con esto la app sabe si la base se restauró de un respaldo. Sin él lo
        // creía siempre y volvía a bajar todo en cada sincronización.
        const punto = await sql`
          SELECT (SELECT evento_id FROM cambios_para_computadora
                  WHERE academia_id = ${sesion.academiaId} AND secuencia = ${desde}) AS id_en_desde,
                 (SELECT MAX(secuencia) FROM cambios_para_computadora
                  WHERE academia_id = ${sesion.academiaId}) AS actual
        `;
        return json(
          {
            cambios,
            ultimaSecuencia: ultima,
            hayMas,
            identidadServidor: 'neon-cloudflare-worker-v3',
            secuenciaActual: Number(punto[0]?.actual ?? 0),
            idEnDesde: punto[0]?.id_en_desde ?? null,
          },
          200,
          env,
          origin,
        );
      }

      if (request.method === 'POST' && ruta === '/api/v1/aparatos/prefijo') {
        if (!esRolAdministrativo(sesion.rol)) {
          return json({ error: 'Acceso denegado: solo los aparatos de recepción piden prefijo.' }, 403, env, origin);
        }
        const body = (await request.json()) as Record<string, unknown>;
        const sugerido = String(body.sugerido ?? '').trim().toUpperCase();
        if (!PATRON_PREFIJO_APARATO.test(sugerido)) {
          return json({ error: 'El prefijo sugerido debe tener de 2 a 12 letras o números.' }, 400, env, origin);
        }
        await asegurarEsquemaCuentas(sql);
        for (const prefijo of candidatosPrefijo(sugerido)) {
          if (!(body.yaLoUsaba === true && prefijo === sugerido)) {
            const conFolios = await sql`
              SELECT 1 FROM cambios_para_computadora
              WHERE academia_id = ${sesion.academiaId} AND tipo_operacion = 'EMITIR_TICKET_PAGO'
                AND payload_json->>'folio' LIKE ${`${prefijo}-%`}
              LIMIT 1
            `;
            if (conFolios.length > 0) continue;
          }
          // Una sola sentencia: si dos aparatos piden a la vez, solo uno se lo queda.
          const apartado = await sql`
            INSERT INTO prefijos_aparatos (academia_id, prefijo, usuario_id, creado_en_iso)
            VALUES (${sesion.academiaId}, ${prefijo}, ${sesion.sub}, ${new Date().toISOString()})
            ON CONFLICT DO NOTHING
            RETURNING prefijo
          `;
          if (apartado.length > 0) return json({ prefijo, apartado: true }, 200, env, origin);
        }
        return json({ error: 'Ya no hay prefijos libres para más aparatos.' }, 409, env, origin);
      }

      if (request.method === 'POST' && ruta === '/api/v1/dispositivos/codigo') {
        if (sesion.rol !== 'dueno' && sesion.rol !== 'recepcion') {
          return json({ error: 'Acceso denegado: solo dueño y recepción generan QR.' }, 403, env, origin);
        }
        await asegurarEsquemaQr(sql);
        const body = (await request.json()) as Record<string, unknown>;
        const instructorUsuarioId = typeof body.instructorUsuarioId === 'string' ? body.instructorUsuarioId : '';
        const tutorId = typeof body.tutorId === 'string' ? body.tutorId : '';
        const sinodalConvocatoriaId =
          typeof body.sinodalConvocatoriaId === 'string' ? body.sinodalConvocatoriaId.trim() : '';

        // QR del sinodal: solo sirve el día del examen y solo para esa convocatoria.
        if (sinodalConvocatoriaId) {
          if (instructorUsuarioId || tutorId) {
            return json({ error: 'El QR del sinodal es aparte: no lo mezcles con instructor o familia.' }, 400, env, origin);
          }
          const nombreSinodal =
            typeof body.nombreSinodal === 'string' && body.nombreSinodal.trim()
              ? body.nombreSinodal.trim().slice(0, 120)
              : 'Sinodal';
          const estado = await leerSnapshot(sql, sesion.academiaId);
          const convocatoria = buscarConvocatoria(estado, sinodalConvocatoriaId);
          if (!convocatoria || convocatoria.cerrada === true) {
            return json(
              { error: 'Ese examen todavía no está en la nube o ya está cerrado. Sincroniza y vuelve a intentar.' },
              400,
              env,
              origin,
            );
          }
          const ventana = ventanaDiaExamen(String(convocatoria.fechaIso ?? ''));
          if (!ventana || Date.parse(ventana.expiraEnIso) <= Date.now()) {
            return json(
              { error: 'El día de ese examen ya pasó. Cambia la fecha del examen para generar el QR.' },
              400,
              env,
              origin,
            );
          }
          const codigo = nuevoCodigoQr();
          await sql`
            UPDATE accesos_sinodal SET revocado_en = NOW()
            WHERE academia_id = ${sesion.academiaId} AND convocatoria_id = ${sinodalConvocatoriaId}
              AND usado_en IS NULL AND revocado_en IS NULL
          `;
          await sql`
            INSERT INTO accesos_sinodal
              (hash_codigo, academia_id, convocatoria_id, nombre_sinodal, creado_por, valido_desde, expira_en)
            VALUES (${hashCodigo(codigo)}, ${sesion.academiaId}, ${sinodalConvocatoriaId}, ${nombreSinodal},
                    ${sesion.sub}, ${ventana.validoDesdeIso}, ${ventana.expiraEnIso})
          `;
          return json(
            {
              codigo,
              rol: 'sinodal',
              validoDesdeIso: ventana.validoDesdeIso,
              expiraEnIso: ventana.expiraEnIso,
              titular: { nombre: nombreSinodal, convocatoriaId: sinodalConvocatoriaId },
              direcciones: [],
            },
            200,
            env,
            origin,
          );
        }

        let titular: { rol: string; usuarioId: string | null; tutorId: string | null; nombre: string } | null = null;
        let vigenciaMs = VIGENCIA_QR_DISPOSITIVO_MS;
        if (instructorUsuarioId && !tutorId) {
          const filas = await sql`
            SELECT id, nombre FROM usuarios_academia
            WHERE id = ${instructorUsuarioId} AND academia_id = ${sesion.academiaId}
              AND rol = 'instructor' AND activo = true
            LIMIT 1
          `;
          if (filas[0]) {
            titular = { rol: 'instructor', usuarioId: String(filas[0].id), tutorId: null, nombre: String(filas[0].nombre) };
            vigenciaMs = VIGENCIA_QR_INSTRUCTOR_MS;
          }
        } else if (tutorId && !instructorUsuarioId) {
          const estado = await leerSnapshot(sql, sesion.academiaId);
          const tutores = Array.isArray(estado?.tutores) ? (estado.tutores as Record<string, unknown>[]) : [];
          const tutor = tutores.find((t) => t && t.id === tutorId);
          if (tutor) {
            titular = {
              rol: 'tutor',
              usuarioId: null,
              tutorId,
              nombre: typeof tutor.nombreCompleto === 'string' ? tutor.nombreCompleto : 'Familia',
            };
            vigenciaMs = VIGENCIA_INVITACION_FAMILIA_MS;
          }
        } else if (!instructorUsuarioId && !tutorId) {
          // Enlazar otro aparato con la misma cuenta: el dueño puede dar dueño;
          // recepción solo da recepción.
          const pedido = String(body.rolDestino ?? body.rol ?? 'recepcion');
          const rol = sesion.rol === 'dueno' && pedido === 'dueno' ? 'dueno' : 'recepcion';
          titular = { rol, usuarioId: sesion.sub, tutorId: null, nombre: sesion.nombre || 'Dispositivo' };
        }
        if (!titular) {
          return json({ error: 'Indica un instructor activo o una familia registrada de esta academia.' }, 400, env, origin);
        }
        const codigo = nuevoCodigoQr();
        const expiraEnIso = new Date(Date.now() + vigenciaMs).toISOString();
        await sql`
          INSERT INTO codigos_vinculacion
            (hash_codigo, academia_id, rol, usuario_id, tutor_id, nombre_titular, creado_por, expira_en)
          VALUES (${hashCodigo(codigo)}, ${sesion.academiaId}, ${titular.rol}, ${titular.usuarioId},
                  ${titular.tutorId}, ${titular.nombre}, ${sesion.sub}, ${expiraEnIso})
        `;
        return json(
          {
            ok: true,
            codigo,
            expiraEnIso,
            rol: titular.rol,
            titular: { nombre: titular.nombre, usuarioId: titular.usuarioId, tutorId: titular.tutorId },
          },
          200,
          env,
          origin,
        );
      }

      if (request.method === 'POST' && ruta === '/api/v1/sync/outbox') {
        const body = (await request.json()) as Record<string, unknown>;
        if (body.snapshot !== undefined && sesion.rol !== 'dueno' && sesion.rol !== 'recepcion') {
          return json({ error: 'Solo dueño o recepción pueden subir estado completo.' }, 403, env, origin);
        }
        let eventos = Array.isArray(body.eventos) ? (body.eventos as Record<string, unknown>[]) : [];
        const aceptados: string[] = [];
        const rechazados: Array<{ id: string; codigo: string; motivo: string }> = [];
        if (sesion.rol === 'sinodal') {
          // El sinodal solo califica y firma su examen; quién firma lo dice su sesión.
          const estado = await leerSnapshot(sql, sesion.academiaId);
          const validos: Array<{ tipoOperacion: string; entidadId: string; payload: Record<string, unknown>; [k: string]: unknown }> = [];
          for (const ev of eventos) {
            if (!ev || typeof ev !== 'object') continue;
            const normal = {
              ...ev,
              tipoOperacion: String(ev.tipoOperacion ?? ''),
              entidadId: String(ev.entidadId ?? ''),
              payload: (ev.payload && typeof ev.payload === 'object' ? ev.payload : {}) as Record<string, unknown>,
            };
            try {
              validarEventosSinodal([normal], sesion.convocatoriaId, estado);
              validos.push(normal);
            } catch (err) {
              const motivo = err instanceof Error ? err.message.replace(/^[A-Z_]+: /, '') : 'No se aceptó.';
              rechazados.push({ id: String(ev.id ?? ''), codigo: 'PERMISO_DENEGADO', motivo });
            }
          }
          eventos = sellarFirmasSinodal(validos, sesion) as Record<string, unknown>[];
        }
        for (const ev of eventos) {
          if (!ev || typeof ev !== 'object') continue;
          const evId = String(ev.id ?? '').trim();
          const tipo = String(ev.tipoOperacion ?? '').trim();
          const entidadId = String(ev.entidadId ?? '').trim();
          const payload = ev.payload ?? {};
          const creadoEnIso = String(ev.creadoEnIso ?? new Date().toISOString());
          if (!evId || !tipo) {
            if (evId) rechazados.push({ id: evId, codigo: 'DATOS_INVALIDOS', motivo: 'Evento inválido.' });
            continue;
          }
          try {
            validarPermisoRolOperacion(sesion.rol, tipo);
          } catch {
            rechazados.push({
              id: evId,
              codigo: 'PERMISO_DENEGADO',
              motivo: 'tu cuenta no tiene permiso para ese cambio',
            });
            continue;
          }
          if (tipo === REVOCAR_SALUD && !puedeRevocarSalud(sesion, entidadId)) {
            rechazados.push({
              id: evId,
              codigo: 'PERMISO_DENEGADO',
              motivo: 'solo la propia familia retira su permiso',
            });
            continue;
          }
          // Dos aparatos con el mismo prefijo pudieron mandar el mismo id para
          // cambios distintos: el segundo se guarda aparte, no se pierde.
          const huella = hashCodigo(`${tipo}|${entidadId}|${creadoEnIso}|${sesion.sub}`).slice(0, 12);
          const idAparte = `${evId}~${huella}`;
          const existentes = await sql`
            SELECT evento_id, tipo_operacion, entidad_id, creado_en_iso FROM cambios_para_computadora
            WHERE academia_id = ${sesion.academiaId} AND evento_id IN (${evId}, ${idAparte})
          `;
          const yaGuardado = existentes.some(
            (e) =>
              e.evento_id === idAparte ||
              (e.tipo_operacion === tipo && e.entidad_id === entidadId && e.creado_en_iso === creadoEnIso),
          );
          const idGuardado = existentes.length > 0 ? idAparte : evId;
          if (!yaGuardado) {
            // Antes de guardar el aviso: si algo falla, el reenvío lo repite.
            if (tipo === REVOCAR_SALUD) await borrarSaludDeFamilia(sql, sesion.academiaId, entidadId);
            await sql`
              INSERT INTO cambios_para_computadora
                (academia_id, evento_id, tipo_operacion, entidad_id, payload_json, rol_origen, usuario_origen, creado_en_iso)
              VALUES
                (${sesion.academiaId}, ${idGuardado}, ${tipo}, ${entidadId}, ${JSON.stringify(payload)}::jsonb, ${sesion.rol}, ${sesion.sub}, ${creadoEnIso})
            `;
          }
          aceptados.push(evId);
        }
        if (body.snapshot && typeof body.snapshot === 'object') {
          const snap = body.snapshot as Record<string, unknown>;
          const alumnosNuevos = Array.isArray(snap.alumnos) ? snap.alumnos.length : 0;
          const gruposNuevos = Array.isArray(snap.gruposAcademia) ? snap.gruposAcademia.length : 0;
          const convNuevas = Array.isArray(snap.convocatoriasExamen) ? snap.convocatoriasExamen.length : 0;
          const vieneVacio = alumnosNuevos === 0 && gruposNuevos === 0 && convNuevas === 0;
          let bloquearPorVacio = false;
          if (vieneVacio) {
            const actual = await sql`
              SELECT estado_json FROM snapshots_academia WHERE academia_id = ${sesion.academiaId} LIMIT 1
            `;
            const prev = (actual[0]?.estado_json ?? null) as Record<string, unknown> | null;
            if (prev) {
              const prevAlumnos = Array.isArray(prev.alumnos) ? prev.alumnos.length : 0;
              const prevGrupos = Array.isArray(prev.gruposAcademia) ? prev.gruposAcademia.length : 0;
              if (prevAlumnos > 0 || prevGrupos > 0) {
                bloquearPorVacio = true;
              }
            }
          }
          if (!bloquearPorVacio) {
            await sql`
              INSERT INTO snapshots_academia (academia_id, estado_json, actualizado_en)
              VALUES (${sesion.academiaId}, ${JSON.stringify(body.snapshot)}::jsonb, NOW())
              ON CONFLICT (academia_id) DO UPDATE
              SET estado_json = EXCLUDED.estado_json || jsonb_strip_nulls(
                    jsonb_build_object('codigoQrInscripcion', snapshots_academia.estado_json->'codigoQrInscripcion')
                  ),
                  actualizado_en = NOW()
            `;
          }
        }
        return json({ ok: true, aceptados, rechazados }, 200, env, origin);
      }

      if (request.method === 'POST' && ruta === '/api/v1/familia/qr-inscripcion') {
        if (sesion.rol !== 'dueno' && sesion.rol !== 'recepcion') {
          return json({ error: 'Acceso denegado.' }, 403, env, origin);
        }
        const body = (await request.json().catch(() => ({}))) as Record<string, unknown>;
        const rows = await sql`
          SELECT estado_json->>'codigoQrInscripcion' AS codigo FROM snapshots_academia
          WHERE academia_id = ${sesion.academiaId} LIMIT 1
        `;
        if (!rows[0]) {
          return json({ error: 'Sincroniza primero los datos de la academia.' }, 409, env, origin);
        }
        // Volver a abrir la ventana no cambia el código: el cartel ya impreso sirve.
        const vigente = rows[0].codigo;
        if (vigente && body.renovar !== true) {
          return json({ ok: true, codigo: vigente, academiaId: sesion.academiaId }, 200, env, origin);
        }
        const nuevoCodigo = `INS-${crypto.randomUUID().replace(/-/g, '').slice(0, 12).toUpperCase()}`;
        await sql`
          UPDATE snapshots_academia
          SET estado_json = estado_json || jsonb_build_object('codigoQrInscripcion', ${nuevoCodigo}::text)
          WHERE academia_id = ${sesion.academiaId}
        `;
        return json({ ok: true, codigo: nuevoCodigo, academiaId: sesion.academiaId }, 200, env, origin);
      }

      return json({ error: 'Ruta no encontrada.' }, 404, env, origin);
    } catch (err) {
      return json(
        { error: err instanceof Error ? err.message : 'Error interno' },
        500,
        env,
        origin,
      );
    }
  },
};
}

export default crearWorker();
