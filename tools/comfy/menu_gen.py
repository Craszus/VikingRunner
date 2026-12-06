"""Text-to-image with the local ComfyUI models, for the menu concepts
(tools/comfy/menu_concepts.py).

Usage: python menu_gen.py out.png "prompt" [--model z|qwen|krea] [--size 1344x768] [--seed 1] [--steps N] [--cfg X]
       python menu_gen.py --batch jobs.json     (a list of {out, prompt, size, seed, model})
Needs ComfyUI on 127.0.0.1:8188.
"""
import argparse
import json
import os
import sys
import time
import urllib.error
import urllib.parse
import urllib.request
import uuid

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from make_model import HOST, post, wait  # noqa: E402


def build(model, prompt, size, seed, steps, cfg, prefix, neg=""):
    w, h = (int(v) for v in size.split("x"))
    if model == "z":
        g = {
            "1": {"class_type": "UNETLoader", "inputs": {"unet_name": "z_image_turbo_bf16.safetensors", "weight_dtype": "default"}},
            "3": {"class_type": "ModelSamplingAuraFlow", "inputs": {"model": ["1", 0], "shift": 3.0}},
            "5": {"class_type": "CLIPLoader", "inputs": {"clip_name": "qwen_3_4b.safetensors", "type": "lumina2", "device": "default"}},
            "6": {"class_type": "VAELoader", "inputs": {"vae_name": "ae.safetensors"}},
            "9": {"class_type": "CLIPTextEncode", "inputs": {"clip": ["5", 0], "text": prompt}},
            "10": {"class_type": "ConditioningZeroOut", "inputs": {"conditioning": ["9", 0]}},
            "13": {"class_type": "EmptySD3LatentImage", "inputs": {"width": w, "height": h, "batch_size": 1}},
            "14": {"class_type": "KSampler", "inputs": {
                "model": ["3", 0], "positive": ["9", 0], "negative": ["10", 0], "latent_image": ["13", 0],
                "seed": seed, "steps": steps or 9, "cfg": cfg or 1.0, "sampler_name": "res_multistep",
                "scheduler": "simple", "denoise": 1.0}},
        }
    elif model == "qwen":
        g = {
            "1": {"class_type": "UNETLoader", "inputs": {"unet_name": "qwen_image_2.1_int8_convrot.safetensors", "weight_dtype": "default"}},
            "3": {"class_type": "ModelSamplingAuraFlow", "inputs": {"model": ["1", 0], "shift": 3.1}},
            "5": {"class_type": "CLIPLoader", "inputs": {"clip_name": "qwen3.5_9b_qwen_image_2.1_pe_t2i.int8_convrot.safetensors",
                                                         "type": "qwen_image", "device": "default"}},
            "6": {"class_type": "VAELoader", "inputs": {"vae_name": "qwen_image_2.1_vae_bf16.safetensors"}},
            "9": {"class_type": "TextEncodeQwenImage21", "inputs": {"clip": ["5", 0], "prompt": prompt,
                                                                    "negative_prompt": neg, "resolution": 1024, "images": {}}},
            "13": {"class_type": "EmptySD3LatentImage", "inputs": {"width": w, "height": h, "batch_size": 1}},
            "14": {"class_type": "KSampler", "inputs": {
                "model": ["3", 0], "positive": ["9", 0], "negative": ["9", 1], "latent_image": ["13", 0],
                "seed": seed, "steps": steps or 24, "cfg": cfg or 4.0, "sampler_name": "euler",
                "scheduler": "simple", "denoise": 1.0}},
        }
    else:
        raise SystemExit("unknown model " + model)
    g["15"] = {"class_type": "VAEDecode", "inputs": {"samples": ["14", 0], "vae": ["6", 0]}}
    g["16"] = {"class_type": "SaveImage", "inputs": {"images": ["15", 0], "filename_prefix": prefix}}
    return g


def run(out, prompt, model="z", size="1344x768", seed=1, steps=0, cfg=0.0, neg=""):
    g = build(model, prompt, size, seed, steps, cfg, "vr_menu/" + os.path.splitext(os.path.basename(out))[0], neg)
    started = time.time()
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
            data = urllib.request.urlopen(f"{HOST}/view?{q}").read()
            open(out, "wb").write(data)
            print("wrote %s (%.0f s, %d kB)" % (out, time.time() - started, len(data) // 1024), flush=True)
            return


def main():
    p = argparse.ArgumentParser()
    p.add_argument("out", nargs="?")
    p.add_argument("prompt", nargs="?")
    p.add_argument("--batch")
    p.add_argument("--force", action="store_true")
    p.add_argument("--model", default="z")
    p.add_argument("--size", default="1344x768")
    p.add_argument("--seed", type=int, default=1)
    p.add_argument("--steps", type=int, default=0)
    p.add_argument("--cfg", type=float, default=0.0)
    a = p.parse_args()
    if a.batch:
        for job in json.load(open(a.batch, encoding="utf-8")):
            if os.path.exists(job["out"]) and not a.force:
                continue
            run(job["out"], job["prompt"], job.get("model", a.model), job.get("size", a.size), job.get("seed", a.seed),
                job.get("steps", 0), job.get("cfg", 0.0))
    else:
        run(a.out, a.prompt, a.model, a.size, a.seed, a.steps, a.cfg)


if __name__ == "__main__":
    main()
