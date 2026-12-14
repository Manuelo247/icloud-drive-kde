# Instalar iCloud Drive en KDE

Todo se instala en tu cuenta, sin `sudo` (salvo los paquetes del paso 1). Lo que hace cada pieza está
en el [README](README.md).

## 0. Antes de empezar

- **Sistema:** Arch Linux o derivada (probado en CachyOS) con **KDE Plasma 6** y sesión de systemd de
  usuario (lo normal en Plasma).
- **En el iPhone:** *Ajustes → [tu nombre] → iCloud → Acceder a datos de iCloud en la web* activado.
- **Protección avanzada de datos** de Apple desactivada (con ella puede no funcionar; ver README).
- Tener a mano la **contraseña normal** del Apple ID y el iPhone para recibir el código.

## 1. Paquetes

Puedes saltarte este paso: el instalador (paso 2) mira qué falta y te ofrece instalarlo con
`sudo pacman` (te pedirá tu contraseña). Si prefieres hacerlo antes, a mano:

```bash
sudo pacman -S --needed cmake make gcc qt6-base kio kcoreaddons kconfig \
    rclone fuse3 python curl libnotify psmisc kdialog qt6-declarative kirigami dolphin
```

| Paquete | Para qué | Probado con |
|---|---|---|
| `cmake`, `make`, `gcc` | compilar los complementos de Dolphin | cmake 4.5.1 |
| `qt6-base`, `kio`, `kcoreaddons` | bibliotecas de los complementos | qt6-base 6.12.1, kio 6.32.0 |
| `kconfig` | `kreadconfig6`/`kwriteconfig6`: el tope de miniaturas en `kdeglobals` | 6.32.0 |
| `rclone` | el montaje de iCloud Drive. **Mínimo 1.76.0** (el instalador se niega con una más vieja) | 1.76.0 |
| `fuse3` | `fusermount3`, para montar y desmontar | 3.18 |
| `python` | programa de estado y acciones del clic derecho (solo biblioteca estándar) | 3.14 |
| `curl` | pedir a rclone que recargue la lista | 8.23 |
| `libnotify` | `notify-send`: avisos de escritorio | 0.8.9 |
| `psmisc` | `fuser`: saber si un archivo está abierto antes de liberarlo | 23.7 |
| `qt6-declarative`, `kirigami` | la ventana para conectar con Apple (correo, contraseña y código) | 6.12.1 · 6.32.0 |
| `kdialog` | ventanas de error y alguna pregunta inesperada de Apple | 26.08.3 |
| `dolphin` | el explorador de archivos donde se ven emblemas y menú | 26.08.3 |

`extra-cmake-modules` **no** hace falta. `systemd` y `util-linux` ya vienen con cualquier Arch.

## 2. Instalar

Abre **Dolphin una vez** antes (crea el archivo de la barra lateral donde va la entrada «iCloud Drive»).
Luego, desde la carpeta del repo:

```bash
SECO=si ./instalar.sh   # opcional: solo dice lo que haría
./instalar.sh
```

**En un equipo que comparte más gente** (o al que entras por ssh con la cuenta de otra persona):
`SOLO_ESCRITORIO=si ./instalar.sh` hace que iCloud Drive se monte solo con la sesión de escritorio y se
desmonte al cerrarla; entrar a la cuenta por ssh no lo monta. No lo uses si algo tuyo escribe en
`~/iCloud Drive` sin sesión de escritorio (tareas de noche, un modo servidor): no estaría montado. La
elección se recuerda al volver a correr el instalador; `SOLO_ESCRITORIO=no` la quita. Con la carpeta
desmontada (en cualquier modo) es de solo lectura, para que nada se guarde ahí sin subirse.

El instalador:

1. comprueba los programas del paso 1 y la versión de rclone;
2. compila los dos complementos de Dolphin (en `~/.cache/icloud-drive-build`) y los instala en
   `~/.local/lib/qt6/plugins/kf6/`; compila también el lanzador de la ventana de conexión, que le
   pone el icono de iCloud;
3. copia los programas a `~/.local/share/icloud-drive/` y los iconos a `~/.local/share/icons/hicolor/`;
4. escribe las unidades de systemd en `~/.config/systemd/user/` y la ruta de los complementos en
   `~/.config/environment.d/icloud-drive.conf`;
5. pone el tope de miniaturas en `kdeglobals` (solo si no tenías un valor propio);
6. añade «iCloud Drive» a la barra de Dolphin (con copia `user-places.xbel.bak` la primera vez);
7. activa los servicios y, si ya existe la conexión `icloud` (por ejemplo al reinstalar), monta
   iCloud Drive;
8. en ese caso, crea dentro de iCloud Drive el archivo vacío `.Trash-<tu uid>` que impide que KDE meta su papelera
   ahí.

Se puede volver a correr cuando quieras (por ejemplo tras actualizar el repo): lo que ya está igual no
se toca. Respeta `XDG_DATA_HOME`, `XDG_CONFIG_HOME`, `XDG_STATE_HOME` y `XDG_CACHE_HOME` si los usas.

**Cierra sesión y vuelve a entrar** (antes o después del paso 3, da igual). Solo lo necesitan las
nubes y el clic derecho de Dolphin: Dolphin solo ve los complementos nuevos en una sesión nueva.

Si tienes activo el buscador de archivos de KDE (Baloo), excluye la carpeta para que no la baje entera:

```bash
balooctl6 config add excludeFolders "$HOME/iCloud Drive"
```

## 3. Conectar con iCloud (lo haces tú, una vez)

Abre **Conectar iCloud Drive** desde el menú de aplicaciones, o desde la terminal:

```bash
~/.local/share/icloud-drive/sesion/icloud_conectar.sh
```

Se abre una ventana: escribe tu correo de Apple y tu contraseña **normal** (no una de app), y después
el **código de 6 cifras** que aparece en el iPhone, en los cuadritos. Al terminar sale el aviso
«iCloud Drive conectado» y la carpeta `~/iCloud Drive` ya está montada. La contraseña no se guarda en ningún archivo de este proyecto (rclone la
guarda en su configuración, ver abajo). Para ver la ventana sin conectar nada:
`SIMULAR=si ~/.local/share/icloud-drive/sesion/icloud_conectar.sh`.

**Si la ventana falla**, hazlo en la terminal con `rclone config`:

1. `n` (nueva conexión) y como nombre exactamente **`icloud`**.
2. Tipo de almacenamiento: **`iclouddrive`** (iCloud Drive and Photos).
3. `apple_id`: tu correo de Apple. `password`: tu contraseña **normal** (no una de app).
4. Deja lo demás como viene (servicio `drive`) y confirma.
5. Te pedirá el **código de 6 cifras** que aparece en el iPhone.

Compruébalo:

```bash
rclone lsd icloud:
```

Debe listar tus carpetas de iCloud Drive. Si lo hiciste por la terminal, vuelve a correr
`./instalar.sh`: ahora sí monta la carpeta. La conexión queda en `~/.config/rclone/rclone.conf`, que
contiene la sesión con Apple y la contraseña ofuscada (no cifrada): no lo compartas ni lo subas a
ningún repositorio.

## 4. Comprobar que funciona

```bash
systemctl --user status icloud-drive icloud-drive-estado --no-pager   # los dos «active (running)»
findmnt "$HOME/iCloud Drive"                                           # tipo fuse.rclone
ls "$HOME/iCloud Drive"                                                # tus carpetas
head -c 300 "$XDG_RUNTIME_DIR/icloud-drive/estado.json"; echo          # el estado que lee Dolphin
systemctl --user list-timers 'icloud-drive-*' --no-pager               # refresco y sesión
```

En Dolphin, dentro de «iCloud Drive»:

- los archivos que no has abierto llevan una nube con flecha hacia abajo arriba a la derecha;
- al abrir uno, la nube desaparece en unos segundos;
- el clic derecho muestra «Descargar ahora», «Mantener descargado» o «Eliminar descarga», y siempre
  «Actualizar desde iCloud»;
- fuera de iCloud Drive esas opciones no aparecen.

El registro de rclone está en `~/.local/state/icloud-drive/rclone.log`.

Para ver el aviso de sesión sin esperar: `~/.local/share/icloud-drive/sesion/icloud_sesion.sh`
(solo avisa si quedan 5 días o menos, o si la sesión ya falló).

## 5. Renovar la sesión (cada 30 días)

Pulsa **Renovar ahora** en el aviso: se abre la misma ventana del paso 3. O ábrela tú:
`~/.local/share/icloud-drive/sesion/icloud_conectar.sh`.

También está en el menú de aplicaciones: **Conectar iCloud Drive**.

La casilla **«Avisarme antes de que caduque la sesión»** de la ventana enciende o apaga ese aviso (se
aplica al pulsar «Continuar»). Sin la ventana:

```bash
systemctl --user disable --now icloud-drive-sesion.timer   # apagar el aviso
systemctl --user enable --now icloud-drive-sesion.timer    # encenderlo
```

Con el aviso apagado, cuando caduque la sesión la carpeta deja de subir y bajar sin decir nada.

Si la ventana falla, en la terminal:

```bash
rclone config reconnect icloud:
date +%F > ~/.local/state/icloud-drive/sesion-desde
systemctl --user restart icloud-drive
```

## 6. Actualizar

```bash
git pull
./instalar.sh
systemctl --user restart icloud-drive   # para que el montaje use la unidad nueva
```

## 7. Desinstalar

```bash
SECO=si ./desinstalar.sh   # opcional: solo dice lo que haría
./desinstalar.sh
```

**Antes, espera a que no quede nada subiéndose** (ningún emblema de nube con flecha hacia arriba en
Dolphin); el desinstalador lo comprueba y se niega si queda algo en la cola de subida (`FORZAR=si`
para saltarlo). Luego para los servicios y quita complementos, programas,
iconos, unidades, la ruta de complementos, la entrada de Dolphin y el tope de miniaturas si lo había
puesto el instalador. **No toca** tus archivos en iCloud ni la conexión de rclone.

Por defecto deja la caché (`~/.cache/rclone-icloud`) y el estado (`~/.local/state/icloud-drive`).
Para quitarlos también:

```bash
BORRAR_CACHE=si BORRAR_ESTADO=si ./desinstalar.sh
```

Para borrar además la conexión con Apple: `rclone config delete icloud`. El archivo vacío
`.Trash-<uid>` sigue dentro de iCloud Drive; bórralo desde icloud.com si ya no lo quieres.

## Problemas comunes

| Síntoma | Causa probable | Qué hacer |
|---|---|---|
| No salen emblemas ni el menú | La sesión no tiene la ruta de los complementos | Cerrar sesión y volver a entrar; `echo $QT_PLUGIN_PATH` debe incluir `~/.local/lib/qt6/plugins` |
| La ventana de conexión o su entrada del menú salen con «?» o con el logo de Qt | La barra de tareas no ha recargado los iconos, o falta el lanzador | Cerrar sesión y volver a entrar; si sigue, volver a correr `./instalar.sh` (compila el lanzador) |
| No salen miniaturas | Tope de miniaturas de carpetas de red en 0 | `kreadconfig6 --file kdeglobals --group PreviewSettings --key MaximumRemoteSize` debe dar 20971520 |
| «No hay papelera» al borrar | A propósito (ver README) | Mayús+Supr; se recupera 30 días desde icloud.com |
| La carpeta aparece vacía | Montaje caído o sesión caducada | `systemctl --user status icloud-drive` y el final de `rclone.log`; renovar (paso 5) |
| Algo subido desde el iPhone no aparece | La lista se recarga cada 10 min | Clic derecho → «Actualizar desde iCloud», y F5 en Dolphin |
