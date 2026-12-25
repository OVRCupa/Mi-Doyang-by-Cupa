import { createHmac, randomBytes, scryptSync, timingSafeEqual } from 'node:crypto';

export type RolUsuarioDoyang = 'dueno' | 'recepcion' | 'instructor' | 'tutor' | 'sinodal';

export interface ClaimsSesionDoyang {
  sub: string;
  academiaId: string;
  rol: RolUsuarioDoyang;
  nombre: string;
  tutorId?: string;
  /** Solo en sesiones de celular de instructor vinculado por QR. */
  dispositivoId?: string;
  /** Solo en la tablet del sinodal: el único examen que puede ver y calificar. */
  convocatoriaId?: string;
  iat: number;
  exp: number;
}

function base64UrlEncode(input: Buffer | string): string {
  const buf = typeof input === 'string' ? Buffer.from(input, 'utf8') : input;
  return buf
    .toString('base64')
    .replace(/\+/g, '-')
    .replace(/\//g, '_')
    .replace(/=+$/g, '');
}

function base64UrlDecode(input: string): Buffer {
  const normalizado = input.replace(/-/g, '+').replace(/_/g, '/');
  const pad = (4 - (normalizado.length % 4)) % 4;
  return Buffer.from(normalizado + '='.repeat(pad), 'base64');
}

export function hashPasswordScrypt(password: string): string {
  const salt = randomBytes(16).toString('hex');
  const derivado = scryptSync(password, salt, 64).toString('hex');
  return `scrypt$${salt}$${derivado}`;
}

export function verificarPasswordScrypt(password: string, almacenado: string): boolean {
  const partes = almacenado.split('$');
  if (partes.length !== 3 || partes[0] !== 'scrypt') {
    return false;
  }
  const [, salt, hexEsperado] = partes;
  const esperado = Buffer.from(hexEsperado, 'hex');
  const calculado = scryptSync(password, salt, esperado.length);
  return timingSafeEqual(esperado, calculado);
}

export function firmarJwtDoyang(
  payload: Omit<ClaimsSesionDoyang, 'iat' | 'exp'>,
  secreto: string,
  duracionSegundos = 60 * 60 * 12,
  emitidoEnS = Math.floor(Date.now() / 1000),
): string {
  if (!secreto || secreto.length < 16) {
    throw new Error('El secreto JWT debe tener al menos 16 caracteres.');
  }
  const ahora = emitidoEnS;
  const cuerpo: ClaimsSesionDoyang = {
    ...payload,
    iat: ahora,
    exp: ahora + duracionSegundos,
  };
  const headerB64 = base64UrlEncode(JSON.stringify({ alg: 'HS256', typ: 'JWT' }));
  const payloadB64 = base64UrlEncode(JSON.stringify(cuerpo));
  const firma = createHmac('sha256', secreto)
    .update(`${headerB64}.${payloadB64}`)
    .digest();
  return `${headerB64}.${payloadB64}.${base64UrlEncode(firma)}`;
}

export function verificarJwtDoyang(token: string, secreto: string): ClaimsSesionDoyang | null {
  const partes = token.split('.');
  if (partes.length !== 3) {
    return null;
  }
  const [headerB64, payloadB64, firmaB64] = partes;
  const firmaEsperada = createHmac('sha256', secreto)
    .update(`${headerB64}.${payloadB64}`)
    .digest();
  const firmaRecibida = base64UrlDecode(firmaB64);
  if (
    firmaRecibida.length !== firmaEsperada.length ||
    !timingSafeEqual(firmaEsperada, firmaRecibida)
  ) {
    return null;
  }
  try {
    const claims = JSON.parse(base64UrlDecode(payloadB64).toString('utf8')) as ClaimsSesionDoyang;
    const ahora = Math.floor(Date.now() / 1000);
    if (typeof claims.exp !== 'number' || claims.exp < ahora) {
      return null;
    }
    if (!claims.sub || !claims.academiaId || !claims.rol) {
      return null;
    }
    return claims;
  } catch {
    return null;
  }
}
