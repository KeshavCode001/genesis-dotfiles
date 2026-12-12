"""Read safe-rated results from the Konachan.net wallpaper catalog."""
import json
import re
import sys
from pathlib import Path
from urllib.parse import urlencode, urlsplit

from wallhaven import open_url, save_image


def site_image(url):
    parsed = urlsplit(url or "")
    return parsed.scheme == "https" and parsed.netloc == "konachan.net"


def posts(tags, page, limit):
    params = urlencode({"tags": tags + " rating:safe", "page": page, "limit": limit})
    with open_url("https://konachan.net/post.json?" + params) as response:
        return json.load(response)


def search(query, resolution, page):
    # Keep rating and other API metatags under the picker's control.
    tags = " ".join(re.findall(r"[\w()]+", query))
    if resolution:
        width, height = (int(value) for value in resolution.split("x"))
        tags += f" width:>={width} height:>={height}"
    results = posts(tags, page, 24)
    return {"items": [
        {"id": str(post["id"]), "thumb": post["preview_url"],
         "resolution": f'{post["width"]}x{post["height"]}'}
        for post in results if post["rating"] == "s" and site_image(post.get("preview_url"))
    ], "pages": int(page) + (len(results) == 24)}


def download(wallpaper_id, folder):
    if not re.fullmatch(r"[0-9]+", wallpaper_id):
        raise ValueError("Invalid wallpaper ID")
    results = posts(f"id:{wallpaper_id}", 1, 1)
    if not results or str(results[0]["id"]) != wallpaper_id or results[0]["rating"] != "s":
        raise ValueError("Wallpaper unavailable")
    url = results[0].get("file_url")
    if not site_image(url):
        raise ValueError("Wallpaper unavailable")
    extension = Path(urlsplit(url).path).suffix.lower()
    if extension not in {".jpg", ".jpeg", ".png", ".webp"}:
        raise ValueError("Unsupported image format")
    return save_image(url, folder, f"konachan-{wallpaper_id}{extension}")


try:
    action, *args = sys.argv[1:]
    result = search(*args) if action == "search" else download(args[0], Path(args[1]))
except (OSError, ValueError, KeyError) as error:
    result = {"error": str(error)}
print(json.dumps(result))
