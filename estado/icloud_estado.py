#!/usr/bin/env python3
"""Publica el estado de cada archivo de iCloud Drive para los iconos de Dolphin.

Cada pocos segundos mira:
  - la caché de rclone (qué archivos están bajados enteros o a medias), y
  - la cola de subidas del montaje (qué se está subiendo),
y escribe un JSON en $XDG_RUNTIME_DIR/icloud-drive/estado.json que lee el complemento de Dolphin.
Solo reescribe el archivo cuando algo cambia.

Estados: "local" (bajado entero), "parcial" (solo trozos, p. ej. por una miniatura),
"subiendo" (en la cola de subida). Lo que no aparece está solo en la nube.
Las carpetas llevan "local" si todo lo de dentro está bajado, "subiendo" si algo sube,
y "parcial" si hay de todo.
"""
from __future__ import annotations

import http.client
import json
import os
import socket
import sys
import time
from pathlib import Path

HOME = Path.home()
MONTAJE = HOME / "iCloud Drive"
CACHE_RAIZ = Path(os.environ.get("XDG_CACHE_HOME") or HOME / ".cache") / "rclone-icloud"
ESTADO_DIR = Path(os.environ.get("XDG_STATE_HOME") or HOME / ".local/state") / "icloud-drive"
CACHE = CACHE_RAIZ / "vfs/icloud"
PAPELERA = f".Trash-{os.getuid()}"  # archivo vacío que impide que KDE guarde su papelera dentro de iCloud
RUNTIME = Path(os.environ.get("XDG_RUNTIME_DIR", f"/run/user/{os.getuid()}"))
SOCKET = RUNTIME / "icloud-drive.sock"
SALIDA = RUNTIME / "icloud-drive" / "estado.json"
INTERVALO = float(os.environ.get("ICLOUD_ESTADO_INTERVALO", "3"))


class _UnixHTTP(http.client.HTTPConnection):
    def __init__(self, ruta: Path, espera: float):
        super().__init__("localhost", timeout=espera)
        self._ruta = str(ruta)

    def connect(self):
        self.sock = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
        self.sock.settimeout(self.timeout)
        self.sock.connect(self._ruta)


def rc(metodo: str, espera: float = 5) -> dict | None:
    try:
        c = _UnixHTTP(SOCKET, espera)
        c.request("POST", "/" + metodo)
        r = c.getresponse()
        cuerpo = r.read()
        c.close()
        return json.loads(cuerpo) if r.status == 200 else None
    except (OSError, ValueError, http.client.HTTPException):
        return None


def archivos_en_cache() -> dict[str, str]:
    estados: dict[str, str] = {}
    if not CACHE.is_dir():
        return estados
    for raiz, _dirs, nombres in os.walk(CACHE):
        for n in nombres:
            p = Path(raiz) / n
            try:
                st = p.stat()
            except OSError:
                continue
            rel = str(p.relative_to(CACHE))
            if st.st_size == 0:
                estados[rel] = "local"
                continue
            en_disco = st.st_blocks * 512
            # el sistema de archivos redondea a bloques: con >= 98 % lo damos por entero
            estados[rel] = "local" if en_disco >= st.st_size * 0.98 else "parcial"
    return estados


def subidas() -> set[str] | None:
    r = rc("vfs/queue")
    if r is None:
        return None
    return {item.get("name", "") for item in r.get("queue", []) if item.get("name")}


_lista: list[str] = []
_lista_hora = 0.0
LISTA_CADA = 30.0  # recorrer el montaje entero cuesta ~0,3 s: no en cada vuelta


def todos_los_archivos(forzar: bool = False) -> list[str]:
    """Lista de archivos del montaje (sale de la lista en memoria de rclone: no baja nada)."""
    global _lista, _lista_hora
    if forzar or time.monotonic() - _lista_hora > LISTA_CADA:
        lista = []
        for raiz, _dirs, nombres in os.walk(MONTAJE):
            for n in nombres:
                rel = str((Path(raiz) / n).relative_to(MONTAJE))
                if rel != PAPELERA:
                    lista.append(rel)
        _lista, _lista_hora = lista, time.monotonic()
    return _lista


def calcular() -> dict | None:
    if not os.path.ismount(MONTAJE):
        return None
    cola = subidas()
    if cola is None:
        return None
    archivos = archivos_en_cache()
    for nombre in cola:
        archivos[nombre] = "subiendo"
    # solo los archivos que existen en el montaje (la caché puede tener restos viejos)
    existentes = todos_los_archivos()
    # un archivo bajado o subido que aún no está en la lista: recorrer de nuevo
    # (como mucho cada 5 s, por si la caché guarda restos de algo que ya no existe)
    conocidos = set(existentes)
    if time.monotonic() - _lista_hora > 5 and any(a not in conocidos for a in archivos):
        existentes = todos_los_archivos(forzar=True)
    estado = {a: archivos[a] for a in existentes if a in archivos}

    # carpetas: cuántos archivos tiene cada una y cuántos en cada estado
    total: dict[str, int] = {}
    cuenta: dict[str, dict[str, int]] = {}
    for a in existentes:
        partes = a.split("/")[:-1]
        for i in range(1, len(partes) + 1):
            d = "/".join(partes[:i])
            total[d] = total.get(d, 0) + 1
            if a in estado:
                c = cuenta.setdefault(d, {})
                c[estado[a]] = c.get(estado[a], 0) + 1
    for d, c in cuenta.items():
        if c.get("subiendo"):
            estado[d] = "subiendo"
        elif c.get("local", 0) == total[d]:
            estado[d] = "local"
        else:
            estado[d] = "parcial"
    return {"version": 1, "raiz": str(MONTAJE), "archivos": estado}


def escribir(datos: dict) -> None:
    SALIDA.parent.mkdir(parents=True, exist_ok=True)
    tmp = SALIDA.with_suffix(".tmp")
    tmp.write_text(json.dumps(datos, ensure_ascii=False, sort_keys=True))
    os.replace(tmp, SALIDA)


MANTENER = ESTADO_DIR / "mantener.txt"
MANTENER_CADA = 600.0


def reponer_mantenidos(estado: dict[str, str]) -> None:
    """Vuelve a bajar lo marcado «Mantener en este equipo» que la caché haya soltado."""
    if not MANTENER.exists():
        return
    lineas = MANTENER.read_text().splitlines()
    todo = "" in lineas  # "" = iCloud Drive entero
    marcados = [m for m in lineas if m]
    for a in todos_los_archivos():
        if estado.get(a) == "local":
            continue
        if todo or any(a == m or a.startswith(m + "/") for m in marcados):
            try:
                with open(MONTAJE / a, "rb") as f:
                    while f.read(4 << 20):
                        pass
            except OSError:
                pass


def main() -> None:
    import threading
    anterior = None
    ultimo_reponer = 0.0
    hilo: threading.Thread | None = None
    while True:
        if (anterior and not anterior.get("sin_montaje")
                and time.monotonic() - ultimo_reponer > MANTENER_CADA
                and (hilo is None or not hilo.is_alive())):
            ultimo_reponer = time.monotonic()
            hilo = threading.Thread(target=reponer_mantenidos,
                                    args=(dict(anterior["archivos"]),), daemon=True)
            hilo.start()
        datos = calcular()
        if datos is None:
            datos = {"version": 1, "raiz": str(MONTAJE), "archivos": {}, "sin_montaje": True}
        if datos != anterior:
            escribir(datos)
            anterior = datos
        if "--una-vez" in sys.argv:
            print(json.dumps(datos, ensure_ascii=False, indent=1))
            return
        time.sleep(INTERVALO)


if __name__ == "__main__":
    main()
