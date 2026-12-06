"""Turns a ComfyUI workflow saved from the UI into the API prompt format.

Usage: python ui_to_api.py workflow.json object_info.json out.json
object_info.json is GET http://127.0.0.1:8188/object_info.
Widget values are matched to the node's inputs in the order object_info lists
them; a seed's "control after generate" value is skipped. Notes are dropped.
"""
import json
import sys

SKIP = {"Note", "MarkdownNote"}


WIDGETS = ("INT", "FLOAT", "STRING", "BOOLEAN", "COMBO", "COLOR")


def take_widgets(groups, values, linked, inputs, prefix=""):
    """Reads widget values in schema order into inputs. A dynamic combo's
    chosen option brings its own inputs, named "<combo>.<input>"."""
    for group in ("required", "optional"):
        for name, spec in groups.get(group, {}).items():
            kind = spec[0]
            options = spec[1] if len(spec) > 1 and isinstance(spec[1], dict) else {}
            full = prefix + name
            if kind == "COMFY_DYNAMICCOMBO_V3":
                if not values:
                    return
                key = values.pop(0)
                inputs[full] = key
                for option in options["options"]:
                    if option["key"] == key:
                        take_widgets(option["inputs"], values, linked, inputs, full + ".")
                continue
            if isinstance(kind, list) or kind in WIDGETS:
                if not values:
                    return
                value = values.pop(0)
                if full not in linked:
                    inputs[full] = value
                if options.get("control_after_generate") or name in ("seed", "noise_seed"):
                    if values:
                        values.pop(0)  # "fixed", "randomize" ...


def convert(workflow, object_info):
    links = {l[0]: l for l in workflow["links"]}
    out = {}
    for node in workflow["nodes"]:
        kind = node["type"]
        if kind in SKIP or kind not in object_info:
            continue
        inputs = {}
        linked = set()
        for slot in node.get("inputs", []):
            if slot.get("link") is not None:
                link = links[slot["link"]]
                inputs[slot["name"]] = [str(link[1]), link[2]]
                linked.add(slot["name"])
        values = node.get("widgets_values") or []
        if isinstance(values, dict):
            for name, value in values.items():
                if name not in linked:
                    inputs[name] = value
        else:
            take_widgets(object_info[kind]["input"], list(values), linked, inputs)
        out[str(node["id"])] = {"class_type": kind, "inputs": inputs}
    return out


if __name__ == "__main__":
    wf = json.load(open(sys.argv[1], encoding="utf-8"))
    info = json.load(open(sys.argv[2], encoding="utf-8"))
    json.dump(convert(wf, info), open(sys.argv[3], "w", encoding="utf-8"), indent=1)
    print("wrote", sys.argv[3])
