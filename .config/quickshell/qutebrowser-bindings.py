"""List qutebrowser's packaged shortcuts and the Genesis config overrides."""
import ast
import json
import os
from pathlib import Path

import qutebrowser
import yaml

config_dir = Path(os.environ.get("XDG_CONFIG_HOME", Path.home() / ".config")) / "qutebrowser"
data = Path(qutebrowser.__file__).parent / "config/configdata.yml"
defaults = yaml.safe_load(data.read_text())["bindings.default"]["default"]
auto = config_dir / "autoconfig.yml"
if auto.is_file():
    custom = yaml.safe_load(auto.read_text()).get("settings", {}).get("bindings.commands", {})
    for mode, bindings in custom.get("global", {}).items():
        defaults.setdefault(mode, {}).update(bindings)

config = config_dir / "config.py"
if config.is_file():
    for node in ast.parse(config.read_text()).body:
        call = node.value if isinstance(node, ast.Expr) else None
        if not isinstance(call, ast.Call) or ast.unparse(call.func) not in ("config.bind", "config.unbind"):
            continue
        try:
            key = ast.literal_eval(call.args[0])
            command = ast.literal_eval(call.args[1]) if call.func.attr == "bind" else None
            mode = next((ast.literal_eval(arg.value) for arg in call.keywords if arg.arg == "mode"), "normal")
        except (ValueError, IndexError):
            continue
        bindings = defaults.setdefault(mode, {})
        old = next((item for item in bindings if item == key or
                    (item.startswith("<") and key.startswith("<") and item.casefold() == key.casefold())), key)
        bindings.pop(old, None)
        if command is not None:
            bindings[key] = command

print(json.dumps({mode: [{"key": key, "command": command} for key, command in bindings.items() if command]
                  for mode, bindings in defaults.items()}))
