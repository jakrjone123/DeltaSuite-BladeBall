# Delta Suite — Blade Ball (`v1.6`)

Script modular compacto en Luau para **Blade Ball** con UI táctica Obsidian (`472 x 396`), pipeline nativo de parry `SwordsController` (`Native PRY`), extrapolación sub-paquete a `240Hz` + ecuación cuadrática de impacto (`solveQuadraticTTI`), **Auto Spam / Clash**, **Aim & Curve Control**, **Auto Ability**, **Parry Ring Visualizer** y **Clean Player ESP** estabilizado al píxel.

## Ejecución rápida (Loadstring)

```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/jakrjone123/DeltaSuite-BladeBall/main/BladeBall.luau?cb=" .. tostring(os.time())))()
```

Con cargador (`loader.luau`):

```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/jakrjone123/DeltaSuite-BladeBall/main/loader.luau?cb=" .. tostring(os.time())))()
```

## Características principales (`v1.1`)

- **UI táctica compacta estilo Obsidian (`472 x 396`)**
  - Tema oscuro translúcido arrastrable con 3 pestañas (`Parry`, `Curve`, `Visuals`), lectura de FPS / ping real en cabecera, barra de estado en vivo (`Native PRY`, `Speed`, `TTI`, `SPAM`), tecla `RightControl` para ocultar y botón `Unload Script`.
- **Auto Parry nativo ultra preciso (`Native PRY` + Sub-Packet Dead-Reckoning + Quadratic TTI)**
  - Dispara el parry real de `SwordsController` (`Hotbar.Block`) a identidad de juego (`2`) evitando remotos señuelo (`ParryAttempt`) y conservando animaciones, `ParryFuncTiming` y cifrado `PRY`.
  - Extrapola la posición real de la bola entre paquetes de red (`50–65ms`) usando la velocidad autoritativa de `zoomies` (`LinearVelocity`) + `AssemblyLinearVelocity`, eliminando tanto el retraso entre paquetes como picos falsos de velocidad.
  - Ecuación cuadrática de impacto (`0.5·a·t² + v·t - d = 0`) con **velocidad relativa + compensación de espalda/retroceso (`backpedalLagPad` + `alignDot`)** para evitar que el vector relativo negativo o el retraso de hitbox en el servidor bloqueen el parry al caminar de espaldas, **compensación adaptativa por distancia** (`<= 18m` / `>= 70m`), **simulación de curvas 3D** (`AngVel` + `DotRate` + `simulateCurvedIntercept`), etiqueta `[CRV]` y anillo 3D dinámico (`cian -> ámbar -> coral`).
- **Auto Spam / Clash de alta precisión (`InvolvedDeflects` + cadencia dinámica)**
  - Sigue activo incluso en los frames alternados cuando `target` cambia al rival; filtra falsos positivos ignorando duelos lejanos del mapa (`ParrySuccessAll` global), mide el intervalo real entre golpes en los que participas (`lastGap <= 0.34s` / `pairSpan3 <= 0.62s`), usa histéresis anti-rebote (`ClashUntil`) y adapta la frecuencia automáticamente entre `24 Hz` y tu `Spam Rate` según velocidad y distancia. La barra inferior muestra `AUTO CLASH · XX Hz (Xm)`.
- **Aim & Curve Control (`Silent Remote` o `Smooth Flick`)**
  - 8 estilos (`Smart Curve` que curva en contra del strafe enemigo con elevación proporcional a la distancia, `Straight`, `High Up`, `Down` con límite anti-suelo, `Left`, `Right`, `Backwards`, `Random`), leve predicción de movimiento enemigo y prioridad sobre rivales en enfriamiento (`ParryHighlight`).
- **Player ESP limpio y estabilizado Post-Cámara**
  - Renderizado en `RenderPriority.Last` con proyección vertical pura desde `HumanoidRootPart` (inmune a piruetas R6 `Twirl`), suavizado exponencial + ajuste exacto al píxel (`math.floor`), esquinas con borde oscuro nítido, separación real entre objetivo de la bola (`● Nombre` en coral) y enemigos con parry en enfriamiento (`CD` en ámbar) + habilidad equipada.
