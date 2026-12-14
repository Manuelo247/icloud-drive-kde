# iCloud Drive en KDE

iCloud Drive como una carpeta más de Linux (`~/iCloud Drive`), con los archivos **bajo demanda** como en
la Mac: se ven todos los nombres y carpetas sin bajar nada, y cada archivo se baja solo cuando lo abres.
Dolphin muestra qué está solo en la nube y qué se está subiendo, y el clic derecho tiene las mismas
opciones que el Finder.

Probado en Arch (CachyOS) con KDE Plasma 6 y Dolphin 26.08. Cómo instalarlo: [INSTALAR.md](INSTALAR.md).

## Qué hace

- **Monta iCloud Drive en `~/iCloud Drive`** al iniciar sesión, con [rclone](https://rclone.org/iclouddrive/).
  Navegar no baja nada; abrir un archivo lo baja; guardar uno lo sube en segundo plano (a los ~5 s).
  Leer solo un trozo de un archivo grande (para una miniatura de vídeo, por ejemplo) baja solo ese trozo.
- **Caché local acotada:** lo bajado se guarda en `~/.cache/rclone-icloud`, como mucho 3 GB y 7 días, y
  siempre deja al menos 3 GB libres en el disco. Si hace falta sitio, se suelta lo más viejo.
- **Emblemas en Dolphin**, arriba a la derecha de cada icono, como en la Mac:
  - sin emblema: el archivo está en este equipo;
  - nube con flecha hacia abajo: está solo en iCloud (o bajado a medias);
  - nube con flecha hacia arriba: se está subiendo.
  Las carpetas llevan la nube si algo de dentro no está bajado.
- **Clic derecho dentro de iCloud Drive** (solo ahí), con las palabras del Finder y solo lo que aplica:
  - **Descargar ahora**: baja lo elegido (la caché lo puede soltar más adelante);
  - **Mantener descargado**: lo baja y lo apunta para que siempre esté en el equipo; si la caché lo
    suelta, se vuelve a bajar solo (se revisa cada 10 min);
  - **Eliminar descarga**: borra **solo la copia local**. El archivo sigue en iCloud. No se toca si
    está abierto o subiéndose.
  - **Actualizar desde iCloud**: vuelve a pedir a iCloud la lista de esa carpeta (o de la que contiene
    el archivo) sin esperar la recarga automática.
- **Recarga la lista de archivos cada 10 minutos**, porque iCloud no avisa de los cambios: algo que
  subas desde el iPhone tarda hasta 10 min en aparecer (o al momento con «Actualizar desde iCloud»).
- **Aviso de sesión:** cada 6 h revisa la sesión con Apple. Avisa desde el día 25 (la sesión dura 30)
  o en cuanto el registro muestra que Apple la rechazó. El aviso trae un botón **Renovar ahora** que
  abre una ventana para volver a iniciar sesión (correo, contraseña y el código en cuadritos).
- **Acceso en la barra lateral de Dolphin** («iCloud Drive»).
- **Miniaturas** de archivos de hasta 20 MB (KDE por defecto no hace miniaturas en carpetas de red).

## Límites (léelos antes de fiarte)

- **El conector de iCloud de rclone es experimental** (rclone lo clasifica como «Tier 4»). Hay
  reportes de fallos al subir archivos muy grandes.
- **La sesión con Apple dura 30 días.** Se inicia con la **contraseña normal** del Apple ID y el
  código que llega al iPhone; Apple **no acepta contraseñas de app** aquí. Al caducar, nada se sube ni
  se baja hasta renovarla (`rclone config reconnect icloud:` o el botón del aviso).
- **Sin internet la carpeta no sirve**, salvo lo que ya esté en la caché.
- **No hay aviso de cambios:** lo que cambia en iCloud desde otro aparato aparece en hasta 10 min.
- **La papelera de KDE está bloqueada a propósito dentro de iCloud Drive.** Si no, KDE crea una
  carpeta `.Trash-<uid>` dentro de iCloud y la sube. Para borrar algo: **Mayús+Supr**. Lo borrado
  desde Linux va a «Eliminado recientemente» en icloud.com y se puede recuperar durante 30 días.
- **La Protección avanzada de datos de Apple puede romperlo.** La documentación de rclone dice que
  la soporta, pero hay reportes de lo contrario. Si la activas, esto es lo primero que se rompe.
- En el iPhone tiene que estar activado *Ajustes → [tu nombre] → iCloud → Acceder a datos de iCloud
  en la web*.
- **Buscar por nombre funciona sin bajar nada; buscar dentro del contenido, no.** Si usas el buscador
  de archivos de KDE (Baloo), excluye `~/iCloud Drive`: si no, lo recorre y lo baja entero.
- El emblema de «parcial» y el de «solo en la nube» son el mismo: Dolphin no distingue entre algo
  bajado a medias y algo no bajado.
- La conexión de rclone tiene que llamarse `icloud` y el montaje está fijo en `~/iCloud Drive`.

## Cómo está hecho

| Pieza | Qué hace | Dónde vive en el repo |
|---|---|---|
| Servicio `icloud-drive` | `rclone mount` con caché completa; se controla por un socket local | `systemd/icloud-drive.service` |
| Servicio `icloud-drive-estado` | Mira la caché y la cola de subidas de rclone cada 3 s y escribe el estado de cada archivo en `$XDG_RUNTIME_DIR/icloud-drive/estado.json`; también vuelve a bajar lo marcado «Mantener descargado» | `estado/icloud_estado.py` |
| Temporizador `icloud-drive-refresco` | Pide a rclone que recargue la lista cada 10 min | `systemd/icloud-drive-refresco.*` |
| Temporizador `icloud-drive-sesion` | Lanza el aviso de sesión cada 6 h | `sesion/icloud_sesion.sh`, `systemd/icloud-drive-sesion.*` |
| Complemento de emblemas | Dolphin lo consulta por cada icono; responde desde memoria leyendo el JSON, nunca toca la red | `dolphin/icloudoverlay.cpp` |
| Complemento de clic derecho | Muestra las cuatro opciones y llama al programa de acciones | `dolphin/icloudacciones.cpp` |
| Programa de acciones | Bajar, mantener y liberar. Liberar borra solo dentro de la caché de rclone | `estado/icloud_accion.py` |
| Ventana de conexión | Pide correo, contraseña y el código de 6 cifras (en cuadritos) y se los da a rclone por su modo por pasos; casilla para encender o apagar el aviso de sesión. En el menú de aplicaciones como «Conectar iCloud Drive» | `sesion/icloud_conectar.sh`, `sesion/conectar.qml` |
| Lanzador de la ventana | Abre `conectar.qml` con el icono de iCloud (el runtime `qml` de Qt pondría su logo) | `conectar/` |
| Iconos | Emblemas y acciones del menú, y el icono de la app; dibujos propios | `iconos/` |

Lo que se guarda en tu cuenta:

- `~/.cache/rclone-icloud/`: la caché de archivos bajados.
- `~/.local/state/icloud-drive/`: registro de rclone (`rclone.log`), lista de «Mantener descargado»
  (`mantener.txt`) y fecha del último inicio de sesión (`sesion-desde`).
- `~/.config/rclone/rclone.conf`: la conexión con Apple (la crea `rclone config`, no este proyecto).

### Detalles que costó averiguar

- **Dolphin carga los complementos de emblemas con `QPluginLoader` + `qobject_cast`**: la clase lleva
  `Q_PLUGIN_METADATA`, no se registra con `KPluginFactory`. Los de clic derecho sí van por
  `KPluginFactory`. `dolphin/prueba.cpp` y `dolphin/prueba_menu.cpp` cargan igual que Dolphin para
  comprobarlo sin abrirlo (`cmake --build ~/.cache/icloud-drive-build --target prueba prueba_menu`
  tras instalar).
- **Dolphin 26.08 solo dibuja los 3 primeros emblemas**, en este orden: abajo a la derecha, arriba a
  la izquierda, arriba a la derecha. Por eso el complemento devuelve dos huecos vacíos y luego el
  emblema.
- **Los tipos de archivo del menú van dentro de `KPlugin`** (`KPlugin.MimeTypes` en
  `icloudacciones.json`); fuera de ahí KDE no los lee y el menú no aparece.
- **KDE trata el montaje de rclone como carpeta «lenta» (de red)** y no hace miniaturas ahí: el
  instalador pone `[PreviewSettings] MaximumRemoteSize=20971520` en `kdeglobals` (vale para todas
  las carpetas de red).
- **Los complementos se instalan en `~/.local/lib/qt6/plugins`** y Plasma los encuentra por
  `QT_PLUGIN_PATH` (`~/.config/environment.d/icloud-drive.conf`); por eso hay que cerrar y abrir
  sesión tras instalar.
- **«Eliminar descarga» con el montaje vivo es seguro** si el archivo no está abierto ni subiéndose:
  rclone lo vuelve a bajar al pedirlo, con el contenido idéntico (comprobado).

## Origen de las ideas y licencias

- **[ducksdrive](https://github.com/Patopatetico2-lab/ducksdrive)** (MIT): de su
  `ducksdrive/system/filemanager_integration.py` se adaptó cómo añadir la entrada a la barra lateral de
  Dolphin sin estropear el archivo de KDE. Está en `instalar/lugares.py`, con su aviso de copyright y
  su licencia completa en `instalar/LICENSE.ducksdrive`.
- **[rclone-desktop-integration](https://github.com/lfgranja/rclone-desktop-integration)** (AGPL-3.0):
  solo se tomó la **idea** de que el complemento de emblemas lea un JSON que publica otro programa y
  responda desde memoria. El código de este repo está escrito desde cero; no contiene código suyo.

Licencia de este proyecto: MIT (ver `LICENSE`).
