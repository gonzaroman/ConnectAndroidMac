<p align="center"><img src="docs/icon.png" width="128" alt="Icono de ConnectAndroidMac"></p>
<h1 align="center">ConnectAndroidMac: conectar Android a Mac</h1>
<p align="center">Conecta tu Android al Mac con un cable y ahí está: fotos, archivos y su disco en Finder.<br>Gratis, de código abierto y sin instalar nada en el móvil.</p>
<p align="center"><a href="https://github.com/gonzaroman/ConnectAndroidMac/releases/latest"><b>Descargar</b></a> · macOS 14 o posterior · Apple silicon e Intel · <a href="README.md">English</a></p>

![La ventana principal con el móvil conectado](docs/screenshots/conectar-android-a-mac.png)

## Instalar

**Con una línea.** Abre Terminal, pega esto y pulsa Intro:

```bash
curl -fsSL https://raw.githubusercontent.com/gonzaroman/ConnectAndroidMac/main/install.sh | bash
```

Descarga la última versión de esta página, comprueba que ha llegado intacta y la copia en Aplicaciones. No pide contraseña. Puedes leer [install.sh](install.sh) antes.

**O a mano.** Descarga [ConnectAndroidMac.dmg](https://github.com/gonzaroman/ConnectAndroidMac/releases/latest/download/ConnectAndroidMac.dmg), ábrelo y arrastra la app a Aplicaciones. La primera vez macOS la bloqueará, porque la app no está registrada en el programa de pago de Apple. Para abrirla: intenta abrirla una vez, ve a **Ajustes del Sistema → Privacidad y seguridad** y pulsa **Abrir igualmente**. Solo hace falta una vez.

## Usar

1. Abre ConnectAndroidMac y conecta el móvil con un cable.
2. Si solo está cargando, la app te dice qué tocar: baja las notificaciones, toca la de USB y elige **Transferencia de archivos**.
3. Listo.

- **Resumen**: batería, espacio y tus últimas fotos. «Importar lo nuevo» copia lo que aún no has guardado, ordenado por meses.
- **Fotos**: toda la galería, con vídeos que se ven sin copiarlos. Arrastra a Finder o pulsa «Guardar en el Mac».
- **Archivos**: carpetas del móvil. Crear, cambiar nombre, eliminar, y enviar arrastrando desde Finder.
- **Finder**: el móvil aparece como un disco más, para usarlo desde cualquier app.
- **Barra de menús**: siempre a la vista si está conectado y cuánta batería tiene.

Eliminar del móvil es definitivo: Android no tiene papelera por USB. La app siempre pregunta antes.

## ¿No aparece?

- Hay cables que solo cargan. Prueba con otro.
- Desbloquea el móvil y revisa que esté en «Transferencia de archivos».
- Cierra otras apps de este tipo (MacDroid, Android File Transfer, OpenMTP): solo una puede usar el móvil a la vez.

Probado con Xiaomi 14T y Xiaomi Mi 10 Lite 5G. Debería funcionar con cualquier Android; [cuéntame](https://github.com/gonzaroman/ConnectAndroidMac/issues) qué tal va con el tuyo.

## Privacidad

Todo va por el cable. La app no tiene cuentas, anuncios ni estadísticas. Solo se conecta a internet para preguntar a GitHub si hay una versión nueva.

## Licencia

[MIT](LICENSE)

ConnectAndroidMac es un proyecto independiente, sin relación con Google ni Apple. Android es una marca de Google LLC.
