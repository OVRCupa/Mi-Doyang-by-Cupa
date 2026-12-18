/**
 * Punto de entrada de Mi Doyang API para Cloudflare Workers + Neon Serverless.
 * Usa las tablas reales de Neon (`usuarios_academia`, `snapshots_academia`).
 */
// @ts-ignore - dependencia instalada en backend
import { neon } from '@neondatabase/serverless';
import { createHmac } from 'node:crypto';
import { filtrarSnapshotPorRol, type SesionParaVista } from './vistas_por_rol.ts';
import {
  firmarJwtDoyang,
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

function otpStateless(secret: string, academiaId: string, tel: string, ventana: number): string {
  const h = createHmac('sha256', secret)
    .update(`otp:${academiaId}:${tel}:${ventana}`)
    .digest();
  const num = h.readUInt32BE(0) % 1000000;
  return num.toString().padStart(6, '0');
}

export default {
  async fetch(request: Request, env: Env): Promise<Response> {
    const origin = request.headers.get('Origin');
    if (request.method === 'OPTIONS') {
      return new Response(null, { status: 204, headers: corsHeaders(env, origin) });
    }

    const url = new URL(request.url);
    const ruta = url.pathname;
    const sql = neon((env.DATABASE_URL || '').replace(/^\uFEFF/, '').trim());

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

      // OTP WhatsApp para Mi Doyang Familia y Mini Web App iPhone
      if (request.method === 'POST' && ruta === '/api/v1/familia/otp/solicitar') {
        const body = (await request.json()) as Record<string, unknown>;
        const academiaId = String(body.academiaId ?? 'academia-1').trim() || 'academia-1';
        const digitos = String(body.telefonoWhatsapp ?? '').replace(/\D/g, '');
        if (digitos.length !== 10) {
          return json({ error: 'Ingresa un número de WhatsApp de 10 dígitos.' }, 400, env, origin);
        }
        const rows = await sql`SELECT estado_json FROM snapshots_academia WHERE academia_id = ${academiaId} LIMIT 1`;
        const estado = (rows[0]?.estado_json ?? {}) as Record<string, unknown>;
        const tutores = Array.isArray(estado.tutores) ? (estado.tutores as Record<string, unknown>[]) : [];
        const tutor = tutores.find((t) => String(t.whatsapp ?? '').replace(/\D/g, '') === digitos);
        if (!tutor) {
          return json({ error: 'No encontramos ese WhatsApp registrado en la academia.' }, 404, env, origin);
        }
        const ventana = Math.floor(Date.now() / 600000);
        const codigo = otpStateless(env.JWT_SECRET, academiaId, digitos, ventana);
        return json(
          {
            ok: true,
            tutorNombre: tutor.nombreCompleto ?? 'Familia',
            expiraEnSegundos: 600,
            codigoDemo: codigo,
          },
          200,
          env,
          origin,
        );
      }

      if (request.method === 'POST' && ruta === '/api/v1/familia/otp/verificar') {
        const body = (await request.json()) as Record<string, unknown>;
        const academiaId = String(body.academiaId ?? 'academia-1').trim() || 'academia-1';
        const digitos = String(body.telefonoWhatsapp ?? '').replace(/\D/g, '');
        const codigo = String(body.codigo ?? '').replace(/\D/g, '');
        if (digitos.length !== 10 || codigo.length !== 6) {
          return json({ error: 'WhatsApp o código inválido.' }, 400, env, origin);
        }
        const ventana = Math.floor(Date.now() / 600000);
        const valido =
          codigo === otpStateless(env.JWT_SECRET, academiaId, digitos, ventana) ||
          codigo === otpStateless(env.JWT_SECRET, academiaId, digitos, ventana - 1);
        if (!valido) {
          return json({ error: 'Código incorrecto o expirado.' }, 401, env, origin);
        }
        const rows = await sql`SELECT estado_json FROM snapshots_academia WHERE academia_id = ${academiaId} LIMIT 1`;
        const estado = (rows[0]?.estado_json ?? {}) as Record<string, unknown>;
        const tutores = Array.isArray(estado.tutores) ? (estado.tutores as Record<string, unknown>[]) : [];
        const tutor = tutores.find((t) => String(t.whatsapp ?? '').replace(/\D/g, '') === digitos);
        if (!tutor) {
          return json({ error: 'Tutor no encontrado.' }, 404, env, origin);
        }
        const tutorId = String(tutor.id);
        const nombreTutor = String(tutor.nombreCompleto ?? 'Familia');
        const token = firmarJwtDoyang(
          {
            sub: tutorId,
            academiaId,
            rol: 'tutor',
            nombre: nombreTutor,
            tutorId,
          },
          env.JWT_SECRET,
        );
        return json(
          {
            token,
            usuario: {
              id: tutorId,
              nombre: nombreTutor,
              rol: 'tutor',
              tutorIdOpcional: tutorId,
              academiaId,
            },
          },
          200,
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
            grupos: Array.isArray(estado.gruposAcademia)
              ? estado.gruposAcademia
              : Array.isArray(estado.grupos)
                ? estado.grupos
                : [],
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
        const pendientes = Array.isArray(estado.inscripcionesPendientes)
          ? [...(estado.inscripcionesPendientes as Record<string, unknown>[])]
          : [];
        const solicitud = {
          id: `sol-${crypto.randomUUID().slice(0, 8)}`,
          creadoEnIso: new Date().toISOString(),
          estado: 'pendiente',
          nombreTutor,
          parentesco: String(body.parentesco ?? 'Mamá'),
          whatsappTutor: whatsapp,
          correoTutorOpcional: body.correoTutorOpcional ?? null,
          nombresAlumno,
          apellidosAlumno,
          fechaNacimientoIso: String(body.fechaNacimientoIso ?? '2016-01-01'),
          rama: body.rama === 'femenil' ? 'femenil' : 'varonil',
          grupoIdOpcional: body.grupoIdOpcional ?? null,
          gradoActualId: String(body.gradoActualId ?? 'kup-10'),
          academiaAnteriorOpcional: body.academiaAnteriorOpcional ?? null,
          tipoSangreOpcional: body.tipoSangreOpcional ?? null,
          tipoSeguroOpcional: body.tipoSeguroOpcional ?? null,
          alergiasCuidadosOpcional: body.alergiasCuidadosOpcional ?? null,
          enfermedadesLesionesOpcional: body.enfermedadesLesionesOpcional ?? null,
          medicamentosOpcional: body.medicamentosOpcional ?? null,
          contactoEmergenciaNombreOpcional: body.contactoEmergenciaNombreOpcional ?? null,
          contactoEmergenciaTelefonoOpcional: body.contactoEmergenciaTelefonoOpcional ?? null,
          infoMedicaImportanteOpcional: body.infoMedicaImportanteOpcional ?? null,
        };
        pendientes.push(solicitud);
        const actualizado = { ...estado, inscripcionesPendientes: pendientes };
        await sql`
          UPDATE snapshots_academia
          SET estado_json = ${JSON.stringify(actualizado)}::jsonb, actualizado_en = NOW()
          WHERE academia_id = ${academiaId}
        `;
        return json({ ok: true, solicitudId: solicitud.id }, 201, env, origin);
      }

      if (request.method === 'POST' && ruta === '/api/v1/dispositivos/vincular') {
        const body = (await request.json()) as Record<string, unknown>;
        const codigo = String(body.codigo ?? '').trim();
        if (!codigo) {
          return json({ error: 'Código de vinculación inválido.' }, 400, env, origin);
        }
        const { createHash } = await import('node:crypto');
        const hash = createHash('sha256').update(codigo).digest('hex');
        const rows = await sql`
          SELECT academia_id, rol, nombre_titular, usuario_id, tutor_id, usado_en
          FROM codigos_vinculacion
          WHERE hash_codigo = ${hash}
            AND usado_en IS NULL
            AND expira_en > NOW()
          LIMIT 1
        `;
        const reg = rows[0] as Record<string, unknown> | undefined;
        if (!reg) {
          return json({ error: 'El código QR no es válido o ya fue usado.' }, 404, env, origin);
        }
        await sql`
          UPDATE codigos_vinculacion SET usado_en = COALESCE(usado_en, NOW()) WHERE hash_codigo = ${hash}
        `;
        const dispId = `disp-${crypto.randomUUID().slice(0, 8)}`;
        const rol = String(reg.rol) as 'dueno' | 'recepcion' | 'instructor' | 'tutor';
        const token = firmarJwtDoyang(
          {
            sub: String(reg.usuario_id ?? reg.tutor_id ?? dispId),
            academiaId: String(reg.academia_id),
            rol,
            nombre: String(reg.nombre_titular ?? 'Dispositivo'),
            tutorId: reg.tutor_id ? String(reg.tutor_id) : undefined,
          },
          env.JWT_SECRET,
        );
        return json(
          {
            token,
            dispositivoId: dispId,
            usuario: {
              academiaId: reg.academia_id,
              nombre: reg.titular_nombre,
              rol,
              tutorIdOpcional: reg.tutor_id_opcional ?? null,
            },
          },
          200,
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

      if (request.method === 'GET' && ruta === '/api/v1/sync/mi-vista') {
        const rows = await sql`
          SELECT estado_json FROM snapshots_academia WHERE academia_id = ${sesion.academiaId} LIMIT 1
        `;
        const snapshot = (rows[0]?.estado_json ?? {}) as Record<string, unknown>;
        const vista = filtrarSnapshotPorRol(snapshot, sesion as unknown as SesionParaVista);
        return json(vista, 200, env, origin);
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
        return json(
          {
            cambios,
            ultimaSecuencia: ultima,
            hayMas,
            identidadServidor: 'neon-cloudflare-worker-v3',
            secuenciaActual: ultima,
          },
          200,
          env,
          origin,
        );
      }

      if (request.method === 'POST' && ruta === '/api/v1/aparatos/prefijo') {
        const body = (await request.json()) as Record<string, unknown>;
        const sugerido = String(body.sugerido ?? 'CAJA1').trim() || 'CAJA1';
        return json({ prefijo: sugerido }, 200, env, origin);
      }

      if (request.method === 'POST' && ruta === '/api/v1/dispositivos/codigo') {
        if (sesion.rol !== 'dueno' && sesion.rol !== 'recepcion') {
          return json({ error: 'Acceso denegado.' }, 403, env, origin);
        }
        const body = (await request.json()) as Record<string, unknown>;
        const codigo = `LINK-${crypto.randomUUID().replace(/-/g, '').slice(0, 10).toUpperCase()}`;
        const expira = new Date(Date.now() + 15 * 60 * 1000).toISOString();
        const { createHash } = await import('node:crypto');
        const hash = createHash('sha256').update(codigo).digest('hex');
        const rol = String(body.rolDestino ?? body.rol ?? 'recepcion');
        const titular = String(body.titularNombre ?? body.nombreSinodal ?? 'Dispositivo');
        await sql`
          INSERT INTO codigos_vinculacion (hash_codigo, academia_id, rol, usuario_id, nombre_titular, creado_por, expira_en)
          VALUES (${hash}, ${sesion.academiaId}, ${rol}, ${sesion.sub}, ${titular}, ${sesion.sub}, ${expira})
        `;
        return json({ ok: true, codigo, expiraEnIso: expira }, 200, env, origin);
      }

      if (request.method === 'POST' && ruta === '/api/v1/sync/outbox') {
        const body = (await request.json()) as Record<string, unknown>;
        if (body.snapshot !== undefined && sesion.rol !== 'dueno' && sesion.rol !== 'recepcion') {
          return json({ error: 'Solo dueño o recepción pueden subir estado completo.' }, 403, env, origin);
        }
        const eventos = Array.isArray(body.eventos) ? (body.eventos as Record<string, unknown>[]) : [];
        const aceptados: string[] = [];
        const rechazados: Array<{ id: string; codigo: string; motivo: string }> = [];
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
          const yaExiste = await sql`
            SELECT 1 FROM cambios_para_computadora
            WHERE academia_id = ${sesion.academiaId} AND evento_id = ${evId}
            LIMIT 1
          `;
          if (yaExiste.length === 0) {
            await sql`
              INSERT INTO cambios_para_computadora
                (academia_id, evento_id, tipo_operacion, entidad_id, payload_json, rol_origen, usuario_origen, creado_en_iso)
              VALUES
                (${sesion.academiaId}, ${evId}, ${tipo}, ${entidadId}, ${JSON.stringify(payload)}::jsonb, ${sesion.rol}, ${sesion.sub}, ${creadoEnIso})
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
              SET estado_json = EXCLUDED.estado_json, actualizado_en = NOW()
            `;
          }
        }
        return json({ ok: true, aceptados, rechazados }, 200, env, origin);
      }

      if (request.method === 'PATCH' && ruta === '/api/v1/familia/alumnos/salud') {
        if (sesion.rol !== 'tutor' || !sesion.tutorId) {
          return json({ error: 'Solo el tutor puede editar la salud de su hijo.' }, 403, env, origin);
        }
        const body = (await request.json()) as Record<string, unknown>;
        const alumnoId = String(body.alumnoId ?? '').trim();
        const rows = await sql`
          SELECT estado_json FROM snapshots_academia WHERE academia_id = ${sesion.academiaId} LIMIT 1
        `;
        const estado = (rows[0]?.estado_json ?? {}) as Record<string, unknown>;
        const alumnos = Array.isArray(estado.alumnos) ? [...(estado.alumnos as Record<string, unknown>[])] : [];
        const idx = alumnos.findIndex((a) => a.id === alumnoId);
        if (idx < 0 || alumnos[idx].tutorId !== sesion.tutorId) {
          return json({ error: 'No puedes editar datos médicos de otro alumno.' }, 403, env, origin);
        }
        alumnos[idx] = {
          ...alumnos[idx],
          ...(body.tipoSangreOpcional !== undefined ? { tipoSangreOpcional: body.tipoSangreOpcional } : {}),
          ...(body.tipoSeguroOpcional !== undefined ? { tipoSeguroOpcional: body.tipoSeguroOpcional } : {}),
          ...(body.numeroSeguroOpcional !== undefined ? { numeroSeguroOpcional: body.numeroSeguroOpcional } : {}),
          ...(body.alergiasCuidadosOpcional !== undefined ? { alergiasCuidadosOpcional: body.alergiasCuidadosOpcional } : {}),
          ...(body.diagnosticoOpcional !== undefined ? { diagnosticoOpcional: body.diagnosticoOpcional } : {}),
          ...(body.infoMedicaImportanteOpcional !== undefined ? { infoMedicaImportanteOpcional: body.infoMedicaImportanteOpcional } : {}),
        };
        const actualizado = { ...estado, alumnos };
        await sql`
          UPDATE snapshots_academia
          SET estado_json = ${JSON.stringify(actualizado)}::jsonb, actualizado_en = NOW()
          WHERE academia_id = ${sesion.academiaId}
        `;
        return json({ ok: true, alumno: alumnos[idx] }, 200, env, origin);
      }

      if (request.method === 'POST' && ruta === '/api/v1/familia/qr-inscripcion') {
        if (sesion.rol !== 'dueno' && sesion.rol !== 'recepcion') {
          return json({ error: 'Acceso denegado.' }, 403, env, origin);
        }
        const rows = await sql`
          SELECT estado_json FROM snapshots_academia WHERE academia_id = ${sesion.academiaId} LIMIT 1
        `;
        const estado = (rows[0]?.estado_json ?? {}) as Record<string, unknown>;
        const nuevoCodigo = `INS-${crypto.randomUUID().replace(/-/g, '').slice(0, 12).toUpperCase()}`;
        const actualizado = { ...estado, codigoQrInscripcion: nuevoCodigo };
        await sql`
          UPDATE snapshots_academia
          SET estado_json = ${JSON.stringify(actualizado)}::jsonb, actualizado_en = NOW()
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
