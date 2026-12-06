"""Contact sheets and MP4s of the fights recorded by tools/combat_shots.gd.

Usage: python tools/combat_sheet.py <out dir>

<out dir>/frames/<name>/f_000.jpg ... (30 frames a second) become
    <out dir>/<name>.mp4                one clip per sequence
    <out dir>/moves_<kind>.mp4, .jpg    a kind's moves one after the other, and a sheet (a row per move)
    <out dir>/fights.mp4, fight_<name>.jpg
Needs ffmpeg on the PATH.
"""
import glob
import os
import subprocess
import sys

from PIL import Image, ImageDraw

KINDS = ["vette", "viking", "draug", "volve", "wolf"]


def frames(d):
    return sorted(glob.glob(os.path.join(d, "f_*.jpg")))


def video(d, dst, label):
    """The frames in `d` as an MP4 (even size, a label in the corner)."""
    if not frames(d):
        return False
    text = "drawtext=fontfile='C\:/Windows/Fonts/arialbd.ttf':text='%s':x=12:y=10:fontsize=22:fontcolor=white:borderw=2:bordercolor=black" % label
    cmd = ["ffmpeg", "-y", "-loglevel", "error", "-framerate", "30", "-i", os.path.join(d, "f_%03d.jpg"),
           "-vf", "scale=trunc(iw/2)*2:trunc(ih/2)*2," + text, "-c:v", "libx264", "-pix_fmt", "yuv420p", "-crf", "20",
           "-movflags", "+faststart", dst]
    if subprocess.run(cmd).returncode != 0:
        cmd[cmd.index("-vf") + 1] = "scale=trunc(iw/2)*2:trunc(ih/2)*2"
        subprocess.run(cmd, check=True)
    return True


def concat(parts, dst):
    if not parts:
        return
    lst = dst + ".txt"
    with open(lst, "w") as f:
        for p in parts:
            f.write("file '%s'\n" % os.path.abspath(p).replace("\\", "/"))
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-f", "concat", "-safe", "0", "-i", lst, "-c:v", "libx264",
                    "-pix_fmt", "yuv420p", "-crf", "20", "-movflags", "+faststart", dst], check=True)
    os.remove(lst)


def strip(d, count, width):
    """`count` frames of a sequence, evenly spread, side by side."""
    files = frames(d)
    if not files:
        return None
    pick = [files[round(i * (len(files) - 1) / max(count - 1, 1))] for i in range(count)]
    ims = [Image.open(f).convert("RGB") for f in pick]
    h = round(ims[0].height * width / ims[0].width)
    row = Image.new("RGB", (width * count, h + 20), (24, 22, 20))
    for i, im in enumerate(ims):
        row.paste(im.resize((width, h), Image.LANCZOS), (i * width, 20))
    return row


def sheet(rows, dst):
    rows = [r for r in rows if r is not None]
    if not rows:
        return
    out = Image.new("RGB", (max(r.width for r in rows), sum(r.height for r in rows)), (24, 22, 20))
    y = 0
    for r in rows:
        out.paste(r, (0, y))
        y += r.height
    out.save(dst, quality=88)
    print("wrote", dst, out.size)


def main():
    out = sys.argv[1]
    root = os.path.join(out, "frames")
    names = sorted(os.listdir(root)) if os.path.isdir(root) else []
    for kind in KINDS:
        mine = [n for n in names if n.startswith(kind + "_")]
        mine.sort(key=lambda n: os.path.getmtime(os.path.join(root, n)))
        rows, clips = [], []
        for n in mine:
            dst = os.path.join(out, n + ".mp4")
            if video(os.path.join(root, n), dst, n.replace("_", " ")):
                clips.append(dst)
            row = strip(os.path.join(root, n), 9, 420)
            if row is not None:
                ImageDraw.Draw(row).text((4, 4), n.replace("_", " "), fill=(240, 230, 200))
                rows.append(row)
        sheet(rows, os.path.join(out, "moves_%s.jpg" % kind))
        concat(clips, os.path.join(out, "moves_%s.mp4" % kind))
        for c in clips:
            os.remove(c)
    fights = [n for n in names if n.startswith("fight_")]
    fights.sort(key=lambda n: os.path.getmtime(os.path.join(root, n)))
    clips = []
    for n in fights:
        dst = os.path.join(out, n + ".mp4")
        if video(os.path.join(root, n), dst, n.replace("_", " ")):
            clips.append(dst)
        files = frames(os.path.join(root, n))
        rows = []
        per = 6
        total = min(24, len(files))
        pick = [files[round(i * (len(files) - 1) / max(total - 1, 1))] for i in range(total)]
        for r in range(0, total, per):
            ims = [Image.open(f).convert("RGB") for f in pick[r:r + per]]
            w = 400
            h = round(ims[0].height * w / ims[0].width)
            row = Image.new("RGB", (w * per, h), (24, 22, 20))
            for i, im in enumerate(ims):
                row.paste(im.resize((w, h), Image.LANCZOS), (i * w, 0))
            rows.append(row)
        sheet(rows, os.path.join(out, n + ".jpg"))
    concat(clips, os.path.join(out, "fights.mp4"))


if __name__ == "__main__":
    main()
