# Mi Doyang by Cupa

**Qué es:** Sistema integral de administración y operación para academias (dojangs) de Taekwondo, compuesto por una **app de escritorio para Windows** (administración, recepción, caja offline-first e impresión de tickets) vinculada a una **app móvil para Android** (y futuro iOS) para **padres de familia, alumnos e instructores**.

**Para quién:** Dueños de academias de Taekwondo, recepcionistas, instructores (sabonim) y padres de familia en México y Latinoamérica.

**Plataformas:**
- **v1.0 (MVP):** Windows (escritorio: recepción/administración) + Android (móvil: padres de familia e instructores).
- **v1.2:** iOS (iPhone) desde la misma base de código Flutter.

**Estado:** MVP v0.1 funcional en **Windows y Android** (`core/` con 35 pruebas + `app/` con 10 pruebas de widget e integración, ambos con `analyze` limpio y Puerta de Calidad aprobada).

## Módulos principales
1. **Personalización por academia:** logo, colores del dojang, datos de recibo, plan propio de cintas/grados (10.º Geup a Dan y puntas intermedias), horarios y tarifas (mensualidad, recargos, descuento familiar por hermanos).
2. **Alumnos y portal para padres de familia:** una sola cuenta de padre/tutor vinculada a todos sus hijos; consulta de cinta actual, asistencias, costos, avisos y descarga de comprobantes.
3. **Caja, cobros y tickets de comprobante de pago (Offline-first):** cobro de mensualidades, inscripciones, exámenes, equipo y torneos con emisión de ticket foliado con código QR (impresión térmica 58/80 mm en Windows, PDF/imagen para WhatsApp y consulta inmediata en la app del padre).
4. **Avance de grados y exámenes internos:** elegibilidad automática por asistencias/tiempo/pagos, registro interno a examen, evaluación con sinodal y ascenso automático de cinta.
5. **Equipo y tienda del dojang:** catálogo e inventario de doboks, petos, protecciones y cintas con tallas, control de pagos y estatus de entrega.
6. **Registros internos a torneos:** convocatorias, inscripción por modalidad (Kyorugi / Poomsae, peso, cinta), responsiva del tutor, control de cuota y registro de medallas/resultados.

## Cómo ejecutar

### Instaladores listos para distribuir (`instaladores/`)
- **Windows (`.exe` con asistente en español, base SQLite integrada y accesos directos):**
  ```powershell
  $env:NODE_OPTIONS = "--use-system-ca"
  cd escritorio
  npm install
  npm run dist:win
  ```
- **Android (`.apk` de lanzamiento):**
  ```powershell
  cd app
  flutter build apk --release
  ```

### Opción rápida en Windows (doble clic sin instalar)
Ejecuta **`iniciar-mi-doyang.bat`** en la raíz del proyecto: levanta automáticamente el backend local Node.js + SQLite (`127.0.0.1:8097`), sirve la interfaz compilada (`127.0.0.1:8098`) y abre la ventana de escritorio sin barra de navegador.

### Desde PowerShell (desarrollo y pruebas)

```powershell
$env:Path = "C:\src\flutter\bin;" + $env:Path

# Backend propio Node.js / TypeScript (SQLite local + PostgreSQL prod)
cd backend
npm test
npm start

# Motor de dominio (Dart puro)
cd ..\core
dart analyze
dart test

# Aplicación multiplataforma (Windows + Android)
cd ..\app
flutter analyze
flutter test
```

## Documentos
- [Investigación y Precios](docs/research/competencia-precios.md) · [PRD](docs/prd.md) · [Decisiones](docs/decisiones.md) · [Arquitectura](docs/arquitectura.md) · [Diseño](docs/diseno.md) · [Privacidad](docs/privacidad.md) · [Riesgos](docs/riesgos.md) · [Bugs](docs/bugs.md)
- Legal: [Aviso de Privacidad Integral](legal/aviso-privacidad-integral.md) · [Aviso Simplificado](legal/aviso-privacidad-simplificado.md) · [Términos y Contrato de Encargo](legal/terminos.md)
