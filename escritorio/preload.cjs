// Lo único que la interfaz puede pedirle a la app de Windows. Cada llamada se
// vuelve a revisar en main.mjs.
const { contextBridge, ipcRenderer } = require('electron');

contextBridge.exposeInMainWorld('miDoyangLocal', {
  leer: (nombre) => ipcRenderer.invoke('datos:leer', nombre),
  guardar: (nombre, texto) => ipcRenderer.invoke('datos:guardar', nombre, texto),
  borrar: (nombre) => ipcRenderer.invoke('datos:borrar', nombre),
  apartarCopia: (nombre) => ipcRenderer.invoke('datos:copia', nombre),
  conexion: () => ipcRenderer.invoke('servidor:conexion'),
  permitirTablets: () => ipcRenderer.invoke('servidor:permitir-tablets'),
});
