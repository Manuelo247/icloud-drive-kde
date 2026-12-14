#!/usr/bin/env python3
"""Acciones del clic derecho en iCloud Drive, como el Finder: «Descargar ahora» (bajar),
«Mantener descargado» (mantener), «Eliminar descarga» (liberar) y «Actualizar desde iCloud»
(actualizar: vuelve a pedir la lista a iCloud sin esperar la recarga de cada 10 min).

Garantía: NUNCA borra nada de iCloud ni toca el montaje para escribir. «Liberar» solo borra la copia
local que guarda rclone en su caché (~/.cache/rclone-icloud), y solo si el archivo no está abierto ni subiéndose.

Uso: icloud_accion.py bajar|mantener|liberar|actualizar <rutas dentro de ~/iCloud Drive>...
"""
from __future__ import annotations

import os
import subprocess
import sys
from pathlib import Path
from urllib.parse import quote

sys.path.insert(0, str(Path(__file__).resolve().parent))
from icloud_estado import CACHE, CACHE_RAIZ, ESTADO_DIR, MONTAJE, PAPELERA, rc  # noqa: E402

META = CACHE_RAIZ / "vfsMeta/icloud"
MANTENER = ESTADO_DIR / "mantener.txt"
OCULTO = PAPELERA  # archivo vacío que impide que KDE guarde su papelera dentro de iCloud


def avisar(titulo: str, texto: str, icono: str = "folder-cloud") -> None:
    subprocess.run(["notify-send", "-a", "iCloud Drive", "-i", icono, titulo, texto], check=False)


def relativa(p: str) -> str | None:
    """Ruta relativa a la raíz de iCloud Drive, o None si está fuera."""
    try:
        absoluta = Path(os.path.abspath(p))
        rel = absoluta.relative_to(MONTAJE)
    except ValueError:
        return None
    s = str(rel)
    if s.startswith(".."):
        return None
    return "" if s in ("", ".") else s  # "" = iCloud Drive entero


def archivos_de(rel: str) -> list[str]:
    """El archivo, o todos los archivos dentro de la carpeta (lista en memoria: no baja nada)."""
    p = MONTAJE / rel if rel else MONTAJE
    if p.is_dir():
        return [a for a in (str((Path(r) / n).relative_to(MONTAJE)) for r, _d, ns in os.walk(p) for n in ns)
                if a != OCULTO]
    return [rel]


def dentro_de(base: Path, objetivo: Path) -> bool:
    base_r, obj_r = os.path.realpath(base), os.path.realpath(objetivo)
    return os.path.commonpath([base_r, obj_r]) == base_r and obj_r != base_r


def leer_lista() -> list[str]:
    return MANTENER.read_text().splitlines() if MANTENER.exists() else []


def guardar_lista(items: list[str]) -> None:
    MANTENER.parent.mkdir(parents=True, exist_ok=True)
    MANTENER.write_text("".join(f"{i}\n" for i in sorted(set(items))))


def mantener(rels: list[str], fijar: bool = True) -> None:
    """Baja los archivos; con fijar=True además quedan marcados para no soltarse nunca."""
    if fijar:
        guardar_lista(leer_lista() + rels)
    archivos = [a for r in rels for a in archivos_de(r)]
    fallos = 0
    for a in archivos:
        try:
            with open(MONTAJE / a, "rb") as f:
                while f.read(4 << 20):
                    pass
        except OSError:
            fallos += 1
    n = len(archivos) - fallos
    texto = f"{n} archivo(s) disponibles sin conexión."
    if fallos:
        texto += f" {fallos} no se pudieron bajar."
    avisar("Descargado" if not fijar else "Mantener descargado", texto, "icloud-mantener-descargado" if fijar else "icloud-descargar-ahora")


def liberar(rels: list[str]) -> None:
    quitar = set(rels)
    guardar_lista([i for i in leer_lista()
                   if not any(q == "" or i == q or i.startswith(q + "/") for q in quitar)])
    cola = rc("vfs/queue")
    if cola is None:
        avisar("No se liberó nada", "El montaje de iCloud Drive no responde.", "emblem-error")
        return
    subiendo = {i.get("name") for i in cola.get("queue", [])}
    liberados = saltados = fallidos = 0
    for a in [a for r in rels for a in archivos_de(r)]:
        datos, meta = CACHE / a, META / a
        if not datos.exists() and not meta.exists():
            continue
        # cinturón: solo se borra dentro de la caché, nunca en el montaje
        if not (dentro_de(CACHE, datos) and dentro_de(META, meta)):
            saltados += 1
            continue
        if a in subiendo:
            saltados += 1
            continue
        abierto = subprocess.run(["fuser", "-s", str(MONTAJE / a)], check=False).returncode == 0
        if abierto:
            saltados += 1
            continue
        try:
            for f in (datos, meta):
                if f.is_dir() and not f.is_symlink():
                    raise IsADirectoryError(str(f))  # resto raro: no se toca
                f.unlink(missing_ok=True)
            liberados += 1
        except OSError:
            fallidos += 1
    texto = f"{liberados} archivo(s) quedan solo en iCloud."
    if saltados:
        texto += f" {saltados} se dejaron porque están abiertos o subiéndose."
    if fallidos:
        texto += f" {fallidos} no se pudieron liberar."
    avisar("Descarga eliminada", texto, "icloud-eliminar-descarga")


def carpeta_de(rel: str) -> str:
    """La carpeta a recargar: la misma si es carpeta, la que lo contiene si es archivo ("" = la raíz)."""
    if not rel or (MONTAJE / rel).is_dir():
        return rel
    padre = str(Path(rel).parent)
    return "" if padre == "." else padre


def actualizar(rels: list[str]) -> None:
    fallos = 0
    for c in sorted({carpeta_de(r) for r in rels}):
        metodo = "vfs/refresh?recursive=true" + (f"&dir={quote(c)}" if c else "")
        r = rc(metodo, espera=300)  # recargar todo iCloud tarda ~10 s; {"result": {"<carpeta>": "OK" | "<error>"}}
        if not r or any(v != "OK" for v in r.get("result", {}).values()):
            fallos += 1
    if fallos:
        avisar("No se pudo actualizar", "¿Está montado iCloud Drive? Revisa la conexión.", "emblem-error")
    else:
        avisar("iCloud Drive actualizado", "La lista ya muestra lo último de iCloud.", "view-refresh")


def main() -> None:
    if len(sys.argv) < 3 or sys.argv[1] not in ("bajar", "mantener", "liberar", "actualizar"):
        sys.exit(__doc__)
    rels = [r for r in (relativa(p) for p in sys.argv[2:]) if r is not None]
    if not rels:
        avisar("Nada que hacer", "Esa acción solo sirve dentro de iCloud Drive.", "emblem-error")
        return
    if sys.argv[1] == "actualizar":
        actualizar(rels)
    elif sys.argv[1] == "liberar":
        liberar(rels)
    else:
        mantener(rels, fijar=sys.argv[1] == "mantener")


if __name__ == "__main__":
    main()
