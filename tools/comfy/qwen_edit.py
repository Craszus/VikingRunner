"""Image edit with ComfyUI's Qwen Image Edit 2511 (+ 4-step Lightning LoRA).

Usage: python qwen_edit.py out.png "prompt" image1.png [image2.png [image3.png]]
                           [--size 1024x1024] [--seed 1] [--steps 4] [--mp 1.0]
Without --size the output has the (scaled) size of image1.
Needs ComfyUI on 127.0.0.1:8188.
"""
import argparse
import json
import os
import sys
import urllib.parse
import urllib.request
import uuid

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from make_model import HOST, post, upload, wait  # noqa: E402


def build(images, prompt, size, seed, steps, mp, prefix):
    g = {
        "1": {"class_type": "UNETLoader", "inputs": {"unet_name": "qwen_image_edit_2511_int8_convrot.safetensors",
                                                     "weight_dtype": "default"}},
        "2": {"class_type": "LoraLoaderModelOnly", "inputs": {
            "model": ["1", 0], "lora_name": "Qwen-Image-Edit-2511-Lightning-4steps-V1.0-bf16.safetensors",
            "strength_model": 1.0}},
        "3": {"class_type": "ModelSamplingAuraFlow", "inputs": {"model": ["2", 0], "shift": 3.1}},
        "4": {"class_type": "CFGNorm", "inputs": {"model": ["3", 0], "strength": 1.0}},
        "5": {"class_type": "CLIPLoader", "inputs": {"clip_name": "qwen_2.5_vl_7b_fp8_scaled.safetensors",
                                                     "type": "qwen_image", "device": "default"}},
        "6": {"class_type": "VAELoader", "inputs": {"vae_name": "qwen_image_vae.safetensors"}},
    }
    pos = {"clip": ["5", 0], "vae": ["6", 0], "prompt": prompt}
    neg = {"clip": ["5", 0], "vae": ["6", 0], "prompt": ""}
    for i, name in enumerate(images):
        g["2%d" % i] = {"class_type": "LoadImage", "inputs": {"image": name}}
        g["3%d" % i] = {"class_type": "ImageScaleToTotalPixels", "inputs": {
            "image": ["2%d" % i, 0], "upscale_method": "lanczos", "megapixels": mp, "resolution_steps": 16}}
        pos["image%d" % (i + 1)] = ["3%d" % i, 0]
        neg["image%d" % (i + 1)] = ["3%d" % i, 0]
    g["9"] = {"class_type": "TextEncodeQwenImageEditPlus", "inputs": pos}
    g["10"] = {"class_type": "TextEncodeQwenImageEditPlus", "inputs": neg}
    for n, src in (("11", "9"), ("12", "10")):
        g[n] = {"class_type": "FluxKontextMultiReferenceLatentMethod", "inputs": {
            "conditioning": [src, 0], "reference_latents_method": "index_timestep_zero"}}
    if size:
        w, h = (int(v) for v in size.split("x"))
        g["13"] = {"class_type": "EmptySD3LatentImage", "inputs": {"width": w, "height": h, "batch_size": 1}}
    else:
        g["13"] = {"class_type": "VAEEncode", "inputs": {"pixels": ["30", 0], "vae": ["6", 0]}}
    g["14"] = {"class_type": "KSampler", "inputs": {
        "model": ["4", 0], "positive": ["11", 0], "negative": ["12", 0], "latent_image": ["13", 0],
        "seed": seed, "steps": steps, "cfg": 1.0, "sampler_name": "euler", "scheduler": "simple", "denoise": 1.0}}
    g["15"] = {"class_type": "VAEDecode", "inputs": {"samples": ["14", 0], "vae": ["6", 0]}}
    g["16"] = {"class_type": "SaveImage", "inputs": {"images": ["15", 0], "filename_prefix": prefix}}
    return g


def main():
    p = argparse.ArgumentParser()
    p.add_argument("out")
    p.add_argument("prompt")
    p.add_argument("images", nargs="+")
    p.add_argument("--size")
    p.add_argument("--seed", type=int, default=1)
    p.add_argument("--steps", type=int, default=4)
    p.add_argument("--mp", type=float, default=1.0)
    a = p.parse_args()
    names = [upload(i) for i in a.images]
    g = build(names, a.prompt, a.size, a.seed, a.steps, a.mp, "vr_edit/" + os.path.splitext(os.path.basename(a.out))[0])
    try:
        pid = post("/prompt", json.dumps({"prompt": g, "client_id": uuid.uuid4().hex}).encode())["prompt_id"]
    except urllib.error.HTTPError as e:
        print(e.read().decode()[:3000])
        raise
    entry = wait(pid)
    for node in entry["outputs"].values():
        for f in node.get("images", []):
            q = urllib.parse.urlencode({"filename": f["filename"], "subfolder": f.get("subfolder", ""),
                                        "type": f.get("type", "output")})
            open(a.out, "wb").write(urllib.request.urlopen(f"{HOST}/view?{q}").read())
            print("wrote", a.out)
            return
    print("no image:", json.dumps(entry["outputs"])[:1000])


if __name__ == "__main__":
    main()
