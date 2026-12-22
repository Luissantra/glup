# Wormhole - Diseño

Fecha: 2026-10-21

## Propósito

Wormhole es una app para macOS que permite soltar archivos o contenido en un "agujero de gusano" y recogerlos desde otra pantalla, Space o app.
Resuelve el problema de arrastrar un archivo (por ejemplo un PDF del escritorio) hacia una app en pantalla completa cuando hay varias pantallas completas abiertas.
La temática es minimalista: el archivo entra por un lado del agujero y sale por el otro.

## Alcance y restricciones

- Uso personal, un solo Mac, sin nube ni sincronización.
- Compatible con App Sandbox desde el primer día, aunque no se distribuya.
- Sin historial de portapapeles en la v1.
  En una versión posterior, la idea preferida es un acceso directo al historial nativo de Spotlight (macOS 26+).
- Stack: Swift, AppKit para ventanas y arrastre, SwiftUI para la interfaz.
- Una única dependencia externa: `KeyboardShortcuts` (sindresorhus) para el atajo global configurable.

## Interacción

### Disparadores

- Aparece al arrastrar: al empezar un arrastre en cualquier app, el agujero pasa a estado "atento".
- Hover: pasar el cursor por el notch con una espera de ~150 ms lo abre para coger.
- Atajo global: por defecto ⌥Espacio, configurable en Ajustes.
- Icono en la barra de menús, opcional (activado por defecto, se puede ocultar en Ajustes).
- Clic derecho sobre el notch: menú con Ajustes y Salir, siempre disponible.

### Ubicación

- En pantallas con notch, el agujero es el notch físico deformándose.
- En pantallas sin notch (o monitores externos), un notch virtual centrado arriba que solo aparece cuando hace falta.
- Con varios monitores, el agujero se activa en la pantalla donde está el cursor.

### Estados

| Estado | Cuándo | Qué se ve |
|---|---|---|
| Dormido | Por defecto | Nada; el notch real tal cual. |
| Con contenido | La pila tiene elementos | Un punto mínimo con contador junto al notch. |
| Atento | Arrastre en curso en cualquier app | El notch crece ligeramente, halo tenue; aparece el notch virtual si no hay físico. |
| Abierto para soltar | El arrastre llega al notch | Cápsula negra ~360×120 con remolino hacia el centro. |
| Abierto para coger | Hover o atajo | Fila de miniaturas de la pila, de más reciente a más antigua. |

### La pila

- Máximo 5 elementos.
- Si está llena y entra uno nuevo, sale el más antiguo.
- Cada elemento sale de la pila al usarse.
- La pila sobrevive a reinicios de la app.

### Meter

- Arrastrar y soltar sobre el agujero abierto.
- Con el agujero abierto, ⌘V mete el contenido actual del portapapeles.
- Tipos aceptados: archivos, texto, imágenes.
  Cualquier otro tipo se rechaza con una animación de "escupir" (pequeño temblor).

### Sacar

- Arrastrar una miniatura fuera hacia otra app.
  Si el arrastre termina con éxito, el elemento sale de la pila con animación de "emerger".
  Si se cancela, vuelve a su sitio.
- Teclado: atajo, ←→ para seleccionar, Return copia al portapapeles, saca el elemento y cierra el agujero.
  Después se pega con ⌘V en la app de destino.
- Descartar: la × que aparece al pasar el cursor, o ⌫ con teclado.

### Cerrar

- Esc, o sacar el cursor del agujero.

## Semántica de archivos

- Los archivos se guardan por referencia (security-scoped bookmark), no se copian ni se mueven.
- Al sacarlos, la app de destino recibe el archivo original y se comporta como un arrastre normal del sistema.
- Texto e imágenes pegados, que no tienen ubicación, se guardan como copia temporal en el contenedor de la app y se borran al salir de la pila.

## Arquitectura

App agente (`LSUIElement`), sin icono en el Dock ni ventana principal, en un único target de Xcode.

| Unidad | Responsabilidad | Base |
|---|---|---|
| `NotchPanel` | Un panel sin bordes y no activante por pantalla, posicionado sobre el notch, por encima de la barra de menús, en todos los Spaces y pantallas completas. Se recrea al cambiar la configuración de pantallas. | `NSPanel` con `collectionBehavior` `.canJoinAllSpaces`, `.fullScreenAuxiliary`, `.stationary`, `.ignoresCycle` |
| `NotchGeometry` | Calcula el rectángulo del notch real o el virtual para cada pantalla. | `NSScreen.auxiliaryTopLeftArea`, `auxiliaryTopRightArea`, `safeAreaInsets` |
| `WormholeView` | Interfaz y animaciones de todos los estados. | SwiftUI |
| `DragWatcher` | Detecta arrastres globales para pasar a "atento". | `NSEvent` monitor global de `.leftMouseDragged` y `changeCount` del pasteboard de arrastre |
| `Pile` | Modelo observable de hasta 5 elementos (`file(bookmark)`, `text`, `image`), con persistencia. | Observation, JSON en Application Support del contenedor |
| `DragOutSource` | Cada miniatura es fuente de arrastre de AppKit para saber si el arrastre terminó con éxito. | `NSDraggingSource.draggingSession(_:endedAt:operation:)` |
| `HotKey` | Atajo global configurable. | `KeyboardShortcuts` |
| Ajustes | Atajo, icono en barra de menús on/off, arrancar al iniciar sesión. | SwiftUI `Settings`, `MenuBarExtra(isInserted:)`, `SMAppService.mainApp` |

### Flujo de datos

`DragWatcher` y `HotKey` cambian el estado del panel.
Soltar, pegar y sacar mutan `Pile`.
`WormholeView` observa ambos y se redibuja.

### Entitlements

- `com.apple.security.app-sandbox`
- `com.apple.security.files.bookmarks.app-scope`
- `com.apple.security.files.user-selected.read-only` (lectura de archivos soltados para miniaturas y bookmarks)

## Identidad visual

- Negro puro `#000` para fundirse con el notch físico.
- Texto e iconos en blanco al 85 %.
- Un único acento: halo violeta-azulado muy tenue ("horizonte de sucesos"), solo en "atento" y al tragar o soltar.
- La cápsula crece desde el notch manteniendo sus esquinas inferiores redondeadas; nunca parece una ventana encima.
- Animaciones con muelles de SwiftUI, por debajo de 400 ms:
  - Tragar: la miniatura se encoge y rota ~90° hacia el centro, con destello leve del halo.
  - Emerger: la miniatura se estira hacia fuera al empezar el arrastre.
  - Remolino: anillos concéntricos contrayéndose lentamente mientras se sostiene un archivo encima.
- Miniaturas cuadradas de ~56 pt con vista previa de Quick Look y nombre pequeño truncado debajo.
- Icono: círculo negro con un anillo fino desplazado, como una elipse en perspectiva.
  Versión plantilla monocroma para la barra de menús.
- Accesibilidad: con "Reducir movimiento", el remolino y las rotaciones se sustituyen por fundidos.
  Todos los elementos tienen etiquetas de VoiceOver y todo es operable con teclado.

## Errores

| Caso | Comportamiento |
|---|---|
| Original movido | El bookmark lo sigue y se resuelve con normalidad. |
| Original borrado o irresoluble | Elemento atenuado con "No encontrado"; solo se puede descartar. |
| Bookmark caducado | Se recrea al resolverlo; si falla, se trata como roto. |
| Volumen externo desconectado | Elemento atenuado; se recupera solo al reconectar. |
| Tipo no soportado | Se rechaza con la animación de "escupir". |
| JSON de la pila corrupto | Se arranca con la pila vacía, se aparta todo lo guardado en `Damaged-<id>/` para poder recuperarlo y se registra en `os.Logger`; nunca se cuelga. |
| Cambio de pantallas con el agujero abierto | Se cierra y se recrean los paneles. |

## Pruebas

### Unitarias (Swift Testing)

- `Pile`: límite de 5, salida del más antiguo, descartar, persistencia ida y vuelta, borrado de copias temporales al salir.
- `NotchGeometry`: notch real frente a virtual con pantallas simuladas de distintos tamaños.
- Resolución de bookmarks: archivo movido, borrado y caducado.

### Lista de comprobación E2E manual

- [ ] PDF del escritorio a Preview en pantalla completa, arrastrando.
- [ ] Mismo caso con tres apps en pantalla completa abiertas.
- [ ] Monitor externo sin notch: aparece el notch virtual y funciona en ambos sentidos.
- [ ] Flujo solo con teclado: atajo, ←→, Return, ⌘V en destino.
- [ ] ⌘V con el agujero abierto mete texto e imagen del portapapeles.
- [ ] Pila llena: el sexto elemento expulsa al más antiguo.
- [ ] Original borrado: el elemento aparece atenuado y se puede descartar.
- [ ] Reinicio de la app: la pila se conserva.
- [ ] "Reducir movimiento" activado: sin rotaciones ni remolino.
- [ ] Ocultar el icono de la barra de menús y volver a Ajustes con clic derecho en el notch.
- [ ] Revisión visual al píxel de todos los estados y animaciones.

## Fuera de alcance (v1)

- Historial de portapapeles.
- Sincronización entre dispositivos.
- Distribución (firma, notarización, Sparkle, App Store).
