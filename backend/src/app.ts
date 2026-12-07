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

        const snapshot = esObjetoPlano(body.snapshot) ? body.snapshot : undefined;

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
          if (msg.startsWith('VIOLACION_PCI:') || msg.startsWith('DATOS_INVALIDOS:')) {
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
