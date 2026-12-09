"""Install the live CSS loader in Vivaldi's window document."""
import shutil
import sys
import tempfile
from pathlib import Path

directory = Path("/opt/vivaldi/resources/vivaldi")
window = directory / "window.html"
source = Path(__file__).with_name("live.js")
tag = '  <script defer src="genesis-live-css.js"></script>\n'


def replace(path, text):
    with tempfile.NamedTemporaryFile("w", dir=directory, delete=False) as output:
        output.write(text)
    temporary = Path(output.name)
    temporary.chmod(0o644)
    temporary.replace(path)


if __name__ == "__main__":
    html = window.read_text()
    if "--remove" in sys.argv[1:]:
        replace(window, html.replace(tag, ""))
        (directory / "genesis-live-css.js").unlink(missing_ok=True)
    else:
        if html.count("</head>") != 1:
            raise SystemExit("Unexpected Vivaldi window document")
        backup = window.with_name("window.html.genesis-backup")
        if not backup.exists():
            shutil.copy2(window, backup)
        replace(directory / "genesis-live-css.js", source.read_text())
        if tag not in html:
            replace(window, html.replace("</head>", tag + "</head>"))
