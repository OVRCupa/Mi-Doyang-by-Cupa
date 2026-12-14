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

1. **Mismo Wi-Fi:** la computadora y la tablet en la misma red.
2. **Servidor en la computadora:** en la carpeta `backend`, abrir una terminal y correr

   ```
   npm run academia
   ```

   Muestra una línea como `Dirección para la app y las tablets: http://192.168.1.20:8097`.
   Esa es la dirección que se usa en los pasos siguientes.
3. **Clave propia del servidor:** antes de usarlo con datos reales, poner una
   clave larga en la variable `MI_DOYANG_JWT_SECRET`. Si no, el servidor avisa
   que está usando la clave de desarrollo.
4. **Firewall de Windows:** la primera vez que corre, Windows pregunta si deja
   pasar a Node.js. Aceptar para **redes privadas**. (Puerto 8097.)
5. **Abrir Mi Doyang en la computadora con esa dirección:**

   ```
   flutter run -d windows --dart-define=MI_DOYANG_API_URL=http://192.168.1.20:8097
   ```

   Con esa dirección, la computadora sincroniza sola y el QR del sinodal sale bien.
   Si se abre sin ella, el QR apunta a `127.0.0.1` y la app avisa que la tablet
   no podrá entrar.
6. **App en la tablet:** compilar para Android (por ejemplo `flutter run -d <tablet>`).
   La primera vez pide permiso de la cámara.

## El día del examen

1. En la computadora: **Exámenes y Cintas → QR del sinodal**, escribir el nombre
   del sinodal y **Generar QR**.
2. En la tablet: abrir Mi Doyang, tocar **Sinodal** y apuntar la cámara al QR.
   Si la cámara no abre, se puede pegar el enlace que aparece debajo del QR.
3. El sinodal elige el bloque, califica por fila (deslizando de 5 en 5) y al
   final toca **Firmar bloque**.
4. En la parte de arriba de la tablet dice cuántos cambios faltan por mandar.
   Al terminar el examen: **Terminar en esta tablet** (solo deja salir cuando
   ya se mandó todo).

El QR solo sirve el día del examen, para ese examen y una sola vez.

## Pendientes conocidos

- `usesCleartextTraffic="true"` en Android: la tablet habla por `http` dentro
  del Wi-Fi. Regresarlo a `false` cuando el servidor tenga HTTPS.
- iPhone: todavía no hay app de iOS.
- Celulares de instructores: el pase de lista desde el celular aún no se manda
  por este camino. Antes de activarlo hay que darle a cada celular su propio
  prefijo de ids (como `sin-<dispositivo>-N` del sinodal) para que no choque
  con los de la computadora.
