#!/usr/bin/env python3
"""Animate a still frame into an anime clip with Wan 2.2 I2V on a free Hugging Face ZeroGPU Space.

Usage: python3 tools/make_clip.py <frame.png|jpg> <out.mp4> "<motion prompt>" [seconds]
Stdlib only. Uses the token in ~/.cache/huggingface/token so the GPU time counts against your free quota.
"""
import json
import mimetypes
import os
import sys
import urllib.request
import uuid

SPACE = os.environ.get("GUILD_VIDEO_SPACE", "https://saravutw-wan2-2-i2v-lightning-4-8step-custom.hf.space")
TOKEN = open(os.path.expanduser("~/.cache/huggingface/token")).read().strip()
NEG = ("blurry, low quality, chaotic, deformed, extra limbs, morphing faces, changing outfits, watermark, text, "
       "bad anatomy, shaky camera, photorealistic, 3d render")


def req(url, data=None, headers=None, method=None):
    h = {"Authorization": f"Bearer {TOKEN}", **(headers or {})}
    return urllib.request.urlopen(urllib.request.Request(url, data=data, headers=h, method=method), timeout=900)


def upload(path):
    boundary = uuid.uuid4().hex
    mime = mimetypes.guess_type(path)[0] or "image/png"
    body = (f"--{boundary}\r\nContent-Disposition: form-data; name=\"files\"; filename=\"{os.path.basename(path)}\"\r\n"
            f"Content-Type: {mime}\r\n\r\n").encode() + open(path, "rb").read() + f"\r\n--{boundary}--\r\n".encode()
    with req(f"{SPACE}/gradio_api/upload", body, {"Content-Type": f"multipart/form-data; boundary={boundary}"}) as r:
        return json.load(r)[0], mime


def generate(frame, prompt, seconds):
    remote, mime = upload(frame)
    image = {"path": remote, "orig_name": os.path.basename(frame), "mime_type": mime, "meta": {"_type": "gradio.FileData"}}
    data = [image, None, prompt, 6, NEG, seconds, 1, 1, 42, True, 6, "UniPCMultistep", 3.0, 16, False, True]
    with req(f"{SPACE}/gradio_api/call/generate_video", json.dumps({"data": data}).encode(), {"Content-Type": "application/json"}) as r:
        event = json.load(r)["event_id"]
    event_type = None
    with req(f"{SPACE}/gradio_api/call/generate_video/{event}") as r:   # server-sent events until complete/error
        for raw in r:
            line = raw.decode().strip()
            if line.startswith("event:"):
                event_type = line[6:].strip()
            elif line.startswith("data:"):
                payload = line[5:].strip()
                if event_type == "error":
                    raise SystemExit(f"Space error: {payload}")
                if event_type == "complete":
                    return json.loads(payload)
    raise SystemExit("stream ended without a result")


def find_video(obj):
    if isinstance(obj, dict):
        if obj.get("url") and str(obj.get("path", obj["url"])).endswith((".mp4", ".webm")):
            return obj["url"]
        for v in obj.values():
            u = find_video(v)
            if u:
                return u
    if isinstance(obj, list):
        for v in obj:
            u = find_video(v)
            if u:
                return u
    return None


if __name__ == "__main__":
    frame, out, prompt = sys.argv[1:4]
    seconds = float(sys.argv[4]) if len(sys.argv) > 4 else 5
    result = generate(frame, prompt, seconds)
    url = find_video(result)
    if not url:
        raise SystemExit(f"no video in result: {json.dumps(result)[:500]}")
    os.makedirs(os.path.dirname(out) or ".", exist_ok=True)
    with req(url) as r, open(out, "wb") as f:
        f.write(r.read())
    print("saved", out, os.path.getsize(out) // 1024, "KB")
