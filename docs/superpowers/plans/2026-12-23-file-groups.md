# File Groups Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Los archivos que entran juntos ocupan un hueco y salen juntos, o de uno en uno abriendo el grupo.

**Architecture:** Un `PileItem` de archivos guarda una lista de `FileRef`.
La fila visible (pila o grupo abierto) la calcula `PickRow`, un valor de `WormholeCore` sin UI.
Un archivo dentro de un grupo abierto se presenta como un `PileItem` de un solo archivo, así que la miniatura, el arrastre y el teclado usan el mismo código en ambos niveles.

**Tech Stack:** Swift 6, AppKit, SwiftUI, Swift Testing.

**Spec:** `docs/superpowers/specs/2026-12-23-file-groups-design.md`

## Global Constraints

- macOS 15, sin dependencias nuevas, mismos entitlements.
- 5 huecos; un grupo ocupa uno y no tiene límite de archivos.
- Miniatura de 56 pt, cápsula de 360×120 pt, blanco al 85 % sobre negro.
- Con "Reducir movimiento", solo fundidos.
- Sin raya larga en textos; commits sin co-autor y solo cuando el usuario los pida.

## Review Focus

1. Pila guardada con el formato anterior: se carga convertida, no se aparta como dañada (Task 1).
2. El mismo archivo dos veces en una entrada: aparece una vez (Task 2).
3. Llega un archivo prometido mientras su grupo se está arrastrando: solo salen los entregados (Task 1, `removeFiles`).
4. El grupo abierto se queda con un archivo o desaparece: la fila vuelve a la pila con una selección válida (Task 3).
5. Descartar el último archivo de la fila: la selección pasa al anterior (Task 3).

---

### Task 1: Modelo y persistencia

**Files:** Modify `PileItem.swift`, `Pile.swift`, `PileStore.swift` en `Sources/WormholeCore`. Test: `PileTests.swift`, `PileStoreTests.swift`.

**Produces:**
- `struct FileRef: Codable, Identifiable, Equatable, Sendable { let id: UUID; var bookmark: Data; let path: String; var displayName: String }`
- `PileItem.Kind`: `.files([FileRef])`, `.text(String)`, `.image(fileName: String)`
- `PileItem.files: [FileRef]` (vacío si no es de archivos), `PileItem.isGroup: Bool` (más de un archivo)
- `Pile.add(_ item: PileItem)`, `add(_ file: FileRef, toEntry: UUID)`, `remove(id:)`, `removeFiles(_ ids: Set<UUID>)`, `updateBookmarks(_ fresh: [UUID: Data])`

- [x] Tests: `groupTakesOneSlot`, `readdedFileLeavesItsGroup`, `removingSomeFilesKeepsTheRest`, `removingEveryFileRemovesTheItem`, `promisedFilesJoinTheirEntry`, `lateFileOfAGoneEntryStartsANewItem`, `loadsPileSavedBeforeGroups`.
- [x] Verlos fallar, implementar y verlos pasar.
  `PileStore.load` intenta el formato nuevo y, si falla, un `LegacyItem` privado; si fallan los dos, aparta la pila.

### Task 2: Pasteboard

**Files:** Modify `ClipboardBridge.swift`. Test: `ClipboardBridgeTests.swift`, `FilePromiseTests.swift`.

**Produces:**
- `item(from:store:) -> PileItem?`
- `receivePromises(from:store:onReceived: @MainActor (FileRef?) -> Void) -> Bool`
- `write(_:fileURLs: [URL], to:store:) -> Bool`
- `pasteboardWriters(for:fileURLs: [URL], store:) -> [any NSPasteboardWriting]`

- [x] Tests: `filesDroppedTogetherAreOneItem` (8 archivos), `sameFileTwiceInOneDropCountsOnce`, `writesEveryFileOfAGroup`.
- [x] Verlos fallar, implementar y verlos pasar.

### Task 3: Fila visible

**Files:** Create `Sources/WormholeCore/PickRow.swift`. Test: `Tests/WormholeCoreTests/PickRowTests.swift`.

**Produces:** `struct PickRow` con `openGroup: UUID?`, `tiles(in:) -> [PileItem]`, `selection(in:) -> Int`, `select(_:in:)`, `open(_ id:in:) -> Bool`, `closeGroup(in:) -> Bool`, `pileChanged(from:to:)`.

- [x] Tests: `openGroupShowsItsFiles`, `onlyGroupsOpen`, `closingSelectsTheGroup`, `groupLeftWithOneFileCloses`, `selectionFollowsItsTile`, `removingTheLastTileSelectsThePrevious`.
- [x] Verlos fallar, implementar y verlos pasar.

### Task 4: App

**Files:** Modify `AppController.swift`, `ItemTile.swift`, `WormholeView.swift` en `Sources/Wormhole`.

**Consumes:** todo lo anterior.

- [x] `AppController`: guarda un `PickRow`; toda mutación de la pila pasa por un único método que llama a `pileChanged`.
  Teclado: ↓ abre, ↑ cierra el grupo, Esc cierra el grupo y después el agujero.
  Return copia los archivos disponibles y retira solo esos.
- [x] `DragOutSourceView`: un `NSDraggingItem` por archivo disponible, formación `.pile`, acceso abierto a todos hasta el final; al terminar retira solo los entregados.
- [x] `ItemTile`: miniatura apilada, contador, "4 archivos" o "3 de 4", VoiceOver "Grupo de 4 archivos".
- [x] `WormholeView`: resuelve por archivo; con un grupo abierto, botón ‹ y fila con desplazamiento que sigue la selección.
- [x] Verificar: suite completa, build de release sin avisos y capturas de cada estado desde una copia aislada.
