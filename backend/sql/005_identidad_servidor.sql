-- Identidad de esta base de datos.
--  * Si la base se vuelve a crear, la identidad cambia y la computadora sabe que
--    tiene que pedir los cambios desde el principio (la numeración empieza de nuevo).

CREATE TABLE IF NOT EXISTS ajustes_servidor (
  clave TEXT PRIMARY KEY,
  valor TEXT NOT NULL
);

INSERT INTO ajustes_servidor (clave, valor)
VALUES ('identidad', gen_random_uuid()::text)
ON CONFLICT (clave) DO NOTHING;
