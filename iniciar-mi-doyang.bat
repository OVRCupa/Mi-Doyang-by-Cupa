@echo off
chcp 65001 >nul
setlocal
title Lanzador Mi Doyang by Cupa

set "ROOT=%~dp0"
set "PATH=C:\src\flutter\bin;%PATH%"

echo ==================================================
echo   MI DOYANG BY CUPA - Inicio en Escritorio
echo ==================================================

if not exist "%ROOT%app\build\web\index.html" (
    echo [1/3] Compilando interfaz de escritorio por primera vez...
    pushd "%ROOT%app"
    call flutter build web --release --pwa-strategy=none
    popd
) else (
    echo [1/3] Interfaz compilada lista.
)

netstat -ano | findstr /R /C:":8097 .*LISTENING" >nul
if errorlevel 1 (
    echo [2/3] Iniciando servidor local Node.js + SQLite en 127.0.0.1:8097...
    start "Mi Doyang API (8097)" /min cmd /c "cd /d "%ROOT%backend" && node src/server.ts"
) else (
    echo [2/3] Servidor API (8097) ya se encuentra en ejecucion.
)

netstat -ano | findstr /R /C:":8098 .*LISTENING" >nul
if errorlevel 1 (
    echo [3/3] Iniciando servidor de interfaz en 127.0.0.1:8098...
    start "Mi Doyang UI (8098)" /min cmd /c "python -m http.server 8098 --bind 127.0.0.1 --directory "%ROOT%app\build\web""
    timeout /t 2 /nobreak >nul
) else (
    echo [3/3] Servidor de interfaz (8098) ya se encuentra en ejecucion.
)

where msedge >nul 2>nul
if %errorlevel%==0 (
    start "" msedge --app=http://127.0.0.1:8098
) else (
    start "" http://127.0.0.1:8098
)

echo.
echo Listo. La ventana de Mi Doyang by Cupa se ha abierto.
endlocal
