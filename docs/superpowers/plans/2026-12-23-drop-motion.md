# Drop Motion Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [x]`) syntax for tracking.

**Goal:** El notch se mueve como un líquido negro que absorbe y devuelve, sin nada dibujado encima.

**Architecture:** `DropOutline` (en `WormholeCore`) describe la forma con siete números y calcula su contorno.
`DropShape` la anima en SwiftUI, y `WormholeView` elige la forma de cada estado y encadena los gestos puntuales.

**Tech Stack:** Swift 6, CoreGraphics, SwiftUI, Swift Testing.

**Spec:** `docs/superpowers/specs/2026-12-23-drop-motion-design.md`

## Global Constraints

- macOS 15, sin dependencias nuevas; `WormholeState` no cambia.
- Cápsula de 384×120 pt; panel de 440×176 pt; zona de soltar no menor que la anterior.
- Respuesta por debajo de 400 ms; rebote apagado antes de 700 ms; nada se redibuja en reposo.
- "Reducir movimiento": solo fundidos.

## Review Focus

1. Un gesto nuevo empieza antes de que acabe el rebote: el anterior se cancela (Task 2).
2. Volver a soltar un archivo con la pila llena no expulsa a otro, así que no cae ninguna gota (Task 1).
3. Cursor muy a un lado o fuera del panel: la punta no se sale (Task 1).
4. Pantalla sin notch: en reposo no se dibuja nada (Task 1).
5. Un archivo prometido llega con el agujero cerrado: el aviso sale en la pantalla donde se soltó (Task 2).

---

### Task 1: Geometría

**Files:** Create `Sources/WormholeCore/DropOutline.swift`. Modify `NotchGeometry.swift`, `Pile.swift`. Test: `DropOutlineTests.swift`, `PileTests.swift`.

**Produces:**
- `struct DropOutline` con `left`, `right`, `height`, `shoulder`, `tipX`, `depth`, `spread` y `path(closed:) -> CGPath`; origen en el centro del notch, y hacia abajo.
- `DropOutline.rest(notch:physical:wing:)`, `DropOutline.open`, `pulled(toward:in:) -> DropOutline`, `bulging(x:depth:spread:) -> DropOutline`
- `NotchGeometry.panelSize`, `panelRect(_:)`; `openSize` pasa a 384×120
- `Pile.add(_:) -> [PileItem]`, los elementos expulsados

- [x] Tests: `restMatchesTheNotch`, `restWithoutNotchIsEmpty`, `openMatchesTheCapsule`, `tipStaysInsideThePanel`, `pullGrowsAsTheCursorNears`, `noPullOutOfReach`, `dropReachesPastTheCursor`, `edgeLetsGoOfATileFarAway`, `readdingAFileToAFullPileEvictsNothing`.

### Task 2: Gestos

**Files:** Create `Sources/Wormhole/DropShape.swift`. Modify `WormholeView.swift`, `AppController.swift`, `NotchPanel.swift`.

- [x] Seguimiento del cursor solo durante un arrastre; tragar, escupir, abrir, soltar el borde, aviso de llegada y gota de expulsión.
- [x] `AppController` publica `promisedPulse`, `evictPulse` y `lastDropScreen`.

### Task 3: Arte

**Files:** Modify `ItemTile.swift`, `MenuBarIcon.swift`, `scripts/make-icon.swift`, `Resources/AppIcon.icns`.

- [x] Miniatura de texto con sus primeras palabras, también al arrastrarla.
- [x] Icono de la app y de la barra de menús con la gota que se desprende.

### Task 4: Verificación

- [x] Suite, build de release sin avisos, capturas de cada gesto en una copia aislada y CPU en reposo.
