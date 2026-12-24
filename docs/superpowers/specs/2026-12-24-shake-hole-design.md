# Agujero al agitar - Diseño

Fecha: 2026-12-24

Estado: aprobado en conversación el 2026-12-24.
Ampliado y aprobado el mismo día con el aspecto "Gota", que pasa a ser el de partida.
Sustituye la sección "Agitar para guardar" de `2026-12-23-drop-motion-design.md`, salvo en el modo "Sin agujero".

## Intención

Al agitar lo que se arrastra se abre un agujero de gusano junto al cursor, y se suelta ahí, como en la bandeja de Dropover.
Hoy toda la pantalla pasa a ser destino y no se ve dónde va a caer.

## Comportamiento

- Se abre a un lado del cursor, hacia el notch, sin salirse de la pantalla ni pisar la zona del notch.
- Se queda quieto, para poder apuntar.
- Solo guardan el agujero y el notch; soltar en otro sitio deja el archivo allí con normalidad.
- Al soltar, el agujero se traga el contenido y se cierra; después sale una gota por el notch, se desliza hasta el contador y solo entonces este sube.
- El contenido va siempre al notch: el agujero no guarda nada.
- Agitar otra vez, soltar fuera o cancelar el arrastre lo cierra.
- Lo que no se admite lo sacude, y no se guarda.

## Aspecto

Se elige en Ajustes, en "Aspecto del agujero", y los tres usan el color del halo.

- **Gota** (de partida): la contrapartida del notch, una gota de contorno irregular que ondula y se abomba hacia el cursor.
  Es blanca, y se puede cambiar a negra en "Color de la gota".
  En blanco lleva el halo más ancho y un tinte por dentro del borde, para distinguirse sobre una ventana blanca.
- **Malla**: la malla en embudo de la landing, con la garganta negra como la gota del notch.
- **Agujero negro**: disco negro con un anillo de luz que gira.

## Animación

Se elige en Ajustes, en "Agujero al agitar".

- **Completo** (de partida): unos 120 pt, gira, crece al acercarse el cursor y succiona lo soltado.
- **Discreto**: más pequeño y quieto, solo con fundidos.
- **Sin agujero**: como hasta ahora, con toda la pantalla como destino.

Con "Completo", lo soltado cae en espiral hasta la garganta, el agujero da un trago y se cierra con una onda, en algo más de un segundo.
Se apaga en Ajustes con "Animar cómo se traga lo que sueltas"; sin ella, el agujero solo se cierra.
De un grupo se ven caer hasta tres cosas, y de lo que aún no ha llegado (Mail, Fotos) ninguna.

Con "Reducir movimiento" en macOS, "Completo" se comporta como "Discreto".
"Agitar al arrastrar para guardar" sigue apagando el gesto entero.

## Fuera de alcance

- Dejar el agujero flotando con contenido dentro.
- Sonido, vibración y tamaño ajustable.

## Límite conocido

macOS dibuja lo que se arrastra por encima de todas las ventanas, así que el agujero solo puede tragárselo al soltar.

## Enfoques

| Enfoque | A favor | En contra |
|---|---|---|
| **1. Ventana propia, pequeña y solo mientras dura el gesto** (elegido) | Lo de alrededor sigue recibiendo el archivo, y no gasta nada en reposo. | Una ventana más que colocar y cerrar. |
| 2. Dibujarlo en la ventana del notch, ampliada a toda la pantalla | Sin ventana nueva. | Redibuja una capa del tamaño de la pantalla en cada fotograma. |
| 3. Shader de Metal como el de la landing | Idéntico a la web. | Mucho más código para 120 pt. |

## Cómo se construye

1. `WormholeState`: estado `overHole`, con el arrastre sobre el agujero; levantar el botón no lo termina, para que llegue la entrega.
2. `NotchGeometry.holeRect`: dónde se abre.
3. `HolePanel.swift`: la ventana, el dibujo de los tres aspectos con `Canvas` y las opciones.
4. `DropTargetView`: sirve para el notch y para el agujero.
5. `AppController`: abre, cierra y entrega; `WormholeView`: el notch se abomba cuando algo llega por el agujero.
6. `SettingsView`, README y lista de pruebas.

Tests: transiciones de `overHole` y posición del agujero en bordes, esquinas y junto al notch.
