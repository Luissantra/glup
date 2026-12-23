# Gota: animaciones y arte - Diseño

Fecha: 2026-12-23

Estado: aprobado el 2026-12-23.
Sustituye la sección "Identidad visual" de `2026-10-21-wormhole-design.md` en lo que aquí se menciona.

## Intención

El notch se comporta como un líquido negro: se estira hacia lo que le acercas, lo absorbe y lo devuelve.
No se dibuja nada encima; el arte es la propia forma.

## Objetivos

- Una única forma negra continua para todos los estados, sin cortes entre ellos.
- Cada gesto dice qué ha pasado: entra, sale, se rechaza, llega tarde o se pierde.
- Que se vea también sobre fondos oscuros.

## Fuera de alcance

- Embudo, anillos, partículas o destellos (direcciones A y B), que se valorarán más adelante.
- Sonido y vibración.
- Cambios en qué abre, cierra o acepta el agujero.

Lo que lo haría fracasar: que el movimiento retrase el trabajo, distraiga mientras no se usa o parezca gelatina.

## Gestos

| Momento | Qué se ve |
|---|---|
| Empieza un arrastre | El borde inferior se abomba hacia el cursor, más cuanto más cerca está. |
| Archivo encima | La gota baja hasta el archivo y lo sigue de lado con un ligero retraso. |
| Soltar | La gota envuelve el archivo, se cierra y sube al notch con un rebote que se apaga. |
| Soltar un grupo | Entran hasta tres miniaturas en cadena, y cada una deja un bulto que sube. |
| Queda guardado | El bulto llega al contador, que crece un instante. |
| Contenido no admitido | La gota se abre, lo escupe y se recoge con una sacudida. |
| Abrir la pila | Cae una gota y se extiende hasta formar la cápsula, unida al notch por dos curvas cóncavas. |
| Abrir o cerrar un grupo | La cápsula no cambia; las miniaturas se separan desde el grupo o vuelven a él. |
| Sacar | El borde se estira tras la miniatura, se estrecha y se suelta. |
| Llega un archivo de Mail o Fotos con el agujero cerrado | Un bulto pequeño junto al contador; si la entrega falla, una sacudida en el mismo sitio. |
| Un elemento expulsa a otro | Una gota pequeña cae del notch y se desvanece. |

- En pantallas sin notch, la gota sale directamente del borde superior, sin dibujar antes un notch falso.
- En reposo no se mueve nada, salvo al pasar el ratón cerca si esa opción está activada.

## Aspecto

- Negro `#000` en toda la forma.
- Desaparecen el halo violeta y el remolino.
- Un filo blanco muy tenue recorre el contorno mientras está estirada o abierta, para distinguirla sobre fondos oscuros.
  No se dibuja en reposo, donde el notch debe seguir pareciendo el notch.
- La cápsula pasa de 360 a 384 pt de ancho: con 5 elementos quedan 16 pt a cada lado, en lugar de 4.
- Los textos muestran sus primeras palabras en la miniatura en vez del mismo icono para todos.
- El violeta queda solo en el icono de la app: una gota que se desprende de un borde negro.
- El icono de la barra de menús usa la misma silueta en monocromo.

## Ritmo

- La respuesta a cada gesto dura menos de 400 ms.
- El rebote posterior se apaga antes de 700 ms y no bloquea nada: se puede volver a arrastrar o abrir en mitad de él.
- Con "Reducir movimiento" no hay estiramiento, seguimiento, rebote ni gotas: solo fundidos entre reposo, abierto y cerrado.

## Ajustes tras probarla (2026-12-23)

- Al sacar algo, el gesto se dispara al cruzar el borde y se ve entero: se estira, se estrecha y se suelta.
  Antes dependía de que el cursor pasara despacio, y a velocidad normal no se notaba.
- El filo y un halo suave son violetas, como el icono, solo mientras está estirada o abierta.
  Sustituye al filo blanco.
- Mientras está estirada, la forma sobresale 5 pt del notch físico para que este no tape trozos del borde.
- El notch se acerca un poco al ratón cuando pasa cerca sin arrastrar nada.
  Se apaga en Ajustes, en "Acercarse al ratón"; viene activado.
- La gota nace del punto del contorno más cercano al cursor: borde inferior, esquinas o laterales, también al sacar.
  En pantallas sin notch sigue saliendo solo del borde superior.
- La gota lateral avanza pegada al borde superior de la pantalla, con toda la altura del notch, en vez de colgar de un punto fijo.
- El color del filo y del halo se elige en Ajustes; el violeta es el valor de partida.

## Enfoques para construirlo

| Enfoque | A favor | En contra |
|---|---|---|
| **1. Una forma de SwiftUI con parámetros animables** (propuesto) | Usa los muelles del sistema, se interrumpe bien, se puede probar y no añade dependencias. | Hay que dibujar a mano la curva. |
| 2. Metaballs: círculos desenfocados con umbral | Fusión líquida real. | Bordes menos nítidos, difícil de alinear al píxel con el notch, y más gasto. |
| 3. Shader de Metal | Máxima libertad. | Mucho más código para una silueta negra. |

## Cómo se construye

- La geometría de la curva va en `WormholeCore`, sin UI: punta, profundidad, anchura y curvas de unión.
- `WormholeView` interpola esa forma entre estados; la cápsula de hoy es uno de sus extremos.
- La posición del cursor se lee solo durante un arrastre, y nada se redibuja en reposo.
- El panel transparente crece por encima de la cápsula, porque hoy recorta cualquier rebote que la supere.
  La zona que abre y cierra al pasar el cursor sigue midiéndose con la cápsula, no con el panel.
- La zona que acepta archivos no se reduce a la gota: conserva como mínimo el tamaño actual.
- `WormholeState` no cambia.

## Limitación conocida

Mientras se arrastra, macOS dibuja el archivo por encima de todas las ventanas.
La gota puede acercarse y rodearlo, pero solo puede taparlo a partir del momento de soltar.

## Pruebas

### Unitarias

- En reposo, la forma coincide exactamente con el notch.
- Abierta, coincide con la cápsula.
- La punta nunca sale del panel, esté donde esté el cursor.
- La profundidad crece al acercarse el cursor y es cero fuera de alcance.

### E2E manual

- [ ] Arrastrar un archivo despacio y rápido hacia el notch, desde ambos lados.
- [ ] Soltar uno, un grupo y un color no admitido.
- [ ] Sacar una miniatura y cancelar otro arrastre a medias.
- [ ] Repetir gestos seguidos sin esperar al rebote.
- [ ] Fondo negro, fondo blanco y pantalla completa.
- [ ] Monitor sin notch.
- [ ] "Reducir movimiento" activado.
- [ ] Consumo de CPU nulo en reposo.

## Agitar para guardar

Desde el 2026-12-24 esto describe solo el modo "Sin agujero"; el resto está en `2026-12-24-shake-hole-design.md`.

- Tres cambios de sentido seguidos durante un arrastre hacen de toda la pantalla el destino (`openWide`); otra sacudida lo anula.
- El archivo no se toma en el momento de agitar, sino al soltar: macOS no deja cancelar el arrastre de otra app, y el archivo acabaría también donde se suelte.
- Se apaga en Ajustes con "Agitar al arrastrar para guardar".

## Dynamic Island

- Los MacBook Pro nuevos tienen un agujero flotante en vez de notch, y macOS dibuja su isla encima de cualquier ventana.
- No hay API para distinguirlos: es isla si el hueco mide menos de tres veces su alto, una proporción que no depende del escalado.
- La forma flota (`DropOutline.top`) a un octavo del alto del hueco, según medidas de terceros en un Mac17,13 (hueco de 59 x 40 pt, isla de unos 60 x 33).
- En reposo y vacía no se dibuja; con contenido, prolonga la isla por la derecha con el contador.
- Hacia los lados se alarga entera y solo gotea hacia abajo: es demasiado pequeña para que le salga una gota lateral.
- Límite conocido: cuando macOS agranda su isla (micrófono, música) tapa el contador.
- Sin probar en un equipo con isla: solo con una pantalla simulada.
