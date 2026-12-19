# Delta Suite — Blade Ball (`v1.0`)

Script modular compacto en Luau para **Blade Ball** con UI táctica Obsidian (`472 x 396`), motor predictivo cuadrático de alta precisión (**Auto Parry**, **Auto Spam / Clash**, **Aim & Curve Control**, **Auto Ability**, **Parry Ring Visualizer** y **Player ESP**).

## Ejecución rápida (Loadstring)

```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/jakrjone123/DeltaSuite-BladeBall/main/BladeBall.luau"))()
```

Con cargador (`loader.luau`):

```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/jakrjone123/DeltaSuite-BladeBall/main/loader.luau"))()
```

## Características principales

- **UI táctica compacta estilo Obsidian (`472 x 396`)**
  - Tema oscuro translúcido arrastrable con 3 pestañas (`Parry`, `Curve`, `Visuals`), lectura de FPS / ping en cabecera, barra de telemetría en tiempo real (`Speed`, `TTI`, `SPAM`), tecla `RightControl` para ocultar y botón `Unload Script`.
- **Auto Parry de precisión matemática (`solveQuadraticTTI` + Mediana Ping + Anti-Curve)**
  - Descubrimiento automático del remoto de parry (`ParryAttempt`, `ParryButtonPress`, aprendizaje pasivo por `__namecall` sin `OP_NAMECALL`) con método configurable (`Auto`, `Remote`, `Keypress F`).
  - Ecuación cuadrática de impacto (`0.5·a·t² + v·t - d = 0`) con fusión `AssemblyLinearVelocity` + `zoomies` + desplazamiento, filtro de mediana de 3 muestras en ping y verificación de punto de aproximación más cercano (`CPA`) para filtrar curvas falsas sin fallar bolas rápidas ni re-parries.
- **Auto Spam / Clash inteligente**
  - Detección automática de duelos a corta distancia mediante historial de deflexiones + distancia dinámica por velocidad (`15 – 60 Hz`), además de activación manual configurable (`X`).
- **Aim & Curve Control (`Silent Remote` o `Smooth Flick`)**
  - 8 estilos de trayectoria (`Smart Curve`, `Straight`, `High Up`, `Down`, `Left`, `Right`, `Backwards`, `Random`), selección de objetivo (`Closest`, `Crosshair`, `Farthest`), fuerza y elevación ajustables sin sacudir tu cámara en modo `Silent Remote`.
- **Auto Ability, Follow Ball y Visuals**
  - Rescate automático de emergencia (`Emergency`) o agresivo (`Aggressive`), seguimiento inteligente de bola que cede al usar `W/A/S/D`, anillo 3D de rango de parry dinámico (`Parry Range Ring`), línea de trayectoria + punto de impacto, telemetría en la bola y **Player ESP** completo.
