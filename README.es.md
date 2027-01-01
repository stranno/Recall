<p align="center"><img src="./docs/icon.svg" width="104" height="104" alt="Recall"></p>

<h1 align="center">Recall</h1>

<p align="center">Galería de fotos, panorámicas y vídeos para Android basada en Aves Libre.</p>

<p align="center"><a href="./README.md"><img src="./docs/en.svg" alt="Read in English" align="middle"></a> &nbsp; <strong>✓ Español</strong></p>

<p align="center">
  <a href="https://github.com/stranno/Recall/releases"><strong>↓ Versiones para Android</strong></a>
  &nbsp; · &nbsp; <a href="./docs/ROADMAP.md">Hoja de ruta</a>
  &nbsp; · &nbsp; <a href="https://github.com/stranno/Recall/issues">Comunicar un problema</a>
</p>

## 0.0.5 · Telegram y actualizaciones

Abre **Telegram** en el menú lateral y selecciona **Fotos** para ver solo las imágenes indexadas de Telegram. Puedes filtrar por fuente o incluir archivos locales. Usa **Actualizar** para mensajes nuevos y un análisis completo para detectar eliminaciones. Al retirar una fuente, sus datos se ocultan hasta que la vuelvas a seleccionar. **Ajustes → Recall → Telegram → Gestión de cachés** muestra el tamaño de las miniaturas y una estimación del índice. Permite vaciarlos por separado para cada fuente y agrupa las retiradas sin identificarlas.

**Instala la APK firmada `recall-universal.apk` desde [Releases](https://github.com/stranno/Recall/releases).** Requiere Android 8 o posterior. Exporta el contenido de la caja fuerte antes de desinstalar la 0.0.1. Su firma temporal impide actualizarla directamente. Los artefactos de Actions utilizan claves de prueba.

- **Ajustes → Recall → Actualizaciones** permite comprobar la última versión pública, elegir el canal estable o activar la consulta al iniciar la app. Android te pedirá confirmar la instalación tras la verificación.
- **Ajustes → Recall → Telegram** abre directamente el acceso por teléfono y QR en las compilaciones con credenciales de aplicación. Si solo tienes un dispositivo, usa tu número. Para usar el QR, escanéalo desde Telegram en otro dispositivo con sesión iniciada, en Ajustes → Dispositivos. Las compilaciones sin credenciales solicitan primero un [API ID y API hash](https://my.telegram.org/apps). Completa la verificación y selecciona grupos, canales o temas. Pulsa Guardar. Este cliente independiente obtiene una sesión completa de Telegram. Es recomendable probar con una cuenta secundaria.
- **Diagnóstico local** mide el tiempo de renderizado durante 30 segundos. Desplázate por la galería y vuelve al panel para ver los resultados y cuántos elementos quedan por catalogar.

La galería local, los vídeos y las fotos esféricas funcionan sin Telegram ni Enricher. Entra en **Ajustes → Recall → Telegram → Catálogo remoto** para analizar una fuente guardada. Puedes pausar y reanudar el análisis y explorar la lista de archivos al terminar. Los documentos [RecallCatalogV1](docs/RECALL-CATALOG.md) de tu propia cuenta pueden aportar fechas de captura. Quedan pendientes los originales remotos, la reproducción y la copia automática. Consulta la [privacidad](assets/terms.md), la [compilación](docs/BUILD.md) y la [hoja de ruta](docs/ROADMAP.md).

## Créditos

Recall se distribuye bajo [GPL-3.0-only](LICENSE). Se basa en [Aves Libre 1.15.14](https://github.com/deckerst/aves/tree/v1.15.14), de Thibault Deckers y colaboradores, bajo [BSD de tres cláusulas](LICENSE-AVES), e incorpora componentes adaptados de [Replay](https://github.com/stranno/Replay) y [Relay](https://github.com/stranno/Relay). Consulta [NOTICE](NOTICE). El selector de idiomas procede de [PocketGamer-iOS](https://github.com/stranno/PocketGamer-iOS).
