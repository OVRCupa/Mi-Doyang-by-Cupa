-- Prefijo de cada aparato de recepción (computadora o tablet).
--  * Con él arma los ids y folios de lo que cobra o registra sin internet, así
--    dos aparatos nunca emiten el mismo folio.
--  * El servidor lo reparte: ningún prefijo se repite dentro de una academia.

CREATE TABLE IF NOT EXISTS prefijos_aparatos (
  academia_id TEXT NOT NULL REFERENCES academias(id) ON DELETE CASCADE,
  prefijo TEXT NOT NULL,
  usuario_id TEXT NOT NULL,
  creado_en_iso TEXT NOT NULL,
  PRIMARY KEY (academia_id, prefijo)
);
