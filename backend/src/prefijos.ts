// Reparto de prefijos: lo usan el servidor local y el Worker de la nube.

/** Prefijos válidos para un aparato: 2 a 12 letras mayúsculas o números. */
export const PATRON_PREFIJO_APARATO = /^[A-Z0-9]{2,12}$/;

/**
 * En qué orden se prueban los prefijos: primero el sugerido y luego la misma
 * base con 1, 2, 3… (`CAJA1` → `CAJA2`; `TAB1` → `TAB2`).
 */
export function candidatosPrefijo(sugerido: string): string[] {
  const limpio = sugerido.trim().toUpperCase();
  const base = (limpio.replace(/\d+$/, '') || 'CAJA').slice(0, 9);
  const lista = PATRON_PREFIJO_APARATO.test(limpio) ? [limpio] : [];
  for (let n = 1; n <= 999; n++) {
    const p = `${base}${n}`;
    if (p !== limpio && PATRON_PREFIJO_APARATO.test(p)) lista.push(p);
  }
  return lista;
}
