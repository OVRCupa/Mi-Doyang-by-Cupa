import { createServer, type IncomingMessage, type Server, type ServerResponse } from 'node:http';
import { firmarJwtDoyang, verificarJwtDoyang, type ClaimsSesionDoyang } from './auth.ts';
import type { EventoOutboxSync, RepositorioDoyang } from './persistence.ts';

export interface OpcionesAppDoyang {
  repo: RepositorioDoyang;
  jwtSecret: string;
  origenPermitidoCors?: string;
}

const LIMITE_BODY_BYTES = 1024 * 1024; // 1 MB máximo por petición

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
  return JSON.parse(Buffer.concat(trozos).toString('utf8')) as Record<string, unknown>;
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

      const urlObj = new URL(req.url ?? '/', 'http://127.0.0.1');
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
        const academiaId = decodeURIComponent(matchVerificar[1]);
        const folio = decodeURIComponent(matchVerificar[2]);
        const resultado = await repo.verificarTicketPorFolio(academiaId, folio);
        responderJson(
          res,
          resultado.encontrado ? 200 : 404,
          resultado,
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

        const eventosCrudos = Array.isArray(body.eventos) ? body.eventos : [];
        const eventos: EventoOutboxSync[] = eventosCrudos.map((item) => {
          const obj = item as Record<string, unknown>;
          return {
            id: String(obj.id ?? ''),
            academiaId: String(obj.academiaId ?? ''),
            tipoOperacion: String(obj.tipoOperacion ?? ''),
            entidadId: String(obj.entidadId ?? ''),
            creadoEnIso: String(obj.creadoEnIso ?? new Date().toISOString()),
            payload:
              typeof obj.payload === 'object' && obj.payload !== null
                ? (obj.payload as Record<string, unknown>)
                : {},
          };
        });

        const snapshot =
          typeof body.snapshot === 'object' && body.snapshot !== null
            ? (body.snapshot as Record<string, unknown>)
            : undefined;

        try {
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
          if (msg.startsWith('VIOLACION_PCI:')) {
            responderJson(res, 400, { error: msg }, origenPermitidoCors);
            return;
          }
          throw err;
        }
        return;
      }

      // 5. Resumen financiero y operativo SQL de una academia
      const matchResumen = /^\/api\/v1\/academias\/([^/]+)\/resumen$/.exec(ruta);
      if (req.method === 'GET' && matchResumen) {
        const academiaId = decodeURIComponent(matchResumen[1]);
        if (academiaId !== sesion.academiaId) {
          responderJson(
            res,
            403,
            { error: 'Acceso denegado: aislamiento multi-tenant por academia.' },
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
        const academiaId = decodeURIComponent(matchEstado[1]);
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
          { academiaId, snapshot: estado },
          origenPermitidoCors,
        );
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
      responderJson(
        res,
        500,
        { error: 'Error interno procesando la solicitud.' },
        origenPermitidoCors,
      );
    }
  });
}
