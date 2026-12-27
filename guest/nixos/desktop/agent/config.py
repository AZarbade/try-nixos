from __future__ import annotations

import copy
import json
from pathlib import Path
import re
from typing import Any


AGENT_DIR = Path(__file__).resolve().parent
DEFAULTS_PATH = AGENT_DIR / "defaults.json"
GUIDE_PATH = AGENT_DIR / "AGENTS.md"
HYPRLAND_TEMPLATE_PATH = AGENT_DIR.parent / "hyprland" / "hyprland.lua"

WIDGET_IDS = [
    "logo",
    "divider",
    "workspaces",
    "spacer",
    "window",
    "network",
    "volume",
    "tray",
    "clock",
    "text",
]

KEYBINDING_ACTIONS = [
    "terminal",
    "launcher",
    "close",
    "exit",
    "fullscreen",
    "float",
    "pseudo",
    "split",
    "focusLeft",
    "focusRight",
    "focusUp",
    "focusDown",
    "special",
    "moveSpecial",
    "workspaceModifier",
    "moveWorkspaceModifier",
]


def _object(
    properties: dict[str, Any],
    *,
    additional: bool = False,
    required: list[str] | None = None,
) -> dict[str, Any]:
    return {
        "type": "object",
        "additionalProperties": additional,
        "required": list(properties) if required is None else required,
        "properties": properties,
    }


def _color() -> dict[str, Any]:
    return {"type": "string", "pattern": "^#[0-9a-fA-F]{6}$"}


def _number(minimum: float | None = None, maximum: float | None = None) -> dict[str, Any]:
    value: dict[str, Any] = {"type": "number"}
    if minimum is not None:
        value["minimum"] = minimum
    if maximum is not None:
        value["maximum"] = maximum
    return value


def _integer(minimum: int | None = None, maximum: int | None = None) -> dict[str, Any]:
    value: dict[str, Any] = {"type": "integer"}
    if minimum is not None:
        value["minimum"] = minimum
    if maximum is not None:
        value["maximum"] = maximum
    return value


def _string(min_length: int = 0, max_length: int | None = None) -> dict[str, Any]:
    value: dict[str, Any] = {"type": "string"}
    if min_length:
        value["minLength"] = min_length
    if max_length is not None:
        value["maxLength"] = max_length
    return value


def build_schema() -> dict[str, Any]:
    widget = _object(
        {
            "id": {"type": "string", "enum": WIDGET_IDS},
            "visible": {"type": "boolean"},
            "text": _string(max_length=200),
            "format": _string(min_length=1, max_length=80),
        },
        required=["id"],
    )

    keybindings: dict[str, Any] = {
        action: _string(min_length=1, max_length=120) for action in KEYBINDING_ACTIONS
    }
    keybindings["custom"] = {
        "type": "array",
        "items": _object(
            {
                "keys": _string(min_length=1, max_length=120),
                "command": _string(min_length=1, max_length=500),
                "locked": {"type": "boolean"},
                "repeating": {"type": "boolean"},
                "description": _string(max_length=160),
            },
            required=["keys", "command"],
        ),
    }

    return {
        "$schema": "https://json-schema.org/draft/2020-12/schema",
        "$id": "https://try-nixos.invalid/schemas/desktop/config-v1.json",
        "title": "Try NixOS desktop configuration",
        "description": "Effective desktop configuration. The CLI also accepts partial objects and merges them over defaults.",
        "type": "object",
        "additionalProperties": False,
        "required": ["schemaVersion", "theme", "wallpaper", "bar", "launcher", "windows", "keybindings"],
        "properties": {
            "schemaVersion": {"type": "integer", "const": 1},
            "theme": _object(
                {
                    "background": _color(),
                    "backgroundMiddle": _color(),
                    "backgroundEnd": _color(),
                    "surface": _color(),
                    "surfaceRaised": _color(),
                    "selection": _color(),
                    "selectionHover": _color(),
                    "border": _color(),
                    "accent": _color(),
                    "accentMuted": _color(),
                    "foreground": _color(),
                    "foregroundMuted": _color(),
                    "foregroundSubtle": _color(),
                    "success": _color(),
                    "danger": _color(),
                    "onAccent": _color(),
                    "radius": _integer(0, 64),
                    "fontFamily": _string(min_length=1, max_length=120),
                    "fontSizeSmall": _integer(7, 48),
                    "fontSizeNormal": _integer(7, 48),
                    "fontSizeMedium": _integer(7, 48),
                    "fontSizeLarge": _integer(7, 96),
                }
            ),
            "wallpaper": _object(
                {
                    "kind": {"type": "string", "enum": ["solid", "gradient", "image"]},
                    "color": _color(),
                    "gradientStart": _color(),
                    "gradientMiddle": _color(),
                    "gradientEnd": _color(),
                    "image": _string(max_length=4096),
                    "imageFillMode": {
                        "type": "string",
                        "enum": ["PreserveAspectCrop", "PreserveAspectFit", "Stretch", "Tile"],
                    },
                    "showTitle": {"type": "boolean"},
                    "title": _string(max_length=120),
                    "subtitle": _string(max_length=200),
                    "orbPrimary": _color(),
                    "orbSecondary": _color(),
                    "orbOpacity": _number(0.0, 1.0),
                }
            ),
            "bar": _object(
                {
                    "position": {"type": "string", "enum": ["top", "bottom"]},
                    "height": _integer(20, 120),
                    "margin": _integer(0, 120),
                    "spacing": _integer(0, 120),
                    "background": _color(),
                    "border": _color(),
                    "logo": _string(max_length=80),
                    "widgets": {
                        "type": "array",
                        "maxItems": 32,
                        "items": widget,
                    },
                }
            ),
            "launcher": _object(
                {
                    "width": _integer(300, 2400),
                    "height": _integer(200, 2000),
                    "horizontalMargin": _integer(0, 1000),
                    "verticalMargin": _integer(0, 1000),
                    "padding": _integer(0, 120),
                    "spacing": _integer(0, 80),
                    "radius": _integer(0, 64),
                    "background": _color(),
                    "border": _color(),
                    "foreground": _color(),
                    "placeholder": _string(max_length=200),
                }
            ),
            "windows": _object(
                {
                    "gapsIn": _integer(0, 200),
                    "gapsOut": _integer(0, 200),
                    "borderSize": _integer(0, 20),
                    "activeBorder": _color(),
                    "activeBorderAlt": _color(),
                    "activeBorderAngle": _integer(0, 360),
                    "inactiveBorder": _color(),
                    "rounding": _integer(0, 64),
                    "activeOpacity": _number(0.0, 1.0),
                    "inactiveOpacity": _number(0.0, 1.0),
                    "shadowEnabled": {"type": "boolean"},
                    "shadowRange": _integer(0, 100),
                    "shadowRenderPower": _integer(1, 20),
                    "shadowColor": _color(),
                    "blurEnabled": {"type": "boolean"},
                    "animationsEnabled": {"type": "boolean"},
                }
            ),
            "keybindings": _object(keybindings),
        },
    }


SCHEMA = build_schema()


class ValidationError(ValueError):
    def __init__(self, path: str, message: str) -> None:
        self.path = path
        self.message = message
        super().__init__(f"{path}: {message}")


def load_defaults() -> dict[str, Any]:
    return json.loads(DEFAULTS_PATH.read_text(encoding="utf-8"))


DEFAULT_CONFIG = load_defaults()


def _type_name(value: Any) -> str:
    if value is None:
        return "null"
    if isinstance(value, bool):
        return "boolean"
    if isinstance(value, int):
        return "integer"
    if isinstance(value, float):
        return "number"
    if isinstance(value, str):
        return "string"
    if isinstance(value, list):
        return "array"
    if isinstance(value, dict):
        return "object"
    return type(value).__name__


def _matches_type(value: Any, expected: str) -> bool:
    if expected == "object":
        return isinstance(value, dict)
    if expected == "array":
        return isinstance(value, list)
    if expected == "string":
        return isinstance(value, str)
    if expected == "boolean":
        return isinstance(value, bool)
    if expected == "integer":
        return isinstance(value, int) and not isinstance(value, bool)
    if expected == "number":
        return isinstance(value, (int, float)) and not isinstance(value, bool)
    return False


def _validate_schema(value: Any, schema: dict[str, Any], path: str) -> None:
    expected_type = schema.get("type")
    if expected_type is not None and not _matches_type(value, expected_type):
        raise ValidationError(path, f"expected {expected_type}, got {_type_name(value)}")

    if "const" in schema and value != schema["const"]:
        raise ValidationError(path, f"must be {schema['const']!r}")
    if "enum" in schema and value not in schema["enum"]:
        allowed = ", ".join(repr(item) for item in schema["enum"])
        raise ValidationError(path, f"must be one of {allowed}")
    if isinstance(value, str):
        if "minLength" in schema and len(value) < schema["minLength"]:
            raise ValidationError(path, f"must have at least {schema['minLength']} characters")
        if "maxLength" in schema and len(value) > schema["maxLength"]:
            raise ValidationError(path, f"must have at most {schema['maxLength']} characters")
        if "pattern" in schema and re.fullmatch(schema["pattern"], value) is None:
            raise ValidationError(path, f"must match {schema['pattern']}")
    if isinstance(value, (int, float)) and not isinstance(value, bool):
        if "minimum" in schema and value < schema["minimum"]:
            raise ValidationError(path, f"must be at least {schema['minimum']}")
        if "maximum" in schema and value > schema["maximum"]:
            raise ValidationError(path, f"must be at most {schema['maximum']}")

    if isinstance(value, list) and "items" in schema:
        if "maxItems" in schema and len(value) > schema["maxItems"]:
            raise ValidationError(path, f"must have at most {schema['maxItems']} items")
        for index, item in enumerate(value):
            _validate_schema(item, schema["items"], f"{path}[{index}]")

    if isinstance(value, dict):
        properties = schema.get("properties", {})
        for required in schema.get("required", []):
            if required not in value:
                raise ValidationError(f"{path}.{required}", "is required")
        if schema.get("additionalProperties") is False:
            for key in value:
                if key not in properties:
                    raise ValidationError(f"{path}.{key}", "is not a supported setting")
        for key, item in value.items():
            if key in properties:
                _validate_schema(item, properties[key], f"{path}.{key}")
            elif isinstance(schema.get("additionalProperties"), dict):
                _validate_schema(item, schema["additionalProperties"], f"{path}.{key}")


def deep_merge(base: Any, override: Any) -> Any:
    if isinstance(base, dict) and isinstance(override, dict):
        result = copy.deepcopy(base)
        for key, value in override.items():
            if key in result and isinstance(result[key], dict) and isinstance(value, dict):
                result[key] = deep_merge(result[key], value)
            else:
                result[key] = copy.deepcopy(value)
        return result
    return copy.deepcopy(override)


def path_segments(path: str) -> list[str]:
    segments = path.split(".")
    if not path or any(not segment for segment in segments):
        raise ValidationError("$", f"invalid path {path!r}")
    return segments


def get_path(value: Any, path: str) -> Any:
    current = value
    traversed = "$"
    for segment in path_segments(path):
        if isinstance(current, dict):
            if segment not in current:
                raise ValidationError(traversed, f"unknown setting {segment!r}")
            current = current[segment]
            traversed += f".{segment}"
        elif isinstance(current, list):
            if not segment.isdigit():
                raise ValidationError(traversed, f"expected an array index, got {segment!r}")
            index = int(segment)
            if index >= len(current):
                raise ValidationError(traversed, f"array index {index} is out of range")
            current = current[index]
            traversed += f"[{index}]"
        else:
            raise ValidationError(traversed, f"cannot descend into {_type_name(current)}")
    return copy.deepcopy(current)


def set_path(value: Any, path: str, replacement: Any) -> Any:
    result = copy.deepcopy(value)
    segments = path_segments(path)
    current = result
    traversed = "$"
    for segment in segments[:-1]:
        if isinstance(current, dict):
            if segment not in current:
                raise ValidationError(traversed, f"unknown setting {segment!r}")
            current = current[segment]
            traversed += f".{segment}"
        elif isinstance(current, list):
            if not segment.isdigit():
                raise ValidationError(traversed, f"expected an array index, got {segment!r}")
            index = int(segment)
            if index >= len(current):
                raise ValidationError(traversed, f"array index {index} is out of range")
            current = current[index]
            traversed += f"[{index}]"
        else:
            raise ValidationError(traversed, f"cannot descend into {_type_name(current)}")
    last = segments[-1]
    if isinstance(current, dict):
        if last not in current:
            raise ValidationError(traversed, f"unknown setting {last!r}")
        current[last] = copy.deepcopy(replacement)
    elif isinstance(current, list):
        if not last.isdigit():
            raise ValidationError(traversed, f"expected an array index, got {last!r}")
        index = int(last)
        if index >= len(current):
            raise ValidationError(traversed, f"array index {index} is out of range")
        current[index] = copy.deepcopy(replacement)
    else:
        raise ValidationError(traversed, f"cannot replace a child of {_type_name(current)}")
    return result


def resolve_image_path(image: str, desktop_dir: Path | None = None) -> Path | None:
    if not image:
        return None
    expanded = Path(image).expanduser()
    if expanded.is_absolute():
        return expanded
    if desktop_dir is not None:
        return desktop_dir / expanded
    return expanded


def validate_config(config: Any, *, desktop_dir: Path | None = None) -> None:
    _validate_schema(config, SCHEMA, "$")

    seen_chords: dict[str, str] = {}
    keybindings = config["keybindings"]
    for action in KEYBINDING_ACTIONS:
        chord = keybindings[action]
        if "\n" in chord or "\r" in chord or '"' in chord or "\\" in chord:
            raise ValidationError(f"$.keybindings.{action}", "must be a single-line key chord without quotes or backslashes")
        normalized = " ".join(chord.split()).casefold()
        if normalized in seen_chords:
            raise ValidationError(
                f"$.keybindings.{action}",
                f"duplicates {seen_chords[normalized]}: {chord!r}",
            )
        seen_chords[normalized] = f"$.keybindings.{action}"
    for index, item in enumerate(keybindings["custom"]):
        path = f"$.keybindings.custom[{index}]"
        for field in ("keys", "command"):
            text = item[field]
            if any(ord(character) < 32 for character in text) or '"' in text or "\\" in text:
                raise ValidationError(f"{path}.{field}", "must be a single-line value without quotes or backslashes")
        normalized = " ".join(item["keys"].split()).casefold()
        if normalized in seen_chords:
            raise ValidationError(f"{path}.keys", f"duplicates {seen_chords[normalized]}: {item['keys']!r}")
        seen_chords[normalized] = f"{path}.keys"

    widgets = config["bar"]["widgets"]
    if widgets:
        repeatable = {"spacer", "divider", "text"}
        seen_ids = set()
        for widget in widgets:
            widget_id = widget["id"]
            if widget_id not in repeatable:
                if widget_id in seen_ids:
                    raise ValidationError("$.bar.widgets", f"duplicate widget id {widget_id!r}")
                seen_ids.add(widget_id)
        for index, widget in enumerate(widgets):
            if widget["id"] == "text" and not widget.get("text", "").strip():
                raise ValidationError(f"$.bar.widgets[{index}].text", "is required for a text widget")
            if widget["id"] == "clock" and "format" in widget and not widget["format"].strip():
                raise ValidationError(f"$.bar.widgets[{index}].format", "must not be blank")
            for field in ("text", "format"):
                value = widget.get(field)
                if isinstance(value, str) and ("\n" in value or "\r" in value):
                    raise ValidationError(f"$.bar.widgets[{index}].{field}", "must be a single line")

    wallpaper = config["wallpaper"]
    if wallpaper["kind"] == "image":
        image_path = resolve_image_path(wallpaper["image"], desktop_dir)
        if image_path is None:
            raise ValidationError("$.wallpaper.image", "is required when wallpaper kind is image")
        if desktop_dir is not None and not image_path.is_file():
            raise ValidationError("$.wallpaper.image", f"file does not exist: {image_path}")


def lua_string(value: str) -> str:
    escaped = (
        value.replace("\\", "\\\\")
        .replace('"', '\\"')
        .replace("\n", "\\n")
        .replace("\r", "\\r")
    )
    return f'"{escaped}"'


def lua_long_string(value: str) -> str:
    equals = ""
    while f"]{equals}]" in value:
        equals += "="
    return f"[{equals}[{value}]{equals}]"


def _hyprland_color_literal(color: str) -> str:
    stripped = color.lstrip("#")
    red, green, blue = (stripped[index : index + 2].lower() for index in (0, 2, 4))
    return f'"rgba({red}{green}{blue}ff)"'


def render_keybindings(config: dict[str, Any], *, foot_bin: str, quickshell_bin: str) -> str:
    bindings = config["keybindings"]
    lines = [
        f"local terminal = {lua_string(foot_bin)}",
        f"local mainMod = {lua_string(bindings['workspaceModifier'])}",
        f"hl.bind({lua_string(bindings['terminal'])}, hl.dsp.exec_cmd(terminal))",
        f"hl.bind({lua_string(bindings['launcher'])}, hl.dsp.exec_cmd({lua_string(quickshell_bin + ' -c try-nixos ipc call launcher toggle')}))",
        f"hl.bind({lua_string(bindings['close'])}, hl.dsp.window.close())",
        f"hl.bind({lua_string(bindings['exit'])}, hl.dsp.exec_cmd({lua_string('hyprctl dispatch exit')}))",
        f"hl.bind({lua_string(bindings['fullscreen'])}, hl.dsp.window.fullscreen({{ mode = \"fullscreen\", action = \"toggle\" }}))",
        f"hl.bind({lua_string(bindings['float'])}, hl.dsp.window.float({{ action = \"toggle\" }}))",
        f"hl.bind({lua_string(bindings['pseudo'])}, hl.dsp.window.pseudo())",
        f"hl.bind({lua_string(bindings['split'])}, hl.dsp.layout(\"togglesplit\"))",
        "",
        f"hl.bind({lua_string(bindings['focusLeft'])}, hl.dsp.focus({{ direction = \"left\" }}))",
        f"hl.bind({lua_string(bindings['focusRight'])}, hl.dsp.focus({{ direction = \"right\" }}))",
        f"hl.bind({lua_string(bindings['focusUp'])}, hl.dsp.focus({{ direction = \"up\" }}))",
        f"hl.bind({lua_string(bindings['focusDown'])}, hl.dsp.focus({{ direction = \"down\" }}))",
        "",
        "for i = 1, 10 do",
        "    local key = i % 10",
        f"    hl.bind(mainMod .. \" + \" .. key, hl.dsp.focus({{ workspace = i }}))",
        f"    hl.bind({lua_string(bindings['moveWorkspaceModifier'])} .. \" + \" .. key, hl.dsp.window.move({{ workspace = i }}))",
        "end",
        "",
        f"hl.bind({lua_string(bindings['special'])}, hl.dsp.workspace.toggle_special(\"magic\"))",
        f"hl.bind({lua_string(bindings['moveSpecial'])}, hl.dsp.window.move({{ workspace = \"special:magic\" }}))",
        "",
        "hl.bind(mainMod .. \" + mouse_down\", hl.dsp.focus({ workspace = \"e+1\" }))",
        "hl.bind(mainMod .. \" + mouse_up\",   hl.dsp.focus({ workspace = \"e-1\" }))",
        "hl.bind(mainMod .. \" + mouse:272\", hl.dsp.window.drag(),   { mouse = true })",
        "hl.bind(mainMod .. \" + mouse:273\", hl.dsp.window.resize(), { mouse = true })",
        "",
        "hl.bind(\"XF86AudioRaiseVolume\", hl.dsp.exec_cmd(\"wpctl set-volume -l 1 @DEFAULT_AUDIO_SINK@ 5%+\"), { locked = true, repeating = true })",
        "hl.bind(\"XF86AudioLowerVolume\", hl.dsp.exec_cmd(\"wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%-\"),      { locked = true, repeating = true })",
        "hl.bind(\"XF86AudioMute\",        hl.dsp.exec_cmd(\"wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle\"),     { locked = true, repeating = true })",
        "hl.bind(\"XF86AudioMicMute\",     hl.dsp.exec_cmd(\"wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle\"),   { locked = true, repeating = true })",
    ]
    for item in bindings["custom"]:
        options = []
        if item.get("locked"):
            options.append("locked = true")
        if item.get("repeating"):
            options.append("repeating = true")
        suffix = f", {{ {', '.join(options)} }}" if options else ""
        lines.append(
            f"hl.bind({lua_string(item['keys'])}, hl.dsp.exec_cmd({lua_string(item['command'])}){suffix})"
        )
    return "\n".join(lines)


def render_hyprland(
    config: dict[str, Any],
    *,
    foot_bin: str,
    quickshell_bin: str,
    overlay_source: str = "",
    template_path: Path = HYPRLAND_TEMPLATE_PATH,
) -> str:
    validate_config(config)
    template = template_path.read_text(encoding="utf-8")
    windows = config["windows"]
    overlay_block = f"""-- User Hyprland overlay (loaded in a protected scope)
local overlaySource = {lua_long_string(overlay_source)}
if #overlaySource > 0 then
    local overlayChunk, overlayLoadError = load(overlaySource, "user hyprland.lua")
    if overlayChunk then
        local overlayOk, overlayRunError = pcall(overlayChunk)
        if not overlayOk then
            print("try-nixos-desktop: hyprland overlay failed: " .. tostring(overlayRunError))
        end
    else
        print("try-nixos-desktop: hyprland overlay syntax error: " .. tostring(overlayLoadError))
    end
end
"""
    replacements = {
        "{{FOOT}}": lua_string(foot_bin),
        "{{QUICKSHELL}}": lua_string(quickshell_bin),
        "{{GAPS_IN}}": str(windows["gapsIn"]),
        "{{GAPS_OUT}}": str(windows["gapsOut"]),
        "{{BORDER_SIZE}}": str(windows["borderSize"]),
        "{{ACTIVE_BORDER}}": _hyprland_color_literal(windows["activeBorder"]),
        "{{ACTIVE_BORDER_ALT}}": _hyprland_color_literal(windows["activeBorderAlt"]),
        "{{ACTIVE_BORDER_ANGLE}}": str(windows["activeBorderAngle"]),
        "{{INACTIVE_BORDER}}": _hyprland_color_literal(windows["inactiveBorder"]),
        "{{ROUNDING}}": str(windows["rounding"]),
        "{{ACTIVE_OPACITY}}": str(float(windows["activeOpacity"])),
        "{{INACTIVE_OPACITY}}": str(float(windows["inactiveOpacity"])),
        "{{SHADOW_ENABLED}}": "true" if windows["shadowEnabled"] else "false",
        "{{SHADOW_RANGE}}": str(windows["shadowRange"]),
        "{{SHADOW_RENDER_POWER}}": str(windows["shadowRenderPower"]),
        "{{SHADOW_COLOR}}": _hyprland_color_literal(windows["shadowColor"]),
        "{{BLUR_ENABLED}}": "true" if windows["blurEnabled"] else "false",
        "{{ANIMATIONS_ENABLED}}": "true" if windows["animationsEnabled"] else "false",
        "{{KEYBINDINGS}}": render_keybindings(config, foot_bin=foot_bin, quickshell_bin=quickshell_bin),
        "{{USER_OVERLAY}}": overlay_block,
    }
    rendered = template
    for key, value in replacements.items():
        rendered = rendered.replace(key, value)
    return rendered
