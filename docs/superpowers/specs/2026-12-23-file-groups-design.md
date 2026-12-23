# Grupos de archivos - Diseño

Fecha: 2026-12-23

Estado: aprobado el 2026-12-23.
Amplía `2026-10-21-wormhole-design.md`; lo que no se menciona aquí no cambia.

## Intención

Los archivos que entran juntos salen juntos.
Hoy, soltar 4 archivos obliga a sacarlos uno a uno, y soltar 8 descarta 3 sin avisar.

## Objetivos

- Varios archivos soltados o pegados a la vez ocupan un solo hueco de la pila.
- El grupo sale entero con un arrastre o con Return.
- Se puede sacar o descartar un solo archivo del grupo.
- Nunca se pierde un archivo por soltar demasiados a la vez.

## Fuera de alcance

- Añadir archivos a un grupo existente, unir grupos, separarlos en huecos o reordenarlos.
- Grupos de texto o imágenes: cada entrada de ese tipo ya es un único elemento.
- Deshacer (⌘Z), que será el paso siguiente.

Lo que lo haría fracasar: que parezca un gestor de archivos, o que sacar un archivo suelto cueste más que hoy.

## Comportamiento

### Entrar

- Dos o más archivos en la misma entrada forman un grupo; uno solo entra como hasta ahora.
- La pila sigue teniendo 5 huecos y un grupo ocupa uno, así que cada entrada expulsa como mucho un elemento.
- El grupo no tiene límite de archivos.
- Los archivos prometidos (Mail, Fotos) de una misma entrada forman grupo a medida que llegan.
  Si el grupo ya ha salido o se ha descartado cuando llega otro, los restantes forman un elemento nuevo.
- Un archivo está una sola vez en la pila, como hoy.
  Si vuelve a entrar, sale de donde estuviera y queda en la entrada nueva.
- Un grupo que se queda con un archivo pasa a ser un elemento normal; si se queda sin ninguno, desaparece.

### Fila

```
        ┌──────────── notch ────────────┐
        │  ┌────┐┐┐   ┌────┐   ┌────┐   │
        │  │ PDF│││   │ foto│  │ Aa │   │
        │  └───④┘┘   └────┘   └────┘   │
        │ 4 archivos  playa…    Hola…   │
        └───────────────────────────────┘
```

- La miniatura es la del primer archivo, con dos bordes asomando detrás y un contador abajo a la derecha.
  Todo cabe en los 56 pt actuales; la × sigue arriba a la derecha.
- El nombre es "4 archivos".
- VoiceOver lee "Grupo de 4 archivos" y los tres primeros nombres, y ofrece las acciones "Abrir grupo" y "Descartar".
- El contador junto al notch cuenta huecos, no archivos, para coincidir con lo que se ve en la fila.

### Sacar el grupo entero

- Arrastrar la miniatura lleva todos los archivos en un único arrastre del sistema.
- Return copia todos los archivos al portapapeles, saca el grupo y cierra.
- × o ⌫ descarta el grupo entero; los originales no se tocan.

### Sacar uno

```
        ┌──────────── notch ────────────┐
        │     ┌────┐  ┌────┐  ┌────┐  ┌─│
        │  ‹  │ PDF│  │ PDF│  │ XLS│  │ │
        │     └────┘  └────┘  └────┘  └─│
        │     acta…   anexo…  gastos…   │
        └───────────────────────────────┘
```

- Un clic en el grupo, o ↓ con teclado, lo abre: la fila pasa a mostrar sus archivos.
- Dentro, arrastrar, Return, × y ⌫ actúan solo sobre ese archivo.
- La fila se desplaza en horizontal si no caben, y la selección con ←→ queda siempre visible.
- ‹, ↑ o Esc vuelven a la pila; un segundo Esc cierra.
- Al cerrarse el agujero se olvida qué grupo estaba abierto.
- Con "Reducir movimiento", el cambio entre pila y grupo es un fundido.

### Archivos no encontrados

- Un grupo con algunos archivos sin localizar muestra "3 de 4" en lugar de "4 archivos".
- Al sacarlo salen los disponibles y los demás se quedan en la pila, por si su disco vuelve a conectarse.
- Si no se encuentra ninguno, el grupo se atenúa con "No encontrado" y solo se puede descartar o abrir.

## Limitación conocida

Algunas apps aceptan un arrastre de varios archivos y usan solo uno.
macOS no informa de cuántos se usaron, así que el grupo saldrá entero.
Los originales siguen en su sitio, y ⌘Z lo resolverá cuando exista.

## Enfoques

| Enfoque | A favor | En contra |
|---|---|---|
| **1. Un elemento contiene uno o varios archivos** (propuesto) | "Un elemento, un hueco" sigue siendo cierto: límite, expulsión, selección y guardado casi no cambian. | Hay que convertir las pilas guardadas con el formato actual. |
| 2. Marcar cada archivo con un identificador de grupo | El formato guardado apenas cambia. | Límite, selección, expulsión y borrado tendrían que reagrupar cada vez; fácil dejar grupos a medias. |
| 3. Una pila de grupos, también para texto e imágenes | Modelo uniforme. | Reescribe toda la pila para un caso que solo existe con archivos. |

Para sacar un solo archivo se descartó "Separar en huecos": con más de 5 expulsaría elementos.
También un menú contextual con la lista: no permite arrastrar desde él.

## Cómo se construye

- `PileItem.Kind` pasa a guardar una lista no vacía de archivos, cada uno con su marcador y su ruta, en lugar de un único archivo.
- `PileStore.load` lee también el formato actual y lo convierte.
  Es imprescindible: una pila que no se sabe leer se aparta como dañada.
- `Pile` gana quitar archivos concretos de un elemento y añadir un archivo prometido al elemento de su entrada.
- `ClipboardBridge` crea un elemento por entrada y escribe todas las URL al sacarlo.
- `DragOutSourceView` inicia la sesión con un `NSDraggingItem` por archivo y mantiene abierto el acceso a todos hasta que termina.
- `AppController` guarda qué grupo está abierto; `WormholeState` no cambia.
- La limpieza de `Received/` tiene en cuenta todos los archivos de cada elemento.
- Sin dependencias nuevas.

Medido en este Mac con 500 archivos: crear los marcadores tarda 526 ms y resolverlos 330 ms.
Un grupo normal no se nota, así que se mantiene síncrono; con miles de archivos habría una pausa visible.

## Pruebas

### Unitarias

- Soltar 8 archivos crea un elemento con 8 y no pierde ninguno.
- Un grupo con la pila llena expulsa solo el elemento más antiguo.
- Una pila guardada con el formato actual se carga igual, sin apartarse.
- Volver a soltar un archivo lo saca de su grupo; un grupo de uno pasa a ser normal y uno vacío desaparece.
- Sacar un grupo con archivos sin localizar deja solo esos.
- Las promesas de una entrada forman grupo, también si el grupo ya se había ido.
- Escribir un grupo al portapapeles incluye todas sus URL.

### E2E manual

- [ ] Arrastrar 4 archivos del Finder al notch y sacarlos juntos a otra carpeta.
- [ ] Copiar 3 archivos en el Finder, ⌘V en el agujero, Return y ⌘V en otra carpeta.
- [ ] Abrir un grupo con clic y sacar uno; los demás siguen en la pila.
- [ ] Lo mismo solo con teclado: ↓, ←→, Return.
- [ ] Un grupo de 12 archivos abierto se desplaza y no se sale de la cápsula.
- [ ] Varios adjuntos de Mail soltados a la vez forman un grupo.
- [ ] Revisión visual al píxel del grupo cerrado y abierto, con y sin "Reducir movimiento".
