"""Search safe-for-work Wallhaven results and import a selected wallpaper."""
import json
import re
import shutil
import sys
import tempfile
from pathlib import Path
from urllib.parse import urlencode, urlsplit
from urllib.request import Request, urlopen


def open_url(url):
    return urlopen(Request(url, headers={"User-Agent": "GenesisWallpaperPicker/1.0"}), timeout=15)


def search(query, resolution, page):
    params = {"q": query, "purity": "100", "categories": "111",
              "sorting": "relevance" if query else "date_added", "page": page}
    if resolution:
        params["atleast"] = resolution
    with open_url("https://wallhaven.cc/api/v1/search?" + urlencode(params)) as response:
        result = json.load(response)
    return {"items": [
        {"id": item["id"], "thumb": item["thumbs"]["small"], "resolution": item["resolution"]}
        for item in result["data"] if item["purity"] == "sfw"
    ], "pages": result["meta"]["last_page"]}


def download(wallpaper_id, folder):
    if not re.fullmatch(r"[a-z0-9]{6}", wallpaper_id):
        raise ValueError("Invalid wallpaper ID")
    with open_url(f"https://wallhaven.cc/api/v1/w/{wallpaper_id}") as response:
        item = json.load(response)["data"]
    url = urlsplit(item["path"])
    if item["purity"] != "sfw" or url.scheme != "https" or url.hostname != "w.wallhaven.cc":
        raise ValueError("Wallpaper unavailable")
    name = Path(url.path).name
    if not re.fullmatch(rf"wallhaven-{wallpaper_id}\.(jpg|png|webp)", name):
        raise ValueError("Unsupported image format")
    return save_image(url.geturl(), folder, name)


def save_image(url, folder, name):
    folder.mkdir(parents=True, exist_ok=True)
    target = folder / name
    if not target.exists():
        with open_url(url) as response:
            with tempfile.NamedTemporaryFile(dir=folder, prefix=".wallpaper-", delete=False) as temp:
                staging = Path(temp.name)
                try:
                    shutil.copyfileobj(response, temp)
                    temp.close()
                    staging.replace(target)
                finally:
                    staging.unlink(missing_ok=True)
    return {"path": str(target)}



if __name__ == "__main__":
    try:
        action, *args = sys.argv[1:]
        result = search(*args) if action == "search" else download(args[0], Path(args[1]))
    except (OSError, ValueError, KeyError) as error:
        result = {"error": str(error)}
    print(json.dumps(result))
