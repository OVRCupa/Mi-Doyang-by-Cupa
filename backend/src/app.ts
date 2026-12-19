import { createHash, randomBytes, randomInt, randomUUID } from 'node:crypto';
import { createServer, type IncomingMessage, type Server, type ServerResponse } from 'node:http';
import { firmarJwtDoyang, verificarJwtDoyang, type ClaimsSesionDoyang } from './auth.ts';
import {
  GRACIA_ENVIO_SINODAL_MS,
  comoRechazo,
  type EventoOutboxSync,
  type EventoRechazado,
  type RepositorioDoyang,
  type TitularVinculacion,
  PATRON_PREFIJO_APARATO,
} from './persistence.ts';
import { esRolAdministrativo, filtrarSnapshotPorRol } from './vistas_por_rol.ts';
import {
  buscarConvocatoria,
  ponerCambiosRecientes,
  sellarFirmasSinodal,
  validarEventosSinodal,
  ventanaDiaExamen,
  vistaSinodal,
} from './examen_sinodal.ts';

export interface OpcionesAppDoyang {
  repo: RepositorioDoyang;
  jwtSecret: string;
  /**
   * Páginas web que pueden llamar al servidor desde un navegador. Sin esto,
   * ninguna página ajena puede leer datos de la academia. Las apps de Windows y
   * Android no pasan por aquí.
   */
  origenPermitidoCors?: string | readonly string[];
  /** Direcciones con las que las tablets llegan a esta computadora por el Wi-Fi. */
  direccionesEnRed?: () => string[];
  /**
   * Cuántos proxies de confianza hay delante del servidor (el del alojamiento
   * en la nube). Con 0, la dirección es la de la conexión. Con 1 o más, se lee
   * de `X-Forwarded-For`, contando desde la derecha: lo de la izquierda lo puede
   * escribir cualquiera.
   */
  proxiesDeConfianza?: number;
}

/** Dirección de quien hace la petición, para frenar a quien prueba contraseñas. */
export function ipDelCliente(req: IncomingMessage, proxiesDeConfianza = 0): string {
  const directa = req.socket.remoteAddress ?? '';
  if (proxiesDeConfianza <= 0) return directa;
  const cabecera = req.headers['x-forwarded-for'];
  const texto = Array.isArray(cabecera) ? cabecera.join(',') : (cabecera ?? '');
  const saltos = texto
    .split(',')
    .map((x) => x.trim())
    .filter(Boolean);
  // Cada proxy agrega a la derecha la dirección de quien le habló.
  return saltos.at(-proxiesDeConfianza) ?? saltos.at(0) ?? directa;
}

const LIMITE_BODY_BYTES = 1024 * 1024; // 1 MB máximo por petición
/**
 * Identidad del servidor más el momento en que la academia quitó los datos de
 * ejemplo. Al cambiar, los otros aparatos dejan de subir los suyos y preguntan
 * con cuáles seguir.
 */
async function identidadConComienzo(repo: RepositorioDoyang, academiaId: string): Promise<string> {
  const identidad = await repo.obtenerIdentidad();
  const comienzo = (await repo.obtenerSnapshotAcademia(academiaId))?.empezadoEnIsoOpcional;
  return typeof comienzo === 'string' && comienzo ? `${identidad}#${comienzo}` : identidad;
}

// La computadora sube el estado completo de la academia: con años de asistencias
// y cobros pasa de 1 MB. Solo aplica con sesión de dueño o recepción.
const LIMITE_ESTADO_BYTES = 64 * 1024 * 1024;
const MAX_INTENTOS_LOGIN = 10;
const VENTANA_LOGIN_MS = 5 * 60 * 1000;
const VIGENCIA_QR_INSTRUCTOR_MS = 5 * 60 * 1000; // el QR en pantalla vence en 5 minutos
const VIGENCIA_INVITACION_FAMILIA_MS = 72 * 60 * 60 * 1000; // el link por WhatsApp vence en 72 horas
const DURACION_SESION_CELULAR_S = 60 * 60 * 24 * 180; // 180 días; se corta al momento al desvincular

function hashCodigoVinculacion(codigo: string): string {
  return createHash('sha256').update(codigo, 'utf8').digest('hex');
}

function encabezadosCors(origen: string): Record<string, string> {
  if (!origen) return { Vary: 'Origin' };
  return {
    Vary: 'Origin',
    'Access-Control-Allow-Origin': origen,
    'Access-Control-Allow-Methods': 'GET, POST, OPTIONS',
    'Access-Control-Allow-Headers': 'Content-Type, Authorization',
  };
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
    ...encabezadosCors(origenCors),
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

/**
 * Solo letras: un id con muchos dígitos seguidos parece número de tarjeta y el
 * propio servidor rechazaría las firmas de esa tablet.
 */
export function idDeDispositivo(hex: string): string {
  return `disp-${hex.replace(/\d/g, (d) => 'ghijklmnop'[Number(d)])}`;
}

async function leerJsonBody(
  req: IncomingMessage,
  limiteBytes = LIMITE_BODY_BYTES,
): Promise<Record<string, unknown>> {
  const trozos: Buffer[] = [];
  let total = 0;
  // Al pasarse del límite se sigue leyendo sin guardar: si se corta la lectura,
  // Node cierra la conexión y quien manda nunca recibe el 413.
  for await (const chunk of req) {
    const buf = Buffer.isBuffer(chunk) ? chunk : Buffer.from(chunk);
    total += buf.length;
    if (total <= limiteBytes) trozos.push(buf);
  }
  if (total > limiteBytes) {
    throw new Error('PAYLOAD_DEMASIADO_GRANDE');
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
  const { repo, jwtSecret } = opciones;
  const ipDe = (req: IncomingMessage) => ipDelCliente(req, opciones.proxiesDeConfianza ?? 0);
  const origenes = new Set(
    opciones.origenPermitidoCors === undefined
      ? []
      : typeof opciones.origenPermitidoCors === 'string'
        ? [opciones.origenPermitidoCors]
        : opciones.origenPermitidoCors,
  );
  // Frena por aparato a quien prueba contraseñas o códigos de recibo desde la red.
  const fallosLogin = new Map<string, { cuenta: number; hasta: number }>();
  const bloqueado = (llave: string) => {
    const f = fallosLogin.get(llave);
    if (f && f.hasta <= Date.now()) fallosLogin.delete(llave);
    return f !== undefined && f.hasta > Date.now() && f.cuenta >= MAX_INTENTOS_LOGIN;
  };
  const anotarFallo = (llave: string) => {
    if (fallosLogin.size > 5000) fallosLogin.clear();
    const f = fallosLogin.get(llave);
    if (f && f.hasta > Date.now()) f.cuenta++;
    else fallosLogin.set(llave, { cuenta: 1, hasta: Date.now() + VENTANA_LOGIN_MS });
  };

  const perdonarFallo = (llave: string) => {
    const f = fallosLogin.get(llave);
    if (f && f.cuenta > 0) f.cuenta--;
  };

  /** Vista del sinodal con lo que la computadora todavía no termina de aplicar. */
  const vistaSinodalAlDia = async (
    estado: Record<string, unknown>,
    sesion: { academiaId: string; convocatoriaId?: string; sub: string },
  ) => {
    const aplicadosHasta = Number(estado.ultimaSecuenciaCambiosRemotos ?? 0);
    const cambios = [];
    let desde = Number.isSafeInteger(aplicadosHasta) && aplicadosHasta >= 0 ? aplicadosHasta : 0;
    for (;;) {
      const pagina = await repo.listarCambiosParaComputadora(sesion.academiaId, desde, 500);
      cambios.push(...pagina);
      if (pagina.length < 500) break;
      desde = pagina[pagina.length - 1].secuencia;
    }
    return ponerCambiosRecientes(vistaSinodal(estado, sesion.convocatoriaId, sesion.sub), cambios);
  };

  const otpFamilia = new Map<
    string,
    {
      codigoHash: string;
      expiraMs: number;
      intentos: number;
      academiaId: string;
      tutorId: string;
      nombreTutor: string;
    }
  >();

  return createServer(async (req, res) => {
    const origen = req.headers.origin ?? '';
    const origenPermitidoCors = origenes.has('*') ? '*' : origenes.has(origen) ? origen : '';
    try {
      if (req.method === 'OPTIONS') {
        res.writeHead(204, encabezadosCors(origenPermitidoCors));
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
            version: '1.2.0',
            motor: repo.motor,
          },
          origenPermitidoCors,
        );
        return;
      }

      // 2. Inicio de sesión JWT (RBAC por academia)
      if (req.method === 'POST' && ruta === '/api/v1/auth/login') {
        // Con otro tipo, una página ajena podría mandar intentos sin permiso (CORS).
        if (!/^application\/json\b/i.test(req.headers['content-type'] ?? '')) {
          responderJson(res, 415, { error: 'Se espera application/json.' }, origenPermitidoCors);
          return;
        }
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

        const llaves = [
          // El correo se bloquea solo para ese aparato: si fuera para todos,
          // cualquiera en el Wi-Fi podría dejar fuera a recepción.
          `correo:${correo.trim().toLowerCase().slice(0, 200)}|${ipDe(req)}`,
          `ip:${ipDe(req)}`,
        ];
        if (llaves.some(bloqueado)) {
          responderJson(
            res,
            429,
            { error: 'Demasiados intentos. Espera 5 minutos y vuelve a probar.' },
            origenPermitidoCors,
          );
          return;
        }
        // Se anota antes de consultar: si no, muchos intentos a la vez pasarían.
        for (const llave of llaves) anotarFallo(llave);
        const usuario = await repo.autenticarUsuario(correo, password).catch((err) => {
          // Si falló el servidor, no fue una contraseña equivocada.
          llaves.forEach(perdonarFallo);
          throw err;
        });
        if (usuario) {
          fallosLogin.delete(llaves[0]);
          // Los fallos contra otras cuentas desde este aparato siguen contando.
          perdonarFallo(llaves[1]);
        }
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
          60 * 60 * 24 * 30, // 30 días (decisión del 19 dic 2026)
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
      const matchVerificar = /^\/api\/v1\/tickets\/verificar\/([^/]+)\/([^/]+)\/([^/]+)$/.exec(ruta);
      if (req.method === 'GET' && matchVerificar) {
        const academiaId = decodificarSegmentoUrlSeguro(matchVerificar[1]);
        const folio = decodificarSegmentoUrlSeguro(matchVerificar[2]);
        const codigo = decodificarSegmentoUrlSeguro(matchVerificar[3]);
        const llave = `verificar:${ipDe(req)}`;
        if (bloqueado(llave)) {
          responderJson(
            res,
            429,
            { error: 'Demasiados intentos. Espera 5 minutos y vuelve a probar.' },
            origenPermitidoCors,
          );
          return;
        }
        // Sin el código impreso en el recibo no se dice ni si existe.
        anotarFallo(llave);
        const resultado = await repo
          .verificarTicketPorFolio(academiaId, folio, codigo)
          .catch((err) => {
            perdonarFallo(llave);
            throw err;
          });
        if (resultado.encontrado) perdonarFallo(llave);
        responderJson(
          res,
          resultado.encontrado ? 200 : 404,
          resultado,
          origenPermitidoCors,
        );
        return;
      }

      // 3c. Mi Doyang Familia: solicitud y verificación de código OTP de 6 dígitos por WhatsApp
      if (req.method === 'POST' && ruta === '/api/v1/familia/otp/solicitar') {
        const ip = ipDelCliente(req, proxies);
        const llave = `otp|${ip}`;
        if (estaBloqueado(llave)) {
          responderJson(
            res,
            429,
            { error: 'Demasiados intentos. Espera un minuto antes de pedir otro código.' },
            origenPermitidoCors,
          );
          return;
        }
        const body = await leerJsonBody(req);
        const digitos = String(body.telefonoWhatsapp ?? '').replace(/\D/g, '').slice(-10);
        if (digitos.length !== 10) {
          responderJson(res, 400, { error: 'Escribe tu WhatsApp a 10 dígitos.' }, origenPermitidoCors);
          return;
        }
        const academiaId =
          typeof body.academiaId === 'string' && body.academiaId.trim()
            ? body.academiaId.trim()
            : 'acad-leones-tkd';
        const estado = await repo.obtenerSnapshotAcademia(academiaId);
        const tutores = Array.isArray(estado?.tutores)
          ? (estado.tutores as Array<Record<string, unknown>>)
          : [];
        const tutor = tutores.find((t) => {
          if (!t || t.bloqueadoArco === true) return false;
          const p = String(t.telefonoWhatsapp ?? '').replace(/\D/g, '').slice(-10);
          const a = String(t.telefonoAlternoOpcional ?? '').replace(/\D/g, '').slice(-10);
          return p === digitos || a === digitos;
        });
        if (!tutor || typeof tutor.id !== 'string') {
          anotarFallo(llave);
          responderJson(
            res,
            404,
            { error: 'No encontramos un tutor registrado con ese WhatsApp.' },
            origenPermitidoCors,
          );
          return;
        }
        const codigo = String(randomInt(100000, 1000000));
        const expiraMs = Date.now() + 10 * 60 * 1000;
        otpFamilia.set(`${academiaId}|${digitos}`, {
          codigoHash: createHash('sha256').update(codigo).digest('hex'),
          expiraMs,
          intentos: 0,
          academiaId,
          tutorId: tutor.id,
          nombreTutor: String(tutor.nombreCompleto ?? 'Tutor'),
        });
        responderJson(
          res,
          200,
          {
            ok: true,
            expiraEnIso: new Date(expiraMs).toISOString(),
            tutorNombre: String(tutor.nombreCompleto ?? 'Tutor'),
            ...(process.env.MI_DOYANG_OTP_DEV === '1' ? { codigoPrueba: codigo } : {}),
          },
          origenPermitidoCors,
        );
        return;
      }

      if (req.method === 'POST' && ruta === '/api/v1/familia/otp/verificar') {
        const ip = ipDelCliente(req, proxies);
        const llave = `otp|${ip}`;
        if (estaBloqueado(llave)) {
          responderJson(
            res,
            429,
            { error: 'Demasiados intentos. Espera un minuto.' },
            origenPermitidoCors,
          );
          return;
        }
        const body = await leerJsonBody(req);
        const digitos = String(body.telefonoWhatsapp ?? '').replace(/\D/g, '').slice(-10);
        const codigo = String(body.codigo ?? '').replace(/\D/g, '');
        const academiaId =
          typeof body.academiaId === 'string' && body.academiaId.trim()
            ? body.academiaId.trim()
            : 'acad-leones-tkd';
        const registro = otpFamilia.get(`${academiaId}|${digitos}`);
        if (!registro || registro.expiraMs <= Date.now()) {
          anotarFallo(llave);
          responderJson(
            res,
            401,
            { error: 'El código expiró o no es válido. Solicita uno nuevo.' },
            origenPermitidoCors,
          );
          return;
        }
        const hash = createHash('sha256').update(codigo).digest('hex');
        if (hash !== registro.codigoHash) {
          registro.intentos += 1;
          anotarFallo(llave);
          if (registro.intentos >= 5) otpFamilia.delete(`${academiaId}|${digitos}`);
          responderJson(res, 401, { error: 'Código incorrecto.' }, origenPermitidoCors);
          return;
        }
        otpFamilia.delete(`${academiaId}|${digitos}`);
        perdonarFallo(llave);
        const dispositivoId = `fam-${randomBytes(8).toString('hex')}`;
        const tokenJwt = firmarJwtDoyang(
          {
            sub: registro.tutorId,
            academiaId: registro.academiaId,
            rol: 'tutor',
            nombre: registro.nombreTutor,
            tutorId: registro.tutorId,
            tutorIdOpcional: registro.tutorId,
            dispositivoId,
          },
          opciones.jwtSecret,
        );
        responderJson(
          res,
          200,
          {
            token: tokenJwt,
            usuario: {
              id: registro.tutorId,
              nombre: registro.nombreTutor,
              rol: 'tutor',
              tutorIdOpcional: registro.tutorId,
              academiaId: registro.academiaId,
            },
          },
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
        // La pantalla del sinodal avisa que solo espera un QR de sinodal: así no
        // gasta ni deja activo el código de un instructor o de una familia.
        const soloSinodal = body.rolEsperado === 'sinodal';
        // La tablet manda una clave suya al azar: si se corta la señal y repite el
        // canje con la misma clave, recibe la misma sesión en vez de un QR quemado.
        const claveCanje = typeof body.claveCanje === 'string' ? body.claveCanje : '';
        const dispositivoId =
          soloSinodal && claveCanje.length >= 32 && claveCanje.length <= 200
            ? idDeDispositivo(createHash('sha256').update(`${codigo}|${claveCanje}`).digest('hex').slice(0, 32))
            : idDeDispositivo(randomBytes(16).toString('hex'));
        const ahoraIso = new Date().toISOString();
        const titular = soloSinodal
          ? null
          : await repo.consumirCodigoVinculacion(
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
          // Si movieron el examen a otro día, el QR impreso para el anterior no vale.
          const estado = sinodal ? await repo.obtenerSnapshotAcademia(sinodal.academiaId) : null;
          const fechaActual = sinodal
            ? buscarConvocatoria(estado, sinodal.convocatoriaId)?.fechaIso
            : undefined;
          const mismoDia =
            sinodal !== null &&
            sinodal !== undefined &&
            ventanaDiaExamen(String(fechaActual ?? ''))?.expiraEnIso === sinodal.expiraEnIso;
          if (sinodal && mismoDia) {
            const segundosRestantes = Math.max(
              60,
              Math.floor(
                (Date.parse(sinodal.expiraEnIso) + GRACIA_ENVIO_SINODAL_MS - Date.now()) / 1000,
              ),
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
                // El examen va en la misma respuesta: si llega la sesión, llega completo.
                snapshot: estado
                  ? await vistaSinodalAlDia(estado, {
                      academiaId: sinodal.academiaId,
                      convocatoriaId: sinodal.convocatoriaId,
                      sub: `sinodal:${dispositivoId}`,
                    })
                  : null,
              },
              origenPermitidoCors,
            );
            return;
          }

          responderJson(
            res,
            400,
            {
              error: soloSinodal
                ? 'Este QR no es de sinodal, ya se usó, no es de hoy o cambió la fecha del examen. Pide uno nuevo en recepción.'
                : 'El código no existe, ya se usó o ya venció. Pide uno nuevo en la academia.',
            },
            origenPermitidoCors,
          );
          return;
        }
        const token = firmarJwtDoyang(
          {
            sub: titular.rol === 'tutor' ? `tutor:${titular.tutorId}` : (titular.usuarioId as string),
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

      // 3c. Inscripción pública por QR (Mi Doyang Familia / Mini Web App iPhone)
      if (req.method === 'GET' && ruta === '/api/v1/publico/inscripcion') {
        const academiaId = url.searchParams.get('academiaId') || 'academia-1';
        const codigo = (url.searchParams.get('codigo') || '').trim();
        const estado = await repo.obtenerSnapshotAcademia(academiaId);
        const qrActual =
          estado && typeof estado === 'object'
            ? (estado as Record<string, unknown>).codigoQrInscripcion
            : undefined;
        if (!estado || !codigo || qrActual !== codigo) {
          responderJson(
            res,
            404,
            { error: 'El código QR de inscripción no es válido o ya fue renovado.' },
            origenPermitidoCors,
          );
          return;
        }
        const acad = (estado.academia ?? {}) as Record<string, unknown>;
        responderJson(
          res,
          200,
          {
            academia: {
              id: acad.id ?? academiaId,
              nombre: acad.nombre ?? 'Mi Doyang',
              lema: acad.lema ?? '',
              colorPrimarioHex: acad.colorPrimarioHex ?? '#031D38',
              logoBase64Opcional: acad.logoBase64Opcional ?? null,
            },
            grados: Array.isArray(estado.grados) ? estado.grados : [],
          },
          origenPermitidoCors,
        );
        return;
      }

      if (req.method === 'POST' && ruta === '/api/v1/publico/inscripcion') {
        const body = await leerJsonBody(req);
        const academiaId =
          typeof body.academiaId === 'string' && body.academiaId.trim()
            ? body.academiaId.trim()
            : 'academia-1';
        const codigo = typeof body.codigo === 'string' ? body.codigo.trim() : '';
        const estado = await repo.obtenerSnapshotAcademia(academiaId);
        const qrActual =
          estado && typeof estado === 'object'
            ? (estado as Record<string, unknown>).codigoQrInscripcion
            : undefined;
        if (!estado || !codigo || qrActual !== codigo) {
          responderJson(
            res,
            403,
            { error: 'El código QR de inscripción no es válido o ya fue renovado.' },
            origenPermitidoCors,
          );
          return;
        }
        const whatsapp = String(body.whatsappTutor ?? '').replace(/\D/g, '');
        const nombreTutor = String(body.nombreTutor ?? '').trim();
        const nombresAlumno = String(body.nombresAlumno ?? '').trim();
        const apellidosAlumno = String(body.apellidosAlumno ?? '').trim();
        if (!nombreTutor || !nombresAlumno || !apellidosAlumno || whatsapp.length !== 10) {
          responderJson(
            res,
            400,
            { error: 'Faltan datos obligatorios o el WhatsApp no tiene 10 dígitos.' },
            origenPermitidoCors,
          );
          return;
        }
        const copia = { ...(estado as Record<string, unknown>) };
        const pendientes = Array.isArray(copia.inscripcionesPendientes)
          ? [...(copia.inscripcionesPendientes as Record<string, unknown>[])]
          : [];
        const solicitud = {
          id: `sol-${randomBytes(6).toString('hex')}`,
          creadoEnIso: new Date().toISOString(),
          estado: 'pendiente',
          nombreTutor,
          whatsappTutor: whatsapp,
          whatsappAlternoOpcional:
            typeof body.whatsappAlternoOpcional === 'string'
              ? body.whatsappAlternoOpcional.replace(/\D/g, '') || null
              : null,
          correoTutorOpcional:
            typeof body.correoTutorOpcional === 'string'
              ? body.correoTutorOpcional.trim() || null
              : null,
          nombresAlumno,
          apellidosAlumno,
          fechaNacimientoIso: String(body.fechaNacimientoIso ?? '2016-01-01'),
          rama: body.rama === 'femenil' ? 'femenil' : 'varonil',
          gradoActualId: String(body.gradoActualId ?? 'kup-10'),
          tipoSangreOpcional: body.tipoSangreOpcional ?? null,
          tipoSeguroOpcional: body.tipoSeguroOpcional ?? null,
          numeroSeguroOpcional: body.numeroSeguroOpcional ?? null,
          alergiasCuidadosOpcional: body.alergiasCuidadosOpcional ?? null,
          diagnosticoOpcional: body.diagnosticoOpcional ?? null,
          infoMedicaImportanteOpcional: body.infoMedicaImportanteOpcional ?? null,
        };
        pendientes.push(solicitud);
        copia.inscripcionesPendientes = pendientes;
        await repo.procesarLoteOutbox(academiaId, 'publico-qr', 'dueno', [], copia);
        responderJson(
          res,
          201,
          { ok: true, solicitudId: solicitud.id },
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
      const esEnvio = req.method === 'POST' && ruta === '/api/v1/sync/outbox';
      if (
        sesion.dispositivoId &&
        !(await repo.dispositivoActivo(sesion.dispositivoId, { soloEnvio: esEnvio }))
      ) {
        responderJson(
          res,
          401,
          {
            error:
              sesion.rol === 'sinodal'
                ? 'El acceso de esta tablet terminó. Pide un QR nuevo en recepción.'
                : 'Este celular fue desvinculado. Vuelve a escanear el código en la computadora.',
          },
          origenPermitidoCors,
        );
        return;
      }

      // 4. Sincronización idempotente de cola offline (Outbox)
      if (esEnvio) {
        const body = await leerJsonBody(
          req,
          esRolAdministrativo(sesion.rol) ? LIMITE_ESTADO_BYTES : LIMITE_BODY_BYTES,
        );
        const permitirParcial = body.permitirParcial === true;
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
        let eventos: EventoOutboxSync[] = [];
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
          const rechazados: EventoRechazado[] = [];
          if (sesion.rol === 'sinodal') {
            const estado = await repo.obtenerSnapshotAcademia(sesion.academiaId);
            if (permitirParcial) {
              eventos = eventos.filter((ev) => {
                try {
                  validarEventosSinodal([ev], sesion.convocatoriaId, estado);
                  return true;
                } catch (err) {
                  const rechazo = comoRechazo(ev.id, err);
                  if (!rechazo) throw err;
                  rechazados.push(rechazo);
                  return false;
                }
              });
            } else {
              validarEventosSinodal(eventos, sesion.convocatoriaId, estado);
            }
            eventos = sellarFirmasSinodal(eventos, sesion);
          }
          const resultado = await repo.procesarLoteOutbox(
            sesion.academiaId,
            sesion.sub,
            sesion.rol,
            eventos,
            snapshot,
            { permitirParcial },
          );
          responderJson(
            res,
            200,
            {
              ok: true,
              ...resultado,
              totalRecibidos: eventosCrudos.length,
              rechazados: [...rechazados, ...resultado.rechazados],
            },
            origenPermitidoCors,
          );
        } catch (err) {
          const msg = err instanceof Error ? err.message : String(err);
          if (msg.startsWith('AISLAMIENTO_TENANT:') || msg.startsWith('PERMISO_DENEGADO:')) {
            responderJson(res, 403, { error: msg }, origenPermitidoCors);
            return;
          }
          if (msg.startsWith('CONFLICTO_ID:')) {
            responderJson(res, 409, { error: msg }, origenPermitidoCors);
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
        if (!/^\d{1,15}$/.test(desdeTexto) || !Number.isSafeInteger(desde)) {
          responderJson(
            res,
            400,
            { error: 'El parámetro desde debe ser un número entero mayor o igual a 0.' },
            origenPermitidoCors,
          );
          return;
        }
        const limite = 200;
        // `recepcion=1`: la app nueva también recibe lo de otras computadoras y
        // tablets de recepción. Sin él, igual que antes (la app 1.1.0).
        const incluirRecepcion = urlObj.searchParams.get('recepcion') === '1';
        const cambios = await repo.listarCambiosParaComputadora(sesion.academiaId, desde, limite, {
          incluirRecepcion,
        });
        const ultimaSecuencia = cambios.length > 0 ? cambios[cambios.length - 1].secuencia : desde;
        responderJson(
          res,
          200,
          {
            cambios,
            ultimaSecuencia,
            hayMas: cambios.length === limite,
            identidadServidor: await identidadConComienzo(repo, sesion.academiaId),
            secuenciaActual: await repo.obtenerSecuenciaCambios(sesion.academiaId),
            idEnDesde: await repo.obtenerIdDeCambio(sesion.academiaId, desde),
          },
          origenPermitidoCors,
        );
        return;
      }

      // 4c. Cada aparato de recepción (computadora o tablet) pide su prefijo
      //     para ids y folios. El servidor no repite ninguno en la academia.
      if (req.method === 'POST' && ruta === '/api/v1/aparatos/prefijo') {
        if (!esRolAdministrativo(sesion.rol)) {
          responderJson(
            res,
            403,
            { error: 'Acceso denegado: solo los aparatos de recepción piden prefijo.' },
            origenPermitidoCors,
          );
          return;
        }
        const body = await leerJsonBody(req);
        const sugerido = typeof body.sugerido === 'string' ? body.sugerido.trim().toUpperCase() : '';
        if (!PATRON_PREFIJO_APARATO.test(sugerido)) {
          responderJson(
            res,
            400,
            { error: 'El prefijo sugerido debe tener de 2 a 12 letras o números.' },
            origenPermitidoCors,
          );
          return;
        }
        const prefijo = await repo.reservarPrefijoAparato(
          sesion.academiaId,
          sugerido,
          sesion.sub,
          new Date().toISOString(),
          body.yaLoUsaba === true,
        );
        responderJson(res, 200, { prefijo }, origenPermitidoCors);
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
            snapshot: !estado
              ? null
              : sesion.rol === 'sinodal'
                ? await vistaSinodalAlDia(estado, sesion)
                : filtrarSnapshotPorRol(estado, sesion),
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
              direcciones: opciones.direccionesEnRed?.() ?? [],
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
        } else if (body.tipo === 'dispositivo' && !instructorUsuarioId && !tutorId) {
          const rolDestino =
            sesion.rol === 'dueno' && body.rolDestino === 'dueno'
              ? 'dueno'
              : sesion.rol === 'dueno' || sesion.rol === 'recepcion'
                ? 'recepcion'
                : null;
          if (rolDestino) {
            titular = {
              rol: rolDestino,
              academiaId: sesion.academiaId,
              usuarioId: sesion.sub,
              nombre: sesion.nombre,
            };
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

      // 11. Mi Doyang Familia: el tutor ve y corrige los datos médicos solo de su propio hijo
      if (req.method === 'PATCH' && ruta === '/api/v1/familia/alumnos/salud') {
        if (sesion.rol !== 'tutor' || !sesion.tutorId) {
          responderJson(
            res,
            403,
            { error: 'Solo el padre o tutor puede editar los datos médicos de su hijo.' },
            origenPermitidoCors,
          );
          return;
        }
        const body = await leerJsonBody(req);
        const alumnoId = typeof body.alumnoId === 'string' ? body.alumnoId.trim() : '';
        if (!alumnoId) {
          responderJson(res, 400, { error: 'Falta el alumnoId.' }, origenPermitidoCors);
          return;
        }
        const estado = await repo.obtenerSnapshotAcademia(sesion.academiaId);
        if (!estado || !Array.isArray(estado.alumnos)) {
          responderJson(res, 404, { error: 'Academia sin alumnos.' }, origenPermitidoCors);
          return;
        }
        const copia = { ...(estado as Record<string, unknown>) };
        const alumnos = [...(copia.alumnos as Record<string, unknown>[])];
        const idx = alumnos.findIndex((a) => a.id === alumnoId);
        if (idx < 0 || alumnos[idx].tutorId !== sesion.tutorId) {
          responderJson(
            res,
            403,
            { error: 'No puedes editar los datos médicos de un alumno que no es tu hijo.' },
            origenPermitidoCors,
          );
          return;
        }
        alumnos[idx] = {
          ...alumnos[idx],
          ...(body.tipoSangreOpcional !== undefined
            ? { tipoSangreOpcional: body.tipoSangreOpcional }
            : {}),
          ...(body.tipoSeguroOpcional !== undefined
            ? { tipoSeguroOpcional: body.tipoSeguroOpcional }
            : {}),
          ...(body.numeroSeguroOpcional !== undefined
            ? { numeroSeguroOpcional: body.numeroSeguroOpcional }
            : {}),
          ...(body.alergiasCuidadosOpcional !== undefined
            ? { alergiasCuidadosOpcional: body.alergiasCuidadosOpcional }
            : {}),
          ...(body.diagnosticoOpcional !== undefined
            ? { diagnosticoOpcional: body.diagnosticoOpcional }
            : {}),
          ...(body.infoMedicaImportanteOpcional !== undefined
            ? { infoMedicaImportanteOpcional: body.infoMedicaImportanteOpcional }
            : {}),
        };
        copia.alumnos = alumnos;
        await repo.procesarLoteOutbox(
          sesion.academiaId,
          sesion.sub,
          'dueno',
          [],
          copia,
        );
        responderJson(res, 200, { ok: true, alumno: alumnos[idx] }, origenPermitidoCors);
        return;
      }

      // 12. Generar o renovar QR de inscripción pública de la academia
      if (req.method === 'POST' && ruta === '/api/v1/familia/qr-inscripcion') {
        if (!esRolAdministrativo(sesion.rol)) {
          responderJson(res, 403, { error: 'Acceso denegado.' }, origenPermitidoCors);
          return;
        }
        const estado = await repo.obtenerSnapshotAcademia(sesion.academiaId);
        const copia = { ...((estado ?? {}) as Record<string, unknown>) };
        const nuevoCodigo = `INS-${randomBytes(8).toString('hex').toUpperCase()}`;
        copia.codigoQrInscripcion = nuevoCodigo;
        await repo.procesarLoteOutbox(
          sesion.academiaId,
          sesion.sub,
          sesion.rol,
          [],
          copia,
        );
        responderJson(
          res,
          200,
          { ok: true, codigo: nuevoCodigo, academiaId: sesion.academiaId },
          origenPermitidoCors,
        );
        return;
      }

      // 13. Aprobar o rechazar una inscripción pendiente enviada por QR
      if (
        req.method === 'POST' &&
        ruta === '/api/v1/familia/inscripciones-pendientes/resolver'
      ) {
        if (!esRolAdministrativo(sesion.rol) && sesion.rol !== 'instructor') {
          responderJson(res, 403, { error: 'Acceso denegado.' }, origenPermitidoCors);
          return;
        }
        const body = await leerJsonBody(req);
        const solicitudId =
          typeof body.solicitudId === 'string' ? body.solicitudId.trim() : '';
        const aprobar = body.aprobar === true;
        const grupoIdOpcional =
          typeof body.grupoId === 'string' && body.grupoId.trim()
            ? body.grupoId.trim()
            : null;
        const estado = await repo.obtenerSnapshotAcademia(sesion.academiaId);
        const copia = { ...((estado ?? {}) as Record<string, unknown>) };
        const pendientes = Array.isArray(copia.inscripcionesPendientes)
          ? [...(copia.inscripcionesPendientes as Record<string, unknown>[])]
          : [];
        const sIdx = pendientes.findIndex((p) => p.id === solicitudId);
        if (sIdx < 0) {
          responderJson(
            res,
            404,
            { error: 'Solicitud de inscripción no encontrada.' },
            origenPermitidoCors,
          );
          return;
        }
        const sol = pendientes[sIdx];
        if (aprobar) {
          const tutores = Array.isArray(copia.tutores)
            ? [...(copia.tutores as Record<string, unknown>[])]
            : [];
          const alumnos = Array.isArray(copia.alumnos)
            ? [...(copia.alumnos as Record<string, unknown>[])]
            : [];
          const whatsapp = String(sol.whatsappTutor ?? '');
          let tutor = tutores.find(
            (t) => String(t.whatsapp ?? '').replace(/\D/g, '') === whatsapp,
          );
          if (!tutor) {
            tutor = {
              id: `tut-${randomBytes(5).toString('hex')}`,
              academiaId: sesion.academiaId,
              nombreCompleto: sol.nombreTutor,
              whatsapp,
              whatsappAlternoOpcional: sol.whatsappAlternoOpcional ?? null,
              correoOpcional: sol.correoTutorOpcional ?? null,
              consentimientoTutorAceptado: true,
              avisoPrivacidadAceptado: true,
            };
            tutores.push(tutor);
          }
          const nuevoAlumno = {
            id: `alu-${randomBytes(5).toString('hex')}`,
            academiaId: sesion.academiaId,
            tutorId: tutor.id,
            nombres: sol.nombresAlumno,
            apellidos: sol.apellidosAlumno,
            fechaNacimientoIso: sol.fechaNacimientoIso ?? '2016-01-01',
            rama: sol.rama ?? 'varonil',
            gradoActualId: sol.gradoActualId ?? 'kup-10',
            fechaInicioGradoIso: new Date().toISOString().slice(0, 10),
            clasesEnGradoActual: 0,
            activo: true,
            tipoSangreOpcional: sol.tipoSangreOpcional ?? null,
            tipoSeguroOpcional: sol.tipoSeguroOpcional ?? null,
            numeroSeguroOpcional: sol.numeroSeguroOpcional ?? null,
            alergiasCuidadosOpcional: sol.alergiasCuidadosOpcional ?? null,
            diagnosticoOpcional: sol.diagnosticoOpcional ?? null,
            infoMedicaImportanteOpcional: sol.infoMedicaImportanteOpcional ?? null,
          };
          alumnos.push(nuevoAlumno);
          if (grupoIdOpcional && Array.isArray(copia.gruposAcademia)) {
            const grupos = [...(copia.gruposAcademia as Record<string, unknown>[])];
            const gIdx = grupos.findIndex((g) => g.id === grupoIdOpcional);
            if (gIdx >= 0) {
              const ids = Array.isArray(grupos[gIdx].alumnosIds)
                ? [...(grupos[gIdx].alumnosIds as string[])]
                : [];
              ids.push(String(nuevoAlumno.id));
              grupos[gIdx] = { ...grupos[gIdx], alumnosIds: ids };
              copia.gruposAcademia = grupos;
            }
          }
          copia.tutores = tutores;
          copia.alumnos = alumnos;
        }
        pendientes[sIdx] = {
          ...sol,
          estado: aprobar ? 'aprobada' : 'rechazada',
          resueltaEnIso: new Date().toISOString(),
        };
        copia.inscripcionesPendientes = pendientes;
        await repo.procesarLoteOutbox(
          sesion.academiaId,
          sesion.sub,
          'dueno',
          [],
          copia,
        );
        responderJson(res, 200, { ok: true, aprobada: aprobar }, origenPermitidoCors);
        return;
      }

      responderJson(res, 404, { error: 'Ruta no encontrada.' }, origenPermitidoCors);
    } catch (err) {
      const msg = err instanceof Error ? err.message : 'Error interno';
      if (msg === 'PAYLOAD_DEMASIADO_GRANDE') {
        responderJson(
          res,
          413,
          { error: 'La información es demasiado grande para mandarla de una vez.' },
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
