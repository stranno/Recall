<p align="center"><img src="./docs/icon.svg" width="104" height="104" alt="Recall"></p>

<h1 align="center">Recall</h1>

<p align="center">Galería de fotos, panorámicas y vídeos para Android basada en Aves Libre.</p>

<p align="center"><a href="./README.md"><img src="./docs/en.svg" alt="Read in English" align="middle"></a> &nbsp; <strong>✓ Español</strong></p>

<p align="center">
  <a href="https://github.com/stranno/Recall/actions/workflows/android.yml"><strong>↓ Compilaciones para Android</strong></a>
  &nbsp; · &nbsp; <a href="./docs/ROADMAP.md">Hoja de ruta</a>
  &nbsp; · &nbsp; <a href="https://github.com/stranno/Recall/issues">Comunicar un problema</a>
</p>

## 0.0.1 · Primera prueba de la galería local

Explora tus fotos por fecha, abre el panel de información para consultar los datos de captura o recorre una panorámica esférica con etiquetas de 360°. Recall conserva la galería, los gestos, los filtros, los mapas y el reproductor de Aves.

**Esta versión solo trabaja con archivos locales.** El acceso a Telegram, los catálogos remotos y la copia automática están previstos para próximas versiones. Conserva una copia independiente de tus originales.

## Cómo probarla

1. En **Compilaciones para Android**, abre una ejecución correcta de main y descarga **Recall-preview** en Artifacts. GitHub requiere iniciar sesión.
2. Descomprime el ZIP e instala **Recall-preview.apk** en Android. Puedes conservar Aves instalado gracias al identificador `recall.app`.
3. Si Android lo permite, concede acceso a una carpeta de prueba o a una selección de fotos. Ambas galerías pueden modificar los mismos archivos. Utiliza copias para probar el borrado.

Cada compilación de prueba utiliza una clave temporal. Para cambiar de versión quizá debas desinstalar Recall, lo que elimina sus ajustes y datos privados. Evita guardar archivos irreemplazables en la caja fuerte de la aplicación.

## Próximos pasos

[Enricher](https://github.com/stranno/Enricher) preparará las subidas masivas desde Windows. Recall hará copias de las carpetas seleccionadas, publicará catálogos incrementales y mostrará los elementos pendientes de catalogar. [Relay](https://github.com/stranno/Relay) y [Replay](https://github.com/stranno/Replay) sirven de referencia para la reproducción remota y la indexación.

## Código y créditos

Basado en [Aves Libre 1.15.14](https://github.com/deckerst/aves/tree/v1.15.14), de Thibault Deckers y colaboradores. Consulta la [licencia BSD de tres cláusulas](./LICENSE). Las dependencias conservan sus licencias respectivas. El selector de idiomas reutiliza los SVG originales de [PocketGamer-iOS](https://github.com/stranno/PocketGamer-iOS).

Las [instrucciones de compilación y pruebas](./docs/BUILD.md) detallan los requisitos de Flutter y Android.
