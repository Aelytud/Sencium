"""Wallpaper Engine project storage and the Plasma 6 wallpaper adapter."""
import json
import os
from pathlib import Path
import shutil
import tempfile

PLUGIN = "com.github.captsilver.wallpaperEngineKde"


def available():
    roots = [os.getenv("XDG_DATA_HOME") or Path.home() / ".local/share",
             *os.getenv("XDG_DATA_DIRS", "/usr/local/share:/usr/share").split(":")]
    return any((Path(root) / "plasma/wallpapers" / PLUGIN / "metadata.json").is_file()
               for root in roots if root)


def project_file(folder, name):
    if not isinstance(name, str) or Path(name).is_absolute():
        raise ValueError("Expected a relative project file")
    path = (folder / name).resolve()
    if not path.is_relative_to(folder.resolve()) or not path.is_file():
        raise ValueError("Missing or invalid Wallpaper Engine project file")
    return path


def read_project(path):
    meta = json.loads(path.read_text(encoding="utf-8-sig"))
    kind = str(meta.get("type", "")).lower()
    if kind not in ("scene", "web"):
        raise ValueError("Expected a Scene or Web project")
    name = meta.get("file", "")
    # Packed scenes commonly declare scene.json inside scene.pkg.
    if kind == "scene" and name == "scene.json" and (path.parent / "scene.pkg").is_file():
        name = "scene.pkg"
    entry = project_file(path.parent, name)
    if entry.suffix.lower() not in ((".pkg", ".json") if kind == "scene" else (".html", ".htm")):
        raise ValueError("Unsupported project entry point")
    return meta, kind, entry


def preview(path):
    try:
        meta, _, _ = read_project(path)
        return str(project_file(path.parent, meta.get("preview") or "preview.jpg"))
    except (ValueError, OSError, TypeError):
        return ""


def store(folder, source, wid):
    if not str(wid).isdigit() or any(p.is_symlink() for p in source.rglob("*")):
        raise ValueError("Invalid project ID or symbolic link in project")
    read_project(source / "project.json")
    base = folder / ".engine"
    base.mkdir(exist_ok=True)
    if base.is_symlink():
        raise ValueError("Invalid project directory")
    dest = base / str(wid)
    if dest.exists():
        raise ValueError("Project already exists in this folder")
    with tempfile.TemporaryDirectory(dir=base) as tmp:
        staged = Path(tmp) / "project"
        shutil.copytree(source, staged, ignore=shutil.ignore_patterns(".DepotDownloader", ".depotdownloader"))
        read_project(staged / "project.json")
        staged.rename(dest)
    return dest / "project.json"


def settings(path):
    _, kind, entry = read_project(path)
    values = {"WallpaperSource": entry.as_uri() + "+" + kind,
              "WallpaperWorkShopId": path.parent.name, "MouseInput": True,
              "RandomizeWallpaper": False, "ActivePlaylistId": ""}
    if kind == "web":
        # Plasma's Web backend reads HTML and project.json only from configured roots.
        values["VideoFolderPath"] = path.parent.as_uri()
    for root in (os.getenv("SENCIUM_STEAM_LIBRARY"), Path.home() / ".local/share/Steam",
                 Path.home() / ".steam/steam", Path.home() / ".var/app/com.valvesoftware.Steam/.local/share/Steam"):
        if root and (Path(root) / "steamapps/common/wallpaper_engine/assets").is_dir():
            values["SteamLibraryPath"] = Path(root).resolve().as_uri()
            break
    return values
