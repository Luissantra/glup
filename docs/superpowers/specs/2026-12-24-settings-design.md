# Ajustes completos - Diseño

Fecha: 2026-12-24

Estado: aprobado el 2026-12-24.

## Intención

Que cada persona adapte Wormhole a sus costumbres y a sus pantallas.
Lectura propia, no confirmada: la app ya se publica y la va a usar gente con hábitos distintos a los del autor.

## Objetivos

- Poder cambiar cómo se abre, qué guarda, qué aspecto tiene, qué tamaño ocupa y a qué distancia reacciona.
- De fábrica, todo se comporta como hoy.
- Los cambios se aplican al momento, sin reiniciar.

## Fuera de alcance

- Sonidos, temas, borrado automático por tiempo y perfiles tipo "compacto / amplio".

Lo que lo haría fracasar: que una combinación de ajustes deje a alguien sin forma de abrir Wormhole ni de volver a Ajustes, o que se pierda contenido guardado sin avisar.

## Ajustes

En negrita, los nuevos.

### General

- Abrir al iniciar sesión.
- Mostrar en la barra de menús.
- **Mostrar en**: todas las pantallas (de fábrica) o solo la del notch.

### Abrir

- Atajo.
- **Abrir al pasar el ratón**: activado de fábrica.
- **Espera**: de 0 a 1 s; 0,15 s de fábrica.
- Acercarse al ratón.

### Pila

- Agitar al arrastrar para guardar.
- **Sensibilidad al agitar**: baja, normal (de fábrica) o alta.
- Agujero al agitar y su aspecto, según `2026-12-24-shake-hole-design.md`.
- **Límite**: 5 (de fábrica), 10 o 20.
- **Al sacar algo**: quitarlo de la pila (de fábrica) o conservarlo.
- **Vaciar la pila**.

### Aspecto

- Color del halo.
- **Intensidad del halo**: de 0 a 100 %; 100 % de fábrica.
- **Mostrar el contador**: activado de fábrica.

### Tamaño y distancias

| Ajuste | De fábrica | Rango |
|---|---|---|
| **Notch en reposo: ancho extra** | 0 pt | 0 a 120 |
| **Notch en reposo: alto extra** | 0 pt | 0 a 24 |
| **Notch abierto: tamaño, miniaturas incluidas** | 100 % | 80 a 150 % |
| **Notch abierto: miniaturas a la vista** | 5 | 3 a 8 |
| **Empieza a estirarse hacia lo que arrastras** | 500 pt | 100 a 1000 |
| **Se abre para recibirlo, desde el borde superior** | 80 pt | 40 a 200 |
| **Se acerca al ratón** | 140 pt | 40 a 400 |
| **Se abre al pasar el ratón: margen alrededor del notch** | 0 pt | 0 a 60 |
| **Se cierra al alejarte de la cápsula** | 0 pt | 0 a 80 |

Un botón devuelve toda la pestaña a los valores de fábrica.

## Reglas

- Bajar el límite con más cosas guardadas pide confirmación antes de quitar las más antiguas; cancelar deja el límite como estaba.
- Vaciar la pila pide confirmación.
- "Conservarlo" vale igual al arrastrar fuera que al copiar con `Return`.
- Con "solo la del notch" y ninguna pantalla con notch conectada, aparece en todas.
- Abrir Wormhole otra vez desde Aplicaciones muestra Ajustes.
- El notch físico puede crecer, pero no encoger.
- En los Mac con Dynamic Island el tamaño en reposo no se aplica: macOS dibuja su isla por encima.
- En monitores sin notch no se dibuja nada en reposo; ese tamaño solo agranda la zona que reacciona al ratón.
- Si el tamaño elegido no cabe en una pantalla, se reduce solo en esa.
- Al mover un control de tamaño, el notch lo muestra en vivo.
- Si no caben todas las miniaturas, la fila se desplaza de lado, como ya hace un grupo abierto.
- Un valor guardado fuera de rango se ajusta al rango.

## Enfoques

| Enfoque | A favor | En contra |
|---|---|---|
| **1. Deslizadores independientes** (elegido) | Da el control pedido. | Más controles, agrupados en su propia pestaña. |
| 2. Perfiles compacto / normal / amplio | Muy simple. | Menos control del pedido. |

## Cómo se construye (decisión de quien lo implementa)

- Un valor con las medidas y las distancias vive en `WormholeCore`, sin UI, y la geometría lo recibe en lugar de leer constantes.
- Los ajustes se guardan en `UserDefaults`, como los actuales, y conservan sus claves.
- El panel transparente crece con la cápsula y con la distancia de recepción.

## Pruebas

- Unitarias: con los valores de fábrica la geometría no cambia; el tamaño se reduce si no cabe; los valores fuera de rango se corrigen; el límite de la pila quita las más antiguas y borra sus imágenes.
- E2E manual: en `docs/superpowers/e2e-checklist.md`.
