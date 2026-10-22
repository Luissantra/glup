# Wormhole

Agujero en el notch del Mac donde soltar archivos, imágenes y texto para recogerlos después.

## Requisitos

- macOS 15 o posterior.
- Xcode instalado en `/Applications/Xcode.app` (las Command Line Tools solas no bastan: faltan las macros de SwiftUI).

## Tests

```sh
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
swift test
```

## Compilar y ejecutar

Cierra la instancia en marcha antes de recompilar:

```sh
pkill -x Wormhole
scripts/build-app.sh
open build/Wormhole.app
```

## Firma ad hoc

La app se firma ad hoc, así que cada recompilación cambia su identidad de código.
Tras recompilar, los marcadores de archivos de la pila pueden dejar de resolverse y el inicio de sesión puede dejar de reconocer la app.
Para probar "Abrir al iniciar sesión", copia la app a `~/Applications` y ábrela desde allí.
