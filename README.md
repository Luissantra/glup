<p align="center">
  <a href="https://luissantra.github.io/wormhole/">
    <img src="docs/images/social.png" alt="Wormhole. Tu Mac tiene un agujero: está en el notch, suelta ahí archivos, imágenes o texto y recógelos donde te hagan falta">
  </a>
</p>

<h1 align="center">Wormhole</h1>

<p align="center">
  <a href="https://github.com/Luissantra/wormhole/releases/latest"><img src="https://img.shields.io/github/v/release/Luissantra/wormhole?label=versi%C3%B3n&color=5438db" alt="Última versión"></a>
  <img src="https://img.shields.io/badge/macOS-15%20o%20posterior-17151f?logo=apple" alt="macOS 15 o posterior">
  <img src="https://img.shields.io/badge/Swift-6-f05138?logo=swift&logoColor=white" alt="Swift 6">
  <a href="https://github.com/Luissantra/wormhole/actions/workflows/tests.yml"><img src="https://github.com/Luissantra/wormhole/actions/workflows/tests.yml/badge.svg?branch=main" alt="Estado de los tests"></a>
</p>

<p align="center">
  <a href="https://github.com/Luissantra/wormhole/releases/latest/download/Wormhole.dmg"><strong>Descargar para macOS</strong></a>
  &nbsp;·&nbsp;
  <a href="https://luissantra.github.io/wormhole/"><strong>Probarlo en la web</strong></a>
</p>

Arrastrar un archivo hasta una app a pantalla completa obliga a cruzar el Mac sin soltar el botón.
Con Wormhole lo sueltas en el notch, cambias de app con las manos libres y lo recoges allí.

<p align="center">
  <img src="docs/images/demo.gif" width="720" alt="Dos imágenes entran en el notch, que se estira hacia ellas y las traga; después se abre y una vuelve a salir">
</p>

## Qué hace

- **Guarda lo que sueltas.** Arrastra algo hacia el notch: se estira hacia ello y se lo traga.
- **Llega aunque el notch te pille lejos.** Agita lo que arrastras y se abre un agujero junto al cursor: suéltalo ahí y sale en el notch.
- **Lo devuelve donde quieras.** Deja el cursor sobre el notch, se abre, y arrastras cada cosa a su destino.
- **Mantiene juntos los grupos.** Varios archivos soltados a la vez entran y salen como uno.
- **Funciona con el teclado.** `⌥ Espacio` lo abre, `⌘V` pega dentro y `Return` copia lo seleccionado.
- **Conserva los últimos 5 elementos**, o hasta 20 si lo prefieres, también al reiniciar.
- **Se adapta a tu pantalla.** En los MacBook Pro con Dynamic Island la gota sale de la isla; en monitores sin notch, sale del borde superior de la pantalla.

## Instalar

Necesitas macOS 15 o posterior y un Mac con Apple Silicon.

1. Descarga [`Wormhole.dmg`](https://github.com/Luissantra/wormhole/releases/latest/download/Wormhole.dmg), ábrelo y arrastra Wormhole a Aplicaciones.
2. Abre Wormhole y cierra el aviso, sin mover la app a la papelera.
3. Ve a Ajustes del Sistema > Privacidad y seguridad, baja hasta el aviso sobre Wormhole y pulsa **Abrir igualmente**.

> [!NOTE]
> El aviso sale porque la app no está notarizada por Apple.
> Solo hay que hacerlo la primera vez.

Wormhole no aparece en el Dock: vive en el notch y en la barra de menús.

## Usar

| Para | Haz esto |
|---|---|
| Guardar | Arrastra hacia el notch y suelta |
| Guardar desde lejos | Agita mientras arrastras y suelta en el agujero que se abre; agita otra vez para cerrarlo |
| Abrir | Deja el cursor sobre el notch, o pulsa `⌥ Espacio` |
| Sacar | Arrastra la miniatura fuera |
| Moverte | `←` `→` |
| Abrir un grupo | Clic, o `↓`; `↑` o `Esc` para volver |
| Copiar y cerrar | `Return` |
| Guardar el portapapeles | `⌘V` con la pila abierta |
| Descartar | `⌫` |
| Ajustes | Icono de la barra de menús, clic derecho en el notch abierto, o abrir Wormhole otra vez |

En Ajustes puedes cambiar:

- **General:** si se abre al iniciar sesión, el icono de la barra de menús y en qué pantallas aparece.
- **Abrir:** el atajo, si se abre al pasar el ratón y tras cuánta espera, y si el notch se acerca al ratón.
- **Pila:** el límite de elementos, si lo que sacas se queda, vaciarla, y el agujero que se abre al agitar.
- **Aspecto:** el color y la intensidad del halo, y el contador.
- **Tamaño y distancias:** cuánto ocupa el notch, en reposo y abierto, y desde dónde reacciona a lo que arrastras y al ratón.

## Privacidad

- **Sin conexión.** La app está aislada y no pide permiso de red, así que macOS bloquearía cualquier intento de conectarse.
- **Sin copias de tus archivos.** Wormhole solo recuerda dónde están.
  Las imágenes y el texto pegados, y los adjuntos que llegan de apps como Mail o Fotos, no tienen un original en el disco: se guardan en la carpeta de la app.

Puedes ver sus permisos con la app instalada:

```sh
codesign -d --entitlements - /Applications/Wormhole.app
```

## Desinstalar

Sal de Wormhole y borra la app de Aplicaciones.
Para borrar también lo guardado, elimina `~/Library/Containers/com.luissantra.Wormhole`.

## Desarrollo

Necesitas Xcode 26 o posterior en `/Applications/Xcode.app`; las Command Line Tools solas no bastan.

```sh
scripts/build-app.sh            # build/Wormhole.app
scripts/make-dmg.sh             # build/Wormhole.dmg

export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
swift test
```

| Carpeta | Contenido |
|---|---|
| `Sources/WormholeCore` | La lógica, con tests: la forma de la gota, la geometría del notch, la pila y el gesto de agitar |
| `Sources/Wormhole` | La app: ventanas y arrastre con AppKit, interfaz con SwiftUI |
| `Resources` | Icono, que se edita con Icon Composer, y permisos |
| `docs` | La [web](https://luissantra.github.io/wormhole/), y el diseño y los planes en [`docs/superpowers`](docs/superpowers) |

Cierra Wormhole antes de volver a abrirla: `open` no reinicia una app en marcha.

La app se firma ad hoc, así que cada compilación cambia su identidad.
Al actualizar, macOS puede dejar de encontrar archivos que ya estaban en la pila y olvidar "Abrir al iniciar sesión".

¿Has encontrado un fallo? [Cuéntalo aquí](https://github.com/Luissantra/wormhole/issues/new/choose).

## Créditos

[KeyboardShortcuts](https://github.com/sindresorhus/KeyboardShortcuts), de Sindre Sorhus (licencia MIT).
