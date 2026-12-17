#!/usr/bin/env python3
"""
Captures deterministic 60 fps MP4 videos (with audio) for entries under
`entries/*/main.tscn` using each entry's `duration_sec` from `entry.json`.

Optionally concatenates all rendered videos into a single compilation MP4
and prints ready-to-paste YouTube chapter timestamps.

Usage:
  python3 tools/capture_videos.py [--out DIR] [--fps 60] [--only SLUG ...]
                                  [--max-duration SEC] [--skip-existing]
                                  [--compilation]
"""

from __future__ import annotations

import argparse
import json
import os
import subprocess
import sys
import tempfile
from pathlib import Path

PROJECT_ROOT = Path(__file__).resolve().parent.parent
_PKG_ROOT = PROJECT_ROOT.parents[4] / "packages" / "python" / "pypi-agentic-asset-pipeline"
if _PKG_ROOT.is_dir() and str(_PKG_ROOT) not in sys.path:
    sys.path.insert(0, str(_PKG_ROOT))

from agentic_asset_pipeline.qa import capture_scene_video, discover_gallery_entries  # noqa: E402


def _load_entry_meta(project_dir: Path, slug: str) -> dict:
    meta_path = project_dir / "entries" / slug / "entry.json"
    if meta_path.is_file():
        try:
            return json.loads(meta_path.read_text(encoding="utf-8"))
        except Exception:
            pass
    return {}


def _format_ts(seconds: float) -> str:
    total = int(round(seconds))
    mins, secs = divmod(total, 60)
    hours, mins = divmod(mins, 60)
    if hours > 0:
        return f"{hours}:{mins:02d}:{secs:02d}"
    return f"{mins:02d}:{secs:02d}"


def _probe_duration(video_path: Path) -> float | None:
    res = subprocess.run(
        [
            "ffprobe",
            "-v",
            "error",
            "-show_entries",
            "format=duration",
            "-of",
            "default=noprint_wrappers=1:nokey=1",
            str(video_path),
        ],
        capture_output=True,
        text=True,
    )
    if res.returncode == 0 and res.stdout.strip():
        try:
            return float(res.stdout.strip())
        except ValueError:
            return None
    return None


def _build_compilation(clips: list[tuple[str, dict, Path]], out_file: Path) -> bool:
    if not clips:
        return False
    with tempfile.NamedTemporaryFile("w", suffix=".txt", delete=False, encoding="utf-8") as tf:
        list_path = Path(tf.name)
        for _, _, clip_path in clips:
            escaped = str(clip_path.resolve()).replace("'", "'\\''")
            tf.write(f"file '{escaped}'\n")

    try:
        res = subprocess.run(
            [
                "ffmpeg",
                "-y",
                "-f",
                "concat",
                "-safe",
                "0",
                "-i",
                str(list_path),
                "-c",
                "copy",
                "-movflags",
                "+faststart",
                str(out_file),
            ],
            capture_output=True,
            text=True,
        )
        return res.returncode == 0 and out_file.is_file()
    finally:
        list_path.unlink(missing_ok=True)


def _build_highlight_reel(
    clips: list[tuple[str, dict, Path]],
    out_file: Path,
    clip_sec: float = 18.0,
    fade_sec: float = 0.35,
) -> tuple[bool, list[tuple[float, str, dict]]]:
    """Extract a representative middle segment from each clip with audio/video fades and concatenate."""
    if not clips:
        return False, []

    chapters: list[tuple[float, str, dict]] = []
    offset = 0.0

    with tempfile.TemporaryDirectory() as tmp:
        tmp_dir = Path(tmp)
        seg_paths: list[Path] = []
        for idx, (slug, meta, clip_path) in enumerate(clips):
            total_dur = _probe_duration(clip_path) or float(meta.get("duration_sec", 60.0))
            seg_len = min(clip_sec, total_dur)
            start = max(0.0, min(total_dur - seg_len, total_dur * 0.40))
            fade_out_start = max(0.0, seg_len - fade_sec)
            seg_out = tmp_dir / f"seg_{idx:03d}.mp4"

            vf = f"fade=t=in:st=0:d={fade_sec:.2f},fade=t=out:st={fade_out_start:.2f}:d={fade_sec:.2f}"
            af = f"afade=t=in:st=0:d={fade_sec:.2f},afade=t=out:st={fade_out_start:.2f}:d={fade_sec:.2f}"
            res = subprocess.run(
                [
                    "ffmpeg",
                    "-y",
                    "-ss",
                    f"{start:.3f}",
                    "-t",
                    f"{seg_len:.3f}",
                    "-i",
                    str(clip_path),
                    "-vf",
                    vf,
                    "-af",
                    af,
                    "-c:v",
                    "libx264",
                    "-pix_fmt",
                    "yuv420p",
                    "-crf",
                    "18",
                    "-preset",
                    "medium",
                    "-c:a",
                    "aac",
                    "-b:a",
                    "192k",
                    "-ar",
                    "48000",
                    "-ac",
                    "2",
                    str(seg_out),
                ],
                capture_output=True,
                text=True,
            )
            if res.returncode != 0 or not seg_out.is_file():
                return False, []

            chapters.append((offset, slug, meta))
            actual_dur = _probe_duration(seg_out) or seg_len
            offset += actual_dur
            seg_paths.append(seg_out)

        list_path = tmp_dir / "concat.txt"
        list_path.write_text(
            "".join(f"file '{str(p).replace(chr(39), chr(39) + chr(92) + chr(39) + chr(39))}'\n" for p in seg_paths),
            encoding="utf-8",
        )
        res = subprocess.run(
            [
                "ffmpeg",
                "-y",
                "-f",
                "concat",
                "-safe",
                "0",
                "-i",
                str(list_path),
                "-c",
                "copy",
                "-movflags",
                "+faststart",
                str(out_file),
            ],
            capture_output=True,
            text=True,
        )
        return res.returncode == 0 and out_file.is_file(), chapters


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Render per-entry MP4 videos using entry.json duration_sec.")
    parser.add_argument("--out", default=str(PROJECT_ROOT / "gallery_videos"), help="Output directory (default: gallery_videos/)")
    parser.add_argument("--fps", type=int, default=60, help="Fixed FPS (default: 60)")
    parser.add_argument("--only", nargs="+", help="Render only matching entry slugs (case-insensitive substring match)")
    parser.add_argument("--exclude", nargs="+", help="Exclude matching entry slugs (case-insensitive substring match)")
    parser.add_argument("--max-duration", type=float, default=None, help="Cap duration in seconds (useful for quick tests)")
    parser.add_argument("--skip-existing", action="store_true", help="Skip entries whose output MP4 already exists")
    parser.add_argument("--compilation", action="store_true", help="Concatenate rendered clips into _compilation.mp4 and print YouTube chapters")
    parser.add_argument("--highlight-sec", type=float, default=None, help="Build a highlight reel (_highlight_reel.mp4) taking N seconds per entry")
    parser.add_argument("--order", nargs="+", help="Explicit slug order (matched slugs come first in this order, remaining alphabetically)")
    parser.add_argument("--godot", default=os.environ.get("GODOT_BIN", "godot"), help="Godot executable")
    args = parser.parse_args(argv)

    out_dir = Path(args.out).resolve()
    out_dir.mkdir(parents=True, exist_ok=True)

    slugs = discover_gallery_entries(PROJECT_ROOT)
    if args.only:
        needles = [s.lower() for s in args.only]
        slugs = [s for s in slugs if any(n in s.lower() for n in needles)]
    if args.exclude:
        ex_needles = [s.lower() for s in args.exclude]
        slugs = [s for s in slugs if not any(n in s.lower() for n in ex_needles)]
    if args.order:
        order_map = {s.lower(): idx for idx, s in enumerate(args.order)}
        slugs = sorted(slugs, key=lambda s: (order_map.get(s.lower(), len(order_map)), s.lower()))

    if not slugs:
        print("No matching entries found.", file=sys.stderr)
        return 1

    rendered: list[tuple[str, dict, Path]] = []
    all_ok = True

    for slug in slugs:
        meta = _load_entry_meta(PROJECT_ROOT, slug)
        duration = float(meta.get("duration_sec", 60.0))
        if args.max_duration is not None:
            duration = min(duration, args.max_duration)

        out_mp4 = out_dir / f"{slug.replace(' ', '_')}.mp4"
        if args.skip_existing and out_mp4.is_file() and out_mp4.stat().st_size > 0:
            print(f"  [SKIP] {slug} ({duration:.2f}s) -> {out_mp4.name}")
            rendered.append((slug, meta, out_mp4))
            continue

        print(f"  [RUN ] {slug} ({duration:.2f}s @ {args.fps}fps) -> {out_mp4.name}", flush=True)
        ok = capture_scene_video(
            project_dir=PROJECT_ROOT,
            entry_scene=f"res://entries/{slug}/main.tscn",
            out_video=out_mp4,
            duration_sec=duration,
            wait_sec=0.0,
            fps=args.fps,
            godot_bin=args.godot,
        )
        print(f"  [{'OK  ' if ok else 'ERR '}] {slug} -> {out_mp4.name}", flush=True)
        if ok:
            rendered.append((slug, meta, out_mp4))
        else:
            all_ok = False

    if args.compilation and rendered:
        comp_path = out_dir / "_compilation.mp4"
        print(f"\nBuilding compilation -> {comp_path.name} ...", flush=True)
        if _build_compilation(rendered, comp_path):
            print(f"  [OK  ] {comp_path}")
            print("\nYouTube Chapters:")
            offset = 0.0
            for slug, meta, clip_path in rendered:
                title = meta.get("title") or slug
                agent = meta.get("agent") or slug
                print(f"{_format_ts(offset)} {agent} — {title}")
                dur = _probe_duration(clip_path)
                offset += dur if dur is not None else float(meta.get("duration_sec", 60.0))
        else:
            print("  [ERR ] Failed to build compilation.", file=sys.stderr)
            all_ok = False

    if args.highlight_sec and rendered:
        reel_path = out_dir / "_highlight_reel.mp4"
        print(f"\nBuilding highlight reel ({args.highlight_sec:.1f}s/clip) -> {reel_path.name} ...", flush=True)
        ok_reel, chapters = _build_highlight_reel(rendered, reel_path, clip_sec=args.highlight_sec)
        if ok_reel:
            print(f"  [OK  ] {reel_path}")
            print("\nYouTube Chapters (Highlight Reel):")
            for offset, slug, meta in chapters:
                title = meta.get("title") or slug
                agent = meta.get("agent") or slug
                print(f"{_format_ts(offset)} {agent} — {title}")
        else:
            print("  [ERR ] Failed to build highlight reel.", file=sys.stderr)
            all_ok = False

    return 0 if all_ok else 1


if __name__ == "__main__":
    raise SystemExit(main())
