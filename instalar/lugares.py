#!/usr/bin/env python3
"""Añade o quita «iCloud Drive» en la barra lateral de Dolphin (user-places.xbel).

Uso: lugares.py añadir|quitar <carpeta> [<título>]

Adaptado de ducksdrive (https://github.com/Patopatetico2-lab/ducksdrive,
ducksdrive/system/filemanager_integration.py), Copyright (c) 2026 Arthur, licencia MIT: el texto
completo está en LICENSE.ducksdrive, en esta misma carpeta. Lo que se tomó: registrar los prefijos XML del archivo antes de reescribirlo (si no, ElementTree
convierte los de KDE en ns0:/ns1: y Dolphin deja de leer las entradas que ya había), conservar el
DOCTYPE, una copia .bak la primera vez y escritura atómica.
"""
from __future__ import annotations

import os
import re
import shutil
import sys
import tempfile
import time
import urllib.parse
import xml.etree.ElementTree as ET

NS_BOOKMARK = "http://www.freedesktop.org/standards/desktop-bookmarks"
ET.register_namespace("bookmark", NS_BOOKMARK)
ET.register_namespace("kdepriv", "http://www.kde.org/kdepriv")
ET.register_namespace("mime", "http://www.freedesktop.org/standards/shared-mime-info")

XBEL = os.path.join(os.environ.get("XDG_DATA_HOME") or os.path.expanduser("~/.local/share"),
                    "user-places.xbel")


def _registrar_prefijos() -> str | None:
    with open(XBEL, encoding="utf-8", errors="replace") as f:
        cabeza = f.read(8192)
    for prefijo, uri in re.findall(r'xmlns:([A-Za-z0-9_.-]+)\s*=\s*"([^"]+)"', cabeza):
        ET.register_namespace(prefijo, uri)
    m = re.search(r"<!DOCTYPE\s+[^>]+>", cabeza)
    return m.group(0) if m else None


def _escribir(arbol: ET.ElementTree, doctype: str | None) -> None:
    bak = XBEL + ".bak"
    if not os.path.exists(bak):
        shutil.copy2(XBEL, bak)
    ET.indent(arbol, space=" ")
    texto = ET.tostring(arbol.getroot(), encoding="unicode")
    cabecera = '<?xml version="1.0" encoding="UTF-8"?>\n' + (doctype + "\n" if doctype else "")
    destino = os.path.realpath(XBEL)
    fd, tmp = tempfile.mkstemp(prefix=".icloud-drive-", dir=os.path.dirname(destino))
    with os.fdopen(fd, "w", encoding="utf-8") as f:
        f.write(cabecera + texto + "\n")
    shutil.copymode(destino, tmp)
    os.replace(tmp, destino)


def main() -> int:
    if len(sys.argv) < 3 or sys.argv[1] not in ("añadir", "quitar"):
        print(__doc__.split("\n\n")[1], file=sys.stderr)
        return 2
    accion, carpeta = sys.argv[1], os.path.abspath(sys.argv[2])
    titulo = sys.argv[3] if len(sys.argv) > 3 else os.path.basename(carpeta)
    href = "file://" + urllib.parse.quote(carpeta)
    if not os.path.exists(XBEL):
        # Dolphin no se ha abierto nunca: el archivo no existe y Dolphin lo creará con sus entradas.
        print(f"No existe {XBEL}: abre Dolphin una vez y vuelve a correr el instalador.")
        return 0
    doctype = _registrar_prefijos()
    arbol = ET.parse(XBEL, parser=ET.XMLParser(target=ET.TreeBuilder(insert_comments=True)))
    raiz = arbol.getroot()
    existentes = [b for b in raiz.findall("bookmark") if b.get("href") == href]
    if accion == "añadir":
        if existentes:
            print("La entrada ya estaba en la barra de Dolphin.")
            return 0
        b = ET.SubElement(raiz, "bookmark", {"href": href})
        ET.SubElement(b, "title").text = titulo
        info = ET.SubElement(b, "info")
        fd = ET.SubElement(info, "metadata", {"owner": "http://freedesktop.org"})
        ET.SubElement(fd, f"{{{NS_BOOKMARK}}}icon", {"name": "folder-cloud"})
        kde = ET.SubElement(info, "metadata", {"owner": "http://www.kde.org"})
        ET.SubElement(kde, "ID").text = f"{int(time.time())}/icloud-drive"
        _escribir(arbol, doctype)
        print("Añadida la entrada a la barra de Dolphin.")
    else:
        if not existentes:
            print("La entrada no estaba en la barra de Dolphin.")
            return 0
        for b in existentes:
            raiz.remove(b)
        _escribir(arbol, doctype)
        print("Quitada la entrada de la barra de Dolphin.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
