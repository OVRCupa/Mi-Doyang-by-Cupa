import { createHash, randomBytes, randomUUID } from 'node:crypto';
import { createServer, type IncomingMessage, type Server, type ServerResponse } from 'node:http';
import { firmarJwtDoyang, verificarJwtDoyang, type ClaimsSesionDoyang } from './auth.ts';
import type { EventoOutboxSync, RepositorioDoyang, TitularVinculacion } from './persistence.ts';
import { esRolAdministrativo, filtrarSnapshotPorRol } from './vistas_por_rol.ts';
import { buscarConvocatoria, validarEventosSinodal, ventanaDiaExamen } from './examen_sinodal.ts';

export interface OpcionesAppDoyang {
  repo: RepositorioDoyang;
  jwtSecret: string;
  origenPermitidoCors?: string;
}

const LIMITE_BODY_BYTES = 1024 * 1024; // 1 MB máximo por petición
const VIGENCIA_QR_INSTRUCTOR_MS = 5 * 60 * 1000; // el QR en pantalla vence en 5 minutos
const VIGENCIA_INVITACION_FAMILIA_MS = 72 * 60 * 60 * 1000; // el link por WhatsApp vence en 72 horas
const DURACION_SESION_CELULAR_S = 60 * 60 * 24 * 180; // 180 días; se corta al momento al desvincular

function hashCodigoVinculacion(codigo: string): string {
  return createHash('sha256').update(codigo, 'utf8').digest('hex');
}

function responderJson(
  res: ServerResponse,
  status: number,
  cuerpo: unknown,
  origenCors: string,
): void {
  const texto = JSON.stringify(cuerpo);
  res.writeHead(status, {
    'Content-Type': 'application/json; charset=utf-8',
    'X-Content-Type-Options': 'nosniff',
    'Cache-Control': 'no-store',
    'Access-Control-Allow-Origin': origenCors,
    'Access-Control-Allow-Methods': 'GET, POST, OPTIONS',
    'Access-Control-Allow-Headers': 'Content-Type, Authorization',
  });
  res.end(texto);
}

function esObjetoPlano(valor: unknown): valor is Record<string, unknown> {
  return typeof valor === 'object' && valor !== null && !Array.isArray(valor);
}

export function decodificarSegmentoUrlSeguro(valor: string): string {
  try {
    return decodeURIComponent(valor);
  } catch {
    throw new Error('URL_INVALIDA');
  }
}

async function leerJsonBody(req: IncomingMessage): Promise<Record<string, unknown>> {
  const trozos: Buffer[] = [];
  let total = 0;
  for await (const chunk of req) {
    const buf = Buffer.isBuffer(chunk) ? chunk : Buffer.from(chunk);
    total += buf.length;
    if (total > LIMITE_BODY_BYTES) {
      throw new Error('PAYLOAD_DEMASIADO_GRANDE');
    }
    trozos.push(buf);
  }
  if (trozos.length === 0) {
    return {};
  }
  const texto = Buffer.concat(trozos).toString('utf8').trim();
  if (texto.length === 0) {
    return {};
  }
  let parseado: unknown;
  try {
    parseado = JSON.parse(texto);
  } catch {
    throw new Error('JSON_INVALIDO');
  }
  if (!esObjetoPlano(parseado)) {
    throw new Error('JSON_INVALIDO');
  }
  return parseado;
}

function extraerSesion(req: IncomingMessage, secreto: string): ClaimsSesionDoyang | null {
  const header = req.headers.authorization;
  if (!header || !header.startsWith('Bearer ')) {
    return null;
  }
  const token = header.slice('Bearer '.length).trim();
  return verificarJwtDoyang(token, secreto);
}

export function crearServidorHttpDoyang(opciones: OpcionesAppDoyang): Server {
  const { repo, jwtSecret, origenPermitidoCors = '*' } = opciones;

  return createServer(async (req, res) => {
    try {
      if (req.method === 'OPTIONS') {
        res.writeHead(204, {
          'Access-Control-Allow-Origin': origenPermitidoCors,
          'Access-Control-Allow-Methods': 'GET, POST, OPTIONS',
          'Access-Control-Allow-Headers': 'Content-Type, Authorization',
        });
        res.end();
        return;
      }

      let urlObj: URL;
      try {
        urlObj = new URL(req.url ?? '/', 'http://127.0.0.1');
      } catch {
        throw new Error('URL_INVALIDA');
      }
      const ruta = urlObj.pathname;

      // 1. Healthcheck
      if (req.method === 'GET' && ruta === '/api/v1/health') {
        responderJson(
          res,
          200,
          {
            ok: true,
            servicio: 'mi-doyang-api',
            version: '1.0.0',
            motor: repo.motor,
          },
          origenPermitidoCors,
        );
        return;
      }

      // 2. Inicio de sesión JWT (RBAC por academia)
      if (req.method === 'POST' && ruta === '/api/v1/auth/login') {
        const body = await leerJsonBody(req);
        const correo = typeof body.correo === 'string' ? body.correo : '';
        const password = typeof body.password === 'string' ? body.password : '';
        if (!correo || !password) {
          responderJson(
            res,
            400,
            { error: 'Se requieren correo y contraseña.' },
            origenPermitidoCors,
          );
          return;
        }

        const usuario = await repo.autenticarUsuario(correo, password);
        if (!usuario) {
          responderJson(
            res,
            401,
            { error: 'Credenciales inválidas.' },
            origenPermitidoCors,
          );
          return;
        }

        const token = firmarJwtDoyang(
          {
            sub: usuario.id,
            academiaId: usuario.academiaId,
            rol: usuario.rol,
            nombre: usuario.nombre,
            tutorId: usuario.tutorIdOpcional,
          },
          jwtSecret,
        );

        responderJson(
          res,
          200,
          {
            token,
            usuario: {
              id: usuario.id,
              academiaId: usuario.academiaId,
              correo: usuario.correo,
              nombre: usuario.nombre,
              rol: usuario.rol,
              tutorIdOpcional: usuario.tutorIdOpcional ?? null,
            },
          },
          origenPermitidoCors,
        );
        return;
      }

      // 3. Verificación pública de QR de Ticket emitido
      const matchVerificar = /^\/api\/v1\/tickets\/verificar\/([^/]+)\/([^/]+)$/.exec(ruta);
      if (req.method === 'GET' && matchVerificar) {
        const academiaId = decodificarSegmentoUrlSeguro(matchVerificar[1]);
        const folio = decodificarSegmentoUrlSeguro(matchVerificar[2]);
        const resultado = await repo.verificarTicketPorFolio(academiaId, folio);
        responderJson(
          res,
          resultado.encontrado ? 200 : 404,
          resultado,
          origenPermitidoCors,
        );
        return;
      }

      // 3b. El celular del instructor o del papá canjea su código de un solo uso por su sesión
      if (req.method === 'POST' && ruta === '/api/v1/dispositivos/vincular') {
        const body = await leerJsonBody(req);
        const codigo = typeof body.codigo === 'string' ? body.codigo.trim() : '';
        const nombreDispositivo =
          typeof body.nombreDispositivo === 'string' && body.nombreDispositivo.trim()
            ? body.nombreDispositivo.trim().slice(0, 80)
            : 'Celular del instructor';
        if (!codigo || codigo.length > 200) {
          responderJson(res, 400, { error: 'Código de vinculación inválido.' }, origenPermitidoCors);
          return;
        }
        const dispositivoId = `disp-${randomUUID()}`;
        const ahoraIso = new Date().toISOString();
        const titular = await repo.consumirCodigoVinculacion(
          hashCodigoVinculacion(codigo),
          dispositivoId,
          nombreDispositivo,
          ahoraIso,
        );
        if (!titular) {
          // ¿Es el QR del sinodal para el día del examen?
          const sinodal = await repo.consumirAccesoSinodal(
            hashCodigoVinculacion(codigo),
            dispositivoId,
            typeof body.nombreDispositivo === 'string' && body.nombreDispositivo.trim()
              ? nombreDispositivo
              : 'Tablet del sinodal',
            ahoraIso,
          );
          if (sinodal) {
            const segundosRestantes = Math.max(
              60,
              Math.floor((Date.parse(sinodal.expiraEnIso) - Date.now()) / 1000),
            );
            const tokenSinodal = firmarJwtDoyang(
              {
                sub: `sinodal:${dispositivoId}`,
                academiaId: sinodal.academiaId,
                rol: 'sinodal',
                nombre: sinodal.nombreSinodal,
                dispositivoId,
                convocatoriaId: sinodal.convocatoriaId,
              },
              jwtSecret,
              segundosRestantes,
            );
            responderJson(
              res,
              200,
              {
                token: tokenSinodal,
                dispositivoId,
                usuario: {
                  academiaId: sinodal.academiaId,
                  nombre: sinodal.nombreSinodal,
                  rol: 'sinodal',
                  convocatoriaIdOpcional: sinodal.convocatoriaId,
                  tutorIdOpcional: null,
                },
                expiraEnIso: sinodal.expiraEnIso,
              },
              origenPermitidoCors,
            );
            return;
          }

          responderJson(
            res,
            400,
            { error: 'El código no existe, ya se usó o ya venció. Pide uno nuevo en la academia.' },
            origenPermitidoCors,
          );
          return;
        }
        const token = firmarJwtDoyang(
          {
            sub: titular.rol === 'instructor' ? (titular.usuarioId as string) : `tutor:${titular.tutorId}`,
            academiaId: titular.academiaId,
            rol: titular.rol,
            nombre: titular.nombre,
            tutorId: titular.tutorId,
            dispositivoId,
          },
          jwtSecret,
          DURACION_SESION_CELULAR_S,
        );
        responderJson(
          res,
          200,
          {
            token,
            dispositivoId,
            usuario: {
              academiaId: titular.academiaId,
              nombre: titular.nombre,
              rol: titular.rol,
              tutorIdOpcional: titular.tutorId ?? null,
            },
          },
          origenPermitidoCors,
        );
        return;
      }

      // A partir de aquí todas las rutas requieren JWT válido
      const sesion = extraerSesion(req, jwtSecret);
      if (!sesion) {
        responderJson(
          res,
          401,
          { error: 'No autorizado: token JWT ausente, inválido o expirado.' },
          origenPermitidoCors,
        );
        return;
      }

      // Un celular desvinculado deja de servir al momento, aunque su token no haya vencido
      if (sesion.dispositivoId && !(await repo.dispositivoActivo(sesion.dispositivoId))) {
        responderJson(
          res,
          401,
          { error: 'Este celular fue desvinculado. Vuelve a escanear el código en la computadora.' },
          origenPermitidoCors,
        );
        return;
      }

      // 4. Sincronización idempotente de cola offline (Outbox)
      if (req.method === 'POST' && ruta === '/api/v1/sync/outbox') {
        const body = await leerJsonBody(req);
        const academiaBody =
          typeof body.academiaId === 'string' ? body.academiaId : sesion.academiaId;
        if (academiaBody !== sesion.academiaId) {
          responderJson(
            res,
            403,
            { error: 'Acceso denegado: no puedes escribir en otra academia.' },
            origenPermitidoCors,
          );
          return;
        }

        if (body.eventos !== undefined && !Array.isArray(body.eventos)) {
          responderJson(
            res,
            400,
            { codigo: 'JSON_INVALIDO', error: 'JSON_INVALIDO: El campo eventos debe ser un arreglo.' },
            origenPermitidoCors,
          );
          return;
        }

        const eventosCrudos = Array.isArray(body.eventos) ? body.eventos : [];
        const eventos: EventoOutboxSync[] = [];
        for (const item of eventosCrudos) {
          if (!esObjetoPlano(item)) {
            responderJson(
              res,
              400,
              {
                codigo: 'JSON_INVALIDO',
                error: 'JSON_INVALIDO: Cada elemento de eventos debe ser un objeto JSON plano no nulo.',
              },
              origenPermitidoCors,
            );
            return;
          }
          const idEvento = String(item.id ?? '').trim();
          const tipoOperacion = String(item.tipoOperacion ?? '').trim();
          if (!idEvento || !tipoOperacion) {
            responderJson(
              res,
              400,
              {
                codigo: 'JSON_INVALIDO',
                error: 'JSON_INVALIDO: Cada evento requiere id y tipoOperacion no vacíos.',
              },
              origenPermitidoCors,
            );
            return;
          }
          if (item.payload !== undefined && item.payload !== null && !esObjetoPlano(item.payload)) {
            responderJson(
              res,
              400,
              {
                codigo: 'JSON_INVALIDO',
                error: 'JSON_INVALIDO: El campo payload del evento debe ser un objeto JSON plano.',
              },
              origenPermitidoCors,
            );
            return;
          }
          eventos.push({
            id: idEvento,
            academiaId: String(item.academiaId ?? ''),
            tipoOperacion,
            entidadId: String(item.entidadId ?? ''),
            creadoEnIso: String(item.creadoEnIso ?? new Date().toISOString()),
            payload: esObjetoPlano(item.payload) ? item.payload : {},
          });
        }

        if (body.snapshot !== undefined && body.snapshot !== null && !esObjetoPlano(body.snapshot)) {
          responderJson(
            res,
            400,
            {
              codigo: 'JSON_INVALIDO',
              error: 'JSON_INVALIDO: El campo snapshot debe ser un objeto JSON plano.',
            },
            origenPermitidoCors,
          );
          return;
        }

        // El sinodal nunca sube el estado completo; solo califica y firma su examen
        const snapshot =
          sesion.rol !== 'sinodal' && esObjetoPlano(body.snapshot) ? body.snapshot : undefined;

        try {
          if (sesion.rol === 'sinodal') {
            const estado = await repo.obtenerSnapshotAcademia(sesion.academiaId);
            validarEventosSinodal(eventos, sesion.convocatoriaId, estado);
          }
          const resultado = await repo.procesarLoteOutbox(
            sesion.academiaId,
            sesion.sub,
            sesion.rol,
            eventos,
            snapshot,
          );
          responderJson(res, 200, { ok: true, ...resultado }, origenPermitidoCors);
        } catch (err) {
          const msg = err instanceof Error ? err.message : String(err);
          if (msg.startsWith('AISLAMIENTO_TENANT:') || msg.startsWith('PERMISO_DENEGADO:')) {
            responderJson(res, 403, { error: msg }, origenPermitidoCors);
            return;
          }
          if (msg.startsWith('VIOLACION_PCI:') || msg.startsWith('DATOS_INVALIDOS:')) {
            responderJson(res, 400, { error: msg }, origenPermitidoCors);
            return;
          }
          throw err;
        }
        return;
      }

      // 4b. La computadora trae lo que mandaron celulares y tablets (calificaciones
      //     del sinodal, asistencias del instructor, pedidos de familias) para
      //     aplicarlo a su estado. Solo dueño y recepción.
      if (req.method === 'GET' && ruta === '/api/v1/sync/cambios') {
        if (!esRolAdministrativo(sesion.rol)) {
          responderJson(
            res,
            403,
            { error: 'Acceso denegado: solo la computadora de la academia trae los cambios.' },
            origenPermitidoCors,
          );
          return;
        }
        const desdeTexto = urlObj.searchParams.get('desde') ?? '0';
        const desde = Number(desdeTexto);
        if (!Number.isInteger(desde) || desde < 0) {
          responderJson(
            res,
            400,
            { error: 'El parámetro desde debe ser un número entero mayor o igual a 0.' },
            origenPermitidoCors,
          );
          return;
        }
        const limite = 200;
        const cambios = await repo.listarCambiosParaComputadora(sesion.academiaId, desde, limite);
        const ultimaSecuencia = cambios.length > 0 ? cambios[cambios.length - 1].secuencia : desde;
        responderJson(
          res,
          200,
          { cambios, ultimaSecuencia, hayMas: cambios.length === limite },
          origenPermitidoCors,
        );
        return;
      }

      // 5. Resumen financiero y operativo SQL de una academia
      const matchResumen = /^\/api\/v1\/academias\/([^/]+)\/resumen$/.exec(ruta);
      if (req.method === 'GET' && matchResumen) {
        const academiaId = decodificarSegmentoUrlSeguro(matchResumen[1]);
        if (academiaId !== sesion.academiaId) {
          responderJson(
            res,
            403,
            { error: 'Acceso denegado: aislamiento multi-tenant por academia.' },
            origenPermitidoCors,
          );
          return;
        }
        if (!esRolAdministrativo(sesion.rol)) {
          responderJson(
            res,
            403,
            { error: 'Acceso denegado: solo dueño y recepción ven el estado completo y el dinero.' },
            origenPermitidoCors,
          );
          return;
        }
        const resumen = await repo.obtenerResumenAcademia(academiaId);
        if (!resumen) {
          responderJson(res, 404, { error: 'Academia no encontrada.' }, origenPermitidoCors);
          return;
        }
        responderJson(res, 200, resumen, origenPermitidoCors);
        return;
      }

      // 6. Snapshot completo de la academia para hidratar clientes nuevos
      const matchEstado = /^\/api\/v1\/academias\/([^/]+)\/estado$/.exec(ruta);
      if (req.method === 'GET' && matchEstado) {
        const academiaId = decodificarSegmentoUrlSeguro(matchEstado[1]);
        if (academiaId !== sesion.academiaId) {
          responderJson(
            res,
            403,
            { error: 'Acceso denegado: aislamiento multi-tenant por academia.' },
            origenPermitidoCors,
          );
          return;
        }
        if (!esRolAdministrativo(sesion.rol)) {
          responderJson(
            res,
            403,
            { error: 'Acceso denegado: solo dueño y recepción ven el estado completo y el dinero.' },
            origenPermitidoCors,
          );
          return;
        }
        const estado = await repo.obtenerSnapshotAcademia(academiaId);
        responderJson(
          res,
          200,
          { academiaId, snapshot: estado },
          origenPermitidoCors,
        );
        return;
      }

      // 7. Lo que le toca ver a cada rol (papá, instructor, recepción, dueño)
      const matchMiVista = /^\/api\/v1\/academias\/([^/]+)\/mi-vista$/.exec(ruta);
      if (req.method === 'GET' && matchMiVista) {
        const academiaId = decodificarSegmentoUrlSeguro(matchMiVista[1]);
        if (academiaId !== sesion.academiaId) {
          responderJson(
            res,
            403,
            { error: 'Acceso denegado: aislamiento multi-tenant por academia.' },
            origenPermitidoCors,
          );
          return;
        }
        const estado = await repo.obtenerSnapshotAcademia(academiaId);
        responderJson(
          res,
          200,
          {
            academiaId,
            rol: sesion.rol,
            snapshot: estado ? filtrarSnapshotPorRol(estado, sesion) : null,
          },
          origenPermitidoCors,
        );
        return;
      }

      // 8. Recepción o dueño generan el código para vincular un celular:
      //    - instructor: QR en la pantalla de la computadora (5 minutos);
      //    - familia: link por WhatsApp o QR de registro (72 horas).
      if (req.method === 'POST' && ruta === '/api/v1/dispositivos/codigo') {
        if (!esRolAdministrativo(sesion.rol)) {
          responderJson(
            res,
            403,
            { error: 'Acceso denegado: solo dueño y recepción vinculan celulares.' },
            origenPermitidoCors,
          );
          return;
        }
        const body = await leerJsonBody(req);
        const instructorUsuarioId =
          typeof body.instructorUsuarioId === 'string' ? body.instructorUsuarioId : '';
        const tutorId = typeof body.tutorId === 'string' ? body.tutorId : '';
        const sinodalConvocatoriaId =
          typeof body.sinodalConvocatoriaId === 'string' ? body.sinodalConvocatoriaId.trim() : '';

        // QR del sinodal: solo sirve el día del examen y solo para esa convocatoria
        if (sinodalConvocatoriaId) {
          if (instructorUsuarioId || tutorId) {
            responderJson(
              res,
              400,
              { error: 'El QR del sinodal es aparte: no lo mezcles con instructor o familia.' },
              origenPermitidoCors,
            );
            return;
          }
          const nombreSinodal =
            typeof body.nombreSinodal === 'string' && body.nombreSinodal.trim()
              ? body.nombreSinodal.trim().slice(0, 120)
              : 'Sinodal';
          const estado = await repo.obtenerSnapshotAcademia(sesion.academiaId);
          const convocatoria = buscarConvocatoria(estado, sinodalConvocatoriaId);
          if (!convocatoria || convocatoria.cerrada === true) {
            responderJson(
              res,
              400,
              { error: 'Ese examen no existe en esta academia o ya está cerrado.' },
              origenPermitidoCors,
            );
            return;
          }
          const ventana = ventanaDiaExamen(String(convocatoria.fechaIso ?? ''));
          if (!ventana || Date.parse(ventana.expiraEnIso) <= Date.now()) {
            responderJson(
              res,
              400,
              { error: 'El día de ese examen ya pasó. Cambia la fecha del examen para generar el QR.' },
              origenPermitidoCors,
            );
            return;
          }
          const codigoSinodal = randomBytes(32).toString('base64url');
          await repo.guardarAccesoSinodal({
            hashCodigo: hashCodigoVinculacion(codigoSinodal),
            academiaId: sesion.academiaId,
            convocatoriaId: sinodalConvocatoriaId,
            nombreSinodal,
            creadoPor: sesion.sub,
            validoDesdeIso: ventana.validoDesdeIso,
            expiraEnIso: ventana.expiraEnIso,
          });
          responderJson(
            res,
            200,
            {
              codigo: codigoSinodal,
              rol: 'sinodal',
              validoDesdeIso: ventana.validoDesdeIso,
              expiraEnIso: ventana.expiraEnIso,
              titular: { nombre: nombreSinodal, convocatoriaId: sinodalConvocatoriaId },
            },
            origenPermitidoCors,
          );
          return;
        }

        let titular: TitularVinculacion | null = null;
        let vigenciaMs = VIGENCIA_QR_INSTRUCTOR_MS;

        if (instructorUsuarioId && !tutorId) {
          const instructor = await repo.obtenerUsuario(instructorUsuarioId);
          if (
            instructor &&
            instructor.activo &&
            instructor.rol === 'instructor' &&
            instructor.academiaId === sesion.academiaId
          ) {
            titular = {
              rol: 'instructor',
              academiaId: sesion.academiaId,
              usuarioId: instructor.id,
              nombre: instructor.nombre,
            };
          }
        } else if (tutorId && !instructorUsuarioId) {
          const estado = await repo.obtenerSnapshotAcademia(sesion.academiaId);
          const tutores = Array.isArray(estado?.tutores) ? (estado.tutores as Array<Record<string, unknown>>) : [];
          const tutor = tutores.find((t) => t && t.id === tutorId);
          if (tutor) {
            titular = {
              rol: 'tutor',
              academiaId: sesion.academiaId,
              tutorId,
              nombre: typeof tutor.nombreCompleto === 'string' ? tutor.nombreCompleto : 'Familia',
            };
            vigenciaMs = VIGENCIA_INVITACION_FAMILIA_MS;
          }
        }

        if (!titular) {
          responderJson(
            res,
            400,
            { error: 'Indica un instructor activo o una familia registrada de esta academia.' },
            origenPermitidoCors,
          );
          return;
        }
        const codigo = randomBytes(32).toString('base64url');
        const expiraEnIso = new Date(Date.now() + vigenciaMs).toISOString();
        await repo.guardarCodigoVinculacion(hashCodigoVinculacion(codigo), titular, sesion.sub, expiraEnIso);
        responderJson(
          res,
          200,
          {
            codigo,
            expiraEnIso,
            rol: titular.rol,
            titular: { nombre: titular.nombre, usuarioId: titular.usuarioId ?? null, tutorId: titular.tutorId ?? null },
          },
          origenPermitidoCors,
        );
        return;
      }

      // 9. Celulares vinculados de la academia
      if (req.method === 'GET' && ruta === '/api/v1/dispositivos') {
        if (!esRolAdministrativo(sesion.rol)) {
          responderJson(res, 403, { error: 'Acceso denegado.' }, origenPermitidoCors);
          return;
        }
        const dispositivos = await repo.listarDispositivos(sesion.academiaId);
        responderJson(res, 200, { dispositivos }, origenPermitidoCors);
        return;
      }

      // 10. Desvincular un celular: su sesión deja de servir al momento
      const matchDesvincular = /^\/api\/v1\/dispositivos\/([^/]+)\/desvincular$/.exec(ruta);
      if (req.method === 'POST' && matchDesvincular) {
        if (!esRolAdministrativo(sesion.rol)) {
          responderJson(res, 403, { error: 'Acceso denegado.' }, origenPermitidoCors);
          return;
        }
        const dispositivoId = decodificarSegmentoUrlSeguro(matchDesvincular[1]);
        const revocado = await repo.revocarDispositivo(
          sesion.academiaId,
          dispositivoId,
          new Date().toISOString(),
        );
        if (!revocado) {
          responderJson(
            res,
            404,
            { error: 'No encontramos ese celular vinculado en esta academia.' },
            origenPermitidoCors,
          );
          return;
        }
        responderJson(res, 200, { ok: true, dispositivoId }, origenPermitidoCors);
        return;
      }

      responderJson(res, 404, { error: 'Ruta no encontrada.' }, origenPermitidoCors);
    } catch (err) {
      const msg = err instanceof Error ? err.message : 'Error interno';
      if (msg === 'PAYLOAD_DEMASIADO_GRANDE') {
        responderJson(
          res,
          413,
          { error: 'El cuerpo de la petición excede el límite de 1 MB.' },
          origenPermitidoCors,
        );
        return;
      }
      if (msg === 'JSON_INVALIDO' || msg.startsWith('JSON_INVALIDO:')) {
        responderJson(
          res,
          400,
          {
            codigo: 'JSON_INVALIDO',
            error: 'JSON_INVALIDO: El cuerpo de la petición debe ser un objeto JSON plano válido.',
          },
          origenPermitidoCors,
        );
        return;
      }
      if (msg === 'URL_INVALIDA' || msg.startsWith('URL_INVALIDA:')) {
        responderJson(
          res,
          400,
          {
            codigo: 'URL_INVALIDA',
            error: 'URL_INVALIDA: La URL contiene secuencias de escape malformadas.',
          },
          origenPermitidoCors,
        );
        return;
      }
      responderJson(
        res,
        500,
        { error: 'Error interno procesando la solicitud.' },
        origenPermitidoCors,
      );
    }
  });
}
