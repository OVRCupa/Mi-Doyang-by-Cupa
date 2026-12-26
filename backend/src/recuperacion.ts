// Código de recuperación del dueño: un solo uso y al azar (125 bits), para
// guardarlo en papel. En la base solo queda su huella.
import { createHash, randomBytes } from 'node:crypto';

const LETRAS = '0123456789ABCDEFGHJKMNPQRSTVWXYZ';

export function nuevoCodigoRecuperacion(): string {
  const letras = [...randomBytes(25)].map((b) => LETRAS[b & 31]).join('');
  return letras.match(/.{5}/g)!.join('-');
}

/** Acepta minúsculas, espacios y las letras que se confunden al copiarlo a mano. */
export function huellaCodigoRecuperacion(codigo: string): string | null {
  const limpio = codigo
    .toUpperCase()
    .replace(/[^0-9A-Z]/g, '')
    .replace(/O/g, '0')
    .replace(/[IL]/g, '1');
  return limpio.length === 25 ? createHash('sha256').update(limpio).digest('hex') : null;
}
