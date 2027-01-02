#!/usr/bin/env python3
"""decode.py CLIP.raw OUT.mp4 [SCALE]: turn a framerec clip into a video.

Every frame is shown for as long as the watch showed it (60 pictures a
second). Prints how evenly the watch drew them.
"""
import struct
import subprocess
import sys

import numpy as np

HEAD = struct.Struct("<IIIIQ")
FPS = 60


def frames(path):
    data = open(path, "rb").read()
    at, old = 0, None
    while at + HEAD.size <= len(data):
        magic, w, h, words, us = HEAD.unpack_from(data, at)
        at += HEAD.size
        if magic != 0x46524D45 or at + words * 4 > len(data):
            break
        runs = np.frombuffer(data, "<u4", words, at)
        at += words * 4
        if old is None or old.size != w * h:
            old = np.zeros(w * h, "<u4")
        i = pos = 0
        while i < words:
            n = int(runs[i])
            i += 1
            if n >> 31:
                n &= 0x7FFFFFFF
                old[pos:pos + n] ^= runs[i:i + n]
                i += n
            pos += n
        yield us, w, h, old.reshape(h, w)[::-1].tobytes()


def main():
    scale = int(sys.argv[3]) if len(sys.argv) > 3 else 3
    clip = list(frames(sys.argv[1]))
    if not clip:
        sys.exit("empty clip")
    start, w, h, _ = clip[0]
    out = subprocess.Popen(
        ["ffmpeg", "-y", "-loglevel", "error", "-f", "rawvideo", "-pix_fmt",
         "rgb0", "-s", f"{w}x{h}", "-r", str(FPS), "-i", "-", "-vf",
         f"scale={w * scale}:{h * scale}:flags=lanczos", "-c:v", "libx264",
         "-crf", "14", "-pix_fmt", "yuv420p", "-movflags", "+faststart",
         sys.argv[2]], stdin=subprocess.PIPE)
    i = 0
    for tick in range(int((clip[-1][0] - start) * FPS / 1e6) + FPS // 2):
        shown = start + (tick + 0.5) * 1e6 / FPS
        while i + 1 < len(clip) and clip[i + 1][0] <= shown:
            i += 1
        out.stdin.write(clip[i][3])
    out.stdin.close()
    out.wait()
    gaps = np.diff([c[0] for c in clip]) / 1000
    moving = gaps[gaps < 100]  # longer gaps: the picture stood still
    if moving.size:
        print(f"{len(clip)} frames in {(clip[-1][0] - start) / 1e6:.1f} s, "
              f"{1000 / moving.mean():.0f} per second while moving, "
              f"gap median {np.median(moving):.1f} "
              f"p95 {np.percentile(moving, 95):.1f} "
              f"max {moving.max():.1f} ms")


main()
