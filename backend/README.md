# Backend Propio · Mi Doyang by Cupa (`backend/`)

Servidor API multi-tenant en **Node.js (`>=22.16` / `v24`) + TypeScript**, homologado con la arquitectura de `OVR-CUPA-V2`:
- **Persistencia dual (`src/persistence.ts`):**
  - **Desarrollo / Pruebas / Caja local:** `RepositorioSqliteDoyang` sobre `node:sqlite` nativo (`WAL`, llaves foráneas y transacciones `BEGIN IMMEDIATE ... COMMIT` sin dependencias externas).
  - **Producción multi-academia:** `RepositorioPostgresDoyang` sobre **PostgreSQL** (`sql/001_esquema_postgres.sql`).
- **Seguridad y cumplimiento:**
  - Tokens JWT `HS256` + hash de contraseñas `scrypt` con comparación en tiempo constante (`timingSafeEqual`).
  - Aislamiento estricto por `academia_id` (`403 Forbidden` ante cualquier intento de cruce entre academias).
  - Control de permisos por rol (`dueno`, `recepcion`, `instructor`, `tutor`).
  - Bloqueo en servidor contra números de tarjeta bancaria PAN (13 a 19 dígitos) o códigos CVV (`400 Bad Request`).
  - Cola `outbox` idempotente (`eventos_outbox_procesados`).

## Comandos rápidos

```powershell
cd backend
# Ejecutar suite de pruebas de integración (SQLite en memoria)
npm test

# Levantar servidor local en http://127.0.0.1:8097
npm start

# Crear (o cambiar la contraseña de) la cuenta de quien administra
npm run crear-dueno

# Servidor para la red de la academia (tablets)
npm run academia
```

En red no hay cuentas de demostración y hace falta haber creado la cuenta de dueño.
La clave de sesiones se crea sola en `data/clave_sesiones.txt`. Variables disponibles:
`.env.example`. Guía completa: `../docs/red-de-la-academia.md`.

## Servidor central en la nube (Postgres)

El mismo servidor sirve para la nube con `MI_DOYANG_DB_ENGINE=postgres`. Al arrancar
aplica solo las migraciones de `sql/` que falten (con candado, por si arrancan dos a la vez)
y no atiende hasta que haya una cuenta de dueño.

Variables obligatorias en la nube:

| Variable | Valor |
| --- | --- |
| `DATABASE_URL` | `postgresql://usuario:clave@servidor:5432/mi_doyang` |
| `MI_DOYANG_DB_ENGINE` | `postgres` |
| `MI_DOYANG_JWT_SECRET` | Clave propia de al menos 32 caracteres. Con Postgres es obligatoria: el disco de la nube se borra al reiniciar. |
| `MI_DOYANG_HOST` | `0.0.0.0` |
| `MI_DOYANG_PROXIES_CONFIANZA` | `1` si el alojamiento pone un proxy delante (casi siempre). Sin esto, todos los aparatos parecen venir de la misma dirección y quien prueba contraseñas bloquea a los demás. |
| `PORT` o `MI_DOYANG_PORT` | El puerto que dé el alojamiento. |

Pasos:

```bash
cd backend
npm ci --omit=dev
npm run migrar        # opcional: el servidor también migra al arrancar
npm run crear-dueno   # una vez por academia
npm start
```

Con Docker: `docker build -t mi-doyang-api backend/` y correr la imagen con las variables de arriba.

Pruebas contra un Postgres real (además de SQLite):

```bash
MI_DOYANG_TEST_DATABASE_URL=postgresql://usuario@127.0.0.1:5432/pruebas npm test
```

Cada prueba crea su propio esquema y lo borra al terminar.

### Prueba gratis: Render + Neon

Para probar en una academia sin pagar: el servidor en Render (plan gratis) y la base en Neon (plan gratis, 1 GB, no vence).

1. En [Neon](https://neon.com), crea un proyecto y copia su dato de conexión (empieza con `postgresql://` y termina en `?sslmode=require`).
2. En [Render](https://render.com), conecta GitHub y elige **New > Blueprint** con este repositorio. Render lee `render.yaml`, crea la clave de sesiones sola y te pide `DATABASE_URL`: pega ahí el dato de Neon.
3. La cuenta de dueño se crea desde la computadora, porque el plan gratis de Render no da consola. En `backend/.env` pon `MI_DOYANG_DB_ENGINE=postgres`, el mismo `DATABASE_URL` y cualquier `MI_DOYANG_JWT_SECRET` de 32 caracteres o más; luego `npm run crear-dueno`. Borra `DATABASE_URL` del `.env` al terminar.
4. Abre `https://<tu-servicio>.onrender.com/api/v1/health`: debe decir `"motor":"postgres"`.

Límites del plan gratis: Render apaga el servidor tras 15 minutos sin uso y tarda cerca de 1 minuto en despertar; Neon no hace respaldos programados.
