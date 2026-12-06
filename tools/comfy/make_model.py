"""Image to textured GLB with ComfyUI's Pixal3D / TRELLIS.2 template.

Usage: python make_model.py image.png out.glb [--seed 42] [--trellis] [--faces 40000]
Needs ComfyUI on 127.0.0.1:8188 and the workflow converted by ui_to_api.py
(tools/comfy/pixal3d_trellis2_api.json). Pixal3D is the default; --trellis
switches the template's model switch to TRELLIS.2.
"""
import argparse
import json
import os
import time
import urllib.parse
import urllib.request
import uuid

HOST = "http://127.0.0.1:8188"
HERE = os.path.dirname(os.path.abspath(__file__))


def post(path, data, content_type="application/json"):
    req = urllib.request.Request(HOST + path, data=data, headers={"Content-Type": content_type})
    return json.loads(urllib.request.urlopen(req).read())


def upload(path):
    boundary = uuid.uuid4().hex
    name = os.path.basename(path)
    body = (f"--{boundary}\r\nContent-Disposition: form-data; name=\"image\"; filename=\"{name}\"\r\n"
            f"Content-Type: image/png\r\n\r\n").encode() + open(path, "rb").read() + \
           f"\r\n--{boundary}\r\nContent-Disposition: form-data; name=\"overwrite\"\r\n\r\ntrue\r\n--{boundary}--\r\n".encode()
    return post("/upload/image", body, f"multipart/form-data; boundary={boundary}")["name"]


def build(image_name, seed, trellis, faces, prefix):
    api = json.load(open(os.path.join(HERE, "pixal3d_trellis2_api.json"), encoding="utf-8"))
    for node in ("246", "247", "282", "322", "323", "262", "261"):
        api.pop(node, None)
    api["122"]["inputs"]["image"] = image_name
    api["316"]["inputs"]["value"] = trellis
    for node, offset in (("3", 0), ("18", 1), ("23", 2), ("12", 3)):
        api[node]["inputs"]["seed"] = seed + offset
    # Fewer faces than the template's 700k: the game wants a few thousand,
    # Blender brings it the rest of the way and bakes the detail.
    api["186"]["inputs"]["target_face_count"] = faces
    api["900"] = {"class_type": "SaveGLB", "inputs": {"mesh": ["260", 0], "filename_prefix": prefix}}
    return api


def wait(prompt_id):
    while True:
        history = json.loads(urllib.request.urlopen(f"{HOST}/history/{prompt_id}").read())
        if prompt_id in history:
            entry = history[prompt_id]
            status = entry.get("status", {})
            if status.get("status_str") == "error":
                raise RuntimeError(json.dumps(status.get("messages"))[-2000:])
            if status.get("completed"):
                return entry
        time.sleep(3)


def main():
    p = argparse.ArgumentParser()
    p.add_argument("image")
    p.add_argument("out")
    p.add_argument("--seed", type=int, default=42)
    p.add_argument("--trellis", action="store_true")
    p.add_argument("--faces", type=int, default=40000)
    a = p.parse_args()
    name = upload(a.image)
    prefix = "3d/vr_" + os.path.splitext(os.path.basename(a.out))[0]
    api = build(name, a.seed, a.trellis, a.faces, prefix)
    started = time.time()
    prompt_id = post("/prompt", json.dumps({"prompt": api, "client_id": uuid.uuid4().hex}).encode())["prompt_id"]
    entry = wait(prompt_id)
    for node in entry["outputs"].values():
        for key in ("3d", "result", "meshes", "files"):
            for f in node.get(key, []) if isinstance(node.get(key), list) else []:
                if isinstance(f, dict) and f.get("filename", "").endswith(".glb"):
                    q = urllib.parse.urlencode({"filename": f["filename"], "subfolder": f.get("subfolder", ""),
                                                "type": f.get("type", "output")})
                    data = urllib.request.urlopen(f"{HOST}/view?{q}").read()
                    open(a.out, "wb").write(data)
                    print("wrote %s (%.0f s, %d kB)" % (a.out, time.time() - started, len(data) // 1024))
                    return
    print("no glb in outputs:", json.dumps(entry["outputs"])[:1500])


if __name__ == "__main__":
    main()
