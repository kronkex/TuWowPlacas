# TuWoW Placas (v0.22)

Addon de *nameplates* para **WotLK 3.3.5a (TuWoW)** inspirado en **Tidy Plates** y **PlateBuffs**, enfocado en servidores Hardcore.

## Características
- Barra de vida con nombre, nivel e indicadores de `ÉLITE`, `RARO` y `PELIGRO`.
- Alertas laterales de amenaza (calaveras).
- Barra de lanzamiento de hechizos (*cast bar*) con ícono.
- Puntos de combo para Pícaro y Druida felino.
- Íconos de debuffs propios con contador de tiempo y acumulaciones.
- Barra secundaria de poder (maná, energía, ira, enfoque o poder rúnico) con ajuste de ancho y grosor.
- Menú dentro del juego (`Opciones → AddOns → TuWoW Placas`, ícono del minimapa o comandos `/twp` / `/tuwowplacas`).

## Instalación
1. Descarga **`TuWoW_Placas_v0.23.zip`** únicamente desde la pestaña **Releases** de este repositorio oficial.
2. Descomprime la carpeta `TuWowPlacas` dentro de `World of Warcraft\Interface\AddOns\`.
3. Verifica que no quede una carpeta duplicada (`TuWowPlacas\TuWowPlacas\`).

## Seguridad y autoría
- Este addon contiene **únicamente** archivos `.toc`, `.lua` y texturas `.tga` (sin `.exe`, `.bat` ni `.dll`).
- Solo guarda ajustes visuales en `TuWowPlacasDB`.
- Autor: **kronkex** (licencia **MIT**).
## Capturas
![Placa en combate](screenshots/placa-combate.png)
![Barra de poder](screenshots/barra-poder.png)

## Novedades en v0.23

- **Filtro estricto de objetivo:** evita que los debuffs se dupliquen en NPCs con el mismo nombre que no son el objetivo actual.
- **Puntos de combo dorados:** indicadores circulares con brillo sobre la barra de vida.
- **Ventana flotante "Otros Objetivos" (multibuff):** rastrea por registro de combate debuffs, *stuns* o venenos activos en otros enemigos distintos al target principal.
  - Se oculta sola cuando no hay auras activas en otros objetivos.
  - Se arrastra con clic izquierdo y guarda su posición en `SavedVariables`.
  - Desde `/twp` puedes activar/desactivar **Ventana Otros Objetivos**, marcar **Bloquear ventana** y usar **Probar / Mover Otros** para colocarla fuera de combate.
- **Configuración estándar por defecto:** texto de vida en **HP** (`cantidad`), ancho `120`, grosor `8`, altura NPC `16`, icono de debuff `42` y transparencia `66%` (puedes volver a este estado con **Restaurar base**).
