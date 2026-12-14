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
