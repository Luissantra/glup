<p align="center">
  <img src="docs/images/icon.png" width="128" alt="Icono de Wormhole: una gota negra que cae sobre fondo violeta">
</p>

<h1 align="center">Wormhole</h1>

<p align="center">
  Un agujero en el notch del Mac donde soltar archivos, imágenes y texto para recogerlos después.
</p>

<p align="center">
  <a href="https://github.com/Luissantra/wormhole/releases/latest"><strong>Descargar para macOS</strong></a>
</p>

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
- **Se ajusta a tu gusto.** Tamaño, distancias, color, forma de abrirlo y qué pasa al sacar algo.
- **Se adapta a tu pantalla.** En los MacBook Pro con Dynamic Island la gota sale de la isla; en monitores sin notch, sale del borde superior de la pantalla.

Los archivos de tu Mac no se copian ni se mueven: Wormhole solo recuerda dónde están.
Todo se queda en tu Mac: la app está aislada y no tiene acceso a la red.

## Instalar

Necesitas macOS 15 o posterior y un Mac con Apple Silicon.

1. Descarga `Wormhole.dmg` de la [última versión](https://github.com/Luissantra/wormhole/releases/latest).
2. Ábrelo y arrastra Wormhole a Aplicaciones.
3. Abre Wormhole.
   macOS avisará de que no puede verificarla, porque la app no está notarizada por Apple.
4. Ve a Ajustes del Sistema > Privacidad y seguridad, baja hasta el aviso sobre Wormhole y pulsa **Abrir igualmente**.
   Solo hace falta la primera vez.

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

## Desinstalar

Sal de Wormhole y borra la app de Aplicaciones.
Para borrar también lo guardado, elimina `~/Library/Containers/com.luissantra.Wormhole`.

## Compilar

Necesitas Xcode 26 o posterior en `/Applications/Xcode.app`; las Command Line Tools solas no bastan.

```sh
scripts/build-app.sh            # build/Wormhole.app
scripts/make-dmg.sh             # build/Wormhole.dmg

export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
swift test
```

Cierra Wormhole antes de volver a abrirla: `open` no reinicia una app en marcha.

La app se firma ad hoc, así que cada compilación cambia su identidad.
Al actualizar, macOS puede dejar de encontrar archivos que ya estaban en la pila y olvidar "Abrir al iniciar sesión".

El diseño y los planes están en [docs/superpowers](docs/superpowers).
El icono se edita con Icon Composer en `Resources/AppIcon.icon`.

## Créditos

[KeyboardShortcuts](https://github.com/sindresorhus/KeyboardShortcuts), de Sindre Sorhus (licencia MIT).
