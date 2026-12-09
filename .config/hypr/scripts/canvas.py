"""Pan a Hyprland workspace as a group of floating windows."""
import fcntl
import json
import os
import re
import socket
import sys
import time
from pathlib import Path

runtime = Path(os.environ["XDG_RUNTIME_DIR"]) / "hypr" / os.environ["HYPRLAND_INSTANCE_SIGNATURE"]
state_dir = runtime / "genesis-canvas"
state_dir.mkdir(exist_ok=True)
dragging = state_dir / "drag"


def ipc(command):
    with socket.socket(socket.AF_UNIX) as connection:
        connection.settimeout(1)
        connection.connect(str(runtime / ".socket.sock"))
        connection.sendall(command.encode())
        response = bytearray()
        while chunk := connection.recv(65536):
            response.extend(chunk)
    return response.decode().strip()


def query(command):
    return json.loads(ipc("j/" + command))


def dispatch(actions):
    if not actions:
        return
    reply = ipc("/eval " + "\n".join(f"hl.dispatch({action})" for action in actions))
    if reply != "ok":
        raise RuntimeError(reply)


def windows(workspace):
    return [w for w in query("clients") if w["workspace"]["id"] == workspace
            and w["mapped"] and not w["hidden"] and not w["fullscreen"]
            and re.fullmatch(r"0x[0-9a-f]+", w["address"])]


def floating(window, action):
    return f'hl.dsp.window.float({{window="address:{window["address"]}", action="{action}"}})'


def move(window, x, y):
    return (f'hl.dsp.window.move({{window="address:{window["address"]}", '
            f'x={x}, y={y}, relative=false}})')


def resize(window, width, height):
    return (f'hl.dsp.window.resize({{window="address:{window["address"]}", '
            f'x={width}, y={height}, relative=false}})')


def geometry(window, position, size):
    return [resize(window, *size), move(window, *position)]


def zoom(workspace, state, direction):
    clients = windows(workspace)
    original = json.loads(state.read_text())
    level = original.get("zoom", 0)
    next_level = max(-4, min(0, level + direction))
    if next_level == level or not clients:
        return
    factor = 1.18 ** (next_level - level)
    cursor = query("cursorpos")
    anchor = (cursor["x"], cursor["y"])
    actions = [floating(w, "enable") for w in clients if not w["floating"]]
    for window in clients:
        position = [round(center + (value - center) * factor)
                    for center, value in zip(anchor, window["at"])]
        size = [max(1, round(value * factor)) for value in window["size"]]
        actions.extend(geometry(window, position, size))
    dispatch(actions)
    original["zoom"] = next_level
    state.write_text(json.dumps(original))


def toggle(workspace, state):
    dragging.unlink(missing_ok=True)
    clients = windows(workspace)
    if state.exists():
        original = json.loads(state.read_text())
        actions = []
        for window in clients:
            if not window["floating"]:
                continue
            saved = original.get(window["address"])
            if isinstance(saved, dict):
                actions.extend(geometry(window, saved["at"], saved["size"]))
            elif saved:
                actions.append(move(window, *saved))
            else:
                actions.append(floating(window, "disable"))
        dispatch(actions)
        state.unlink()
    else:
        if any(w["workspace"]["id"] == workspace and w["fullscreen"] for w in query("clients")):
            return
        state.write_text(json.dumps({w["address"]: {"at": w["at"], "size": w["size"]}
                                     for w in clients if w["floating"]}))
        dispatch([floating(w, "enable") for w in clients if not w["floating"]]
                 + [action for w in clients if not w["floating"]
                    for action in geometry(w, w["at"], w["size"])])


def pan(workspace, dx, dy):
    clients = windows(workspace)
    dispatch([floating(w, "enable") for w in clients if not w["floating"]]
             + [move(w, w["at"][0] + dx, w["at"][1] + dy) for w in clients])


def center(window):
    return tuple(position + size / 2 for position, size in zip(window["at"], window["size"]))


def focus(workspace, state, direction):
    if not state.exists():
        dispatch([f'hl.dsp.focus({{direction="{direction}"}})'])
        return
    clients = windows(workspace)
    if not clients:
        return
    active = query("activewindow").get("address")
    monitor = next(m for m in query("monitors") if m["activeWorkspace"]["id"] == workspace)
    width, height = monitor["width"], monitor["height"]
    if monitor["transform"] % 2:
        width, height = height, width
    left, top, right, bottom = monitor["reserved"]
    x = monitor["x"] + left
    y = monitor["y"] + top
    width = width / monitor["scale"] - left - right
    height = height / monitor["scale"] - top - bottom
    midpoint = (x + width / 2, y + height / 2)
    current = next((window for window in clients if window["address"] == active), None)
    if current is None:
        target = min(clients, key=lambda w: sum((a - b) ** 2 for a, b in zip(center(w), midpoint)))
    else:
        axis, sign = {"left": (0, -1), "right": (0, 1), "up": (1, -1), "down": (1, 1)}[direction]
        origin = center(current)
        candidates = []
        for window in clients:
            point = center(window)
            forward = (point[axis] - origin[axis]) * sign
            if forward > 0:
                sideways = point[1 - axis] - origin[1 - axis]
                candidates.append((forward ** 2 + 2 * sideways ** 2, window))
        if not candidates:
            return
        target = min(candidates, key=lambda candidate: candidate[0])[1]
    point = center(target)
    if not (x <= point[0] < x + width and y <= point[1] < y + height):
        pan(workspace, round(midpoint[0] - point[0]), round(midpoint[1] - point[1]))
    dispatch([f'hl.dsp.focus({{window="address:{target["address"]}"}})'])


def drag(workspace, state):
    try:
        dragging.touch(exist_ok=False)
    except FileExistsError:
        return
    try:
        cursor = query("cursorpos")
        while dragging.exists() and state.exists():
            time.sleep(1 / 40)
            if query("activeworkspace")["id"] != workspace:
                break
            current = query("cursorpos")
            dx, dy = (current[axis] - cursor[axis] for axis in ("x", "y"))
            if dx or dy:
                with (state_dir / "lock").open("a") as lock:
                    fcntl.flock(lock, fcntl.LOCK_EX)
                    if dragging.exists() and state.exists():
                        pan(workspace, dx, dy)
            cursor = current
    finally:
        dragging.unlink(missing_ok=True)


def main():
    action = sys.argv[1]
    if action == "stop":
        dragging.unlink(missing_ok=True)
        return
    workspace = query("activeworkspace")["id"]
    if workspace < 1:
        return
    state = state_dir / f"{workspace}.json"
    if action == "drag" and state.exists():
        drag(workspace, state)
        return
    with (state_dir / "lock").open("a") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        if action == "toggle":
            toggle(workspace, state)
        elif action == "focus":
            focus(workspace, state, sys.argv[2])
        elif state.exists() and action == "pan":
            pan(workspace, *map(int, sys.argv[2:4]))
        elif state.exists() and action == "zoom":
            zoom(workspace, state, int(sys.argv[2]))


if __name__ == "__main__":
    main()
