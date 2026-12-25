# Tablet y computadora compartiendo datos en la academia

Así se conectan la computadora de recepción y la tablet del sinodal (Galaxy Tab)
dentro de la academia, por el mismo Wi-Fi. No hace falta internet.

## Cómo viajan los datos

```
Computadora (Windows)                Servidor (en la misma computadora)           Tablet del sinodal
──────────────────────               ────────────────────────────────            ──────────────────
sube su estado completo  ─────────►  guarda el estado de la academia
                                     entrega solo su examen           ─────────►  escanea el QR y entra
                                     guarda calificaciones y firmas   ◄─────────  califica y firma (se manda solo cada 15 s)
trae lo que mandó la tablet ◄──────  (cambios en orden, sin repetir)
aplica: suben de grado los aprobados
vuelve a subir su estado ──────────►
```

- La computadora hace esa ida y vuelta sola cada 30 segundos.
- Si la tablet pierde el Wi-Fi, lo calificado se queda guardado en la tablet y
  se manda cuando vuelve la señal. No se pierde nada aunque se cierre la app.
- Quién sube de grado lo decide la computadora (ahí se ve si ya pagaron el examen).

## Configurar una vez

### Con la app instalada en Windows (lo normal)

1. La computadora y la tablet, en el mismo Wi-Fi de la academia (no uno público).
2. No hay que instalar ni escribir nada más: el servidor va dentro de la app y
   crea su propia clave y contraseña.
3. La primera vez que se genere un **QR del sinodal**, la app pide **Permitir
   tablets en este Wi-Fi**. Si Windows pregunta, aceptar solo **redes privadas**.
   Queda recordado en esa computadora.

Los datos se guardan en `%APPDATA%\mi-doyang-by-cupa\datos`. Ahí quedan también
el respaldo (`.bak`) y las copias que se apartan (`.copia-…`).

### Con el servidor aparte (carpeta `backend`)

1. Crear la cuenta de quien administra: `npm run crear-dueno`.
2. Encenderlo para la red: `npm run academia`. Muestra la dirección, por ejemplo
   `http://192.168.1.20:8097`. Sin cuenta creada no arranca.
3. La clave de sesiones se crea sola en `data/clave_sesiones.txt`; no se comparte
   ni se sube al repositorio. También se puede dar en `MI_DOYANG_JWT_SECRET`
   (mínimo 32 caracteres). Ver `.env.example`.
4. En la computadora de recepción: **Conectar servidor**, con esa dirección, correo
   y contraseña. La contraseña no se guarda: se pide al abrir la app.

Si la computadora y el servidor tienen datos distintos, la app pregunta con cuáles
seguir. No se juntan: los que no se elijan quedan en una copia.

## El día del examen

Paso a paso para quien opera: `guia-examen-tablet.md`.

1. En la computadora, **Exámenes y Cintas**: crear el examen con **Nuevo examen**
   (o revisar su fecha), inscribir a los alumnos, acomodar a los
   alumnos en sus bloques y, al imprimir las pegatinas, **Fijar números**. Luego
   **QR del sinodal**, escribir su nombre y **Generar QR**.
2. En la tablet: abrir Mi Doyang, tocar **Sinodal** y apuntar la cámara al QR.
   Si la cámara no abre, se puede pegar el enlace que aparece debajo del QR.
3. El sinodal elige el bloque, califica por fila (5 alumnos en la tablet, 3 o 1 en pantallas chicas) y al
   final toca **Firmar bloque**.
4. En la parte de arriba de la tablet dice cuántos cambios faltan por mandar.
   Al terminar el examen: **Terminar en esta tablet**. Si falta algo por mandar,
   avisa antes de borrar.

El QR solo sirve el día del examen, para ese examen y para una tablet. Si se genera
otro, o se cambia la fecha, el que nadie usó deja de servir. Lo que se
calificó ese día se puede mandar hasta 7 días después. Si el servidor no acepta un
cambio, la tablet lo muestra en **Ver cuáles**. Pasados esos 7 días la tablet intenta
mandar lo que falte y borra el examen si ya no se lo reciben; sin conexión lo
conserva 30 días. Solo borra con la app abierta: antes de que el sinodal se
vaya, toca el ícono de salir (Terminar en esta tablet).

## Pendientes conocidos

- Solo una computadora de recepción por academia: si dos suben al mismo servidor,
  gana la última. No usar dos a la vez.
- Todavía no hay pantalla para retirar el acceso de una tablet perdida.
- Una vez permitidas las tablets, no hay botón para volver a cerrar el servidor.
- `usesCleartextTraffic="true"` en Android: la tablet habla por `http` dentro
  del Wi-Fi. Regresarlo a `false` cuando el servidor tenga HTTPS.
- iPhone: todavía no hay app de iOS. Las familias sí pueden usar el portal web.
- Una sesión de familia dura 180 días y no se puede retirar una por una.
- Celulares de instructores: el pase de lista desde el celular aún no se manda
  por este camino. Antes de activarlo hay que darle a cada celular su propio
  prefijo de ids (como `sin-<dispositivo>-N` del sinodal) para que no choque
  con los de la computadora.
