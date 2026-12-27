#!/usr/bin/env python3
"""Generates the small tiling textures used by the engine-side visuals (docs/ART_STYLE.md, rule 4).

    python3 tools/gen_visual_textures.py        # writes game/visuals/textures/*.png

waves.png   64x64   seamless light web for the sea (two copies scroll over each other)
clouds.png  256x64  streaky dusk clouds, seamless sideways, for the sky dome
blob.png    32x32   soft disc for the shadow under a character
"""
from pathlib import Path

import numpy as np
from PIL import Image

OUT = Path(__file__).resolve().parent.parent / "game/visuals/textures"
rng = np.random.default_rng(7)


def save(name: str, values: np.ndarray) -> None:
    Image.fromarray((np.clip(values, 0, 1) * 255).round().astype(np.uint8), "L").save(OUT / name)


def waves(size: int = 64, cells: int = 5) -> np.ndarray:
    """Distance to the border between random cells on a torus: bright crests, dark troughs."""
    grid = np.stack(np.meshgrid(np.arange(cells), np.arange(cells)), -1).reshape(-1, 2)
    points = (grid + rng.uniform(0.1, 0.9, grid.shape)) / cells
    y, x = np.mgrid[0:size, 0:size] / size
    # A periodic warp turns the straight cell borders into wavy ones.
    warp = 0.035
    x, y = (x + warp * np.sin(2 * np.pi * (2 * y + 0.2)) + warp * 0.6 * np.sin(2 * np.pi * (4 * y + x)),
            y + warp * np.sin(2 * np.pi * (2 * x + 0.6)) + warp * 0.6 * np.sin(2 * np.pi * (4 * x - y)))
    pixels = (np.stack([x, y], -1) % 1.0)[:, :, None, :]
    delta = np.abs(pixels - points[None, None])
    delta = np.minimum(delta, 1 - delta)
    near = np.sort(np.hypot(delta[..., 0], delta[..., 1]), axis=-1)
    edge = (near[..., 1] - near[..., 0]) * cells
    return np.clip(1 - edge * 1.7, 0, 1) ** 1.6


def clouds(width: int = 256, height: int = 64) -> np.ndarray:
    """Periodic noise in Fourier space, stretched sideways into streaks."""
    fy = np.fft.fftfreq(height)[:, None] * height
    fx = np.fft.fftfreq(width)[None, :] * width
    radius = np.sqrt((fx / 1.2) ** 2 + (fy * 1.1) ** 2)
    spectrum = np.where(radius > 0.9, 1 / np.maximum(radius, 1) ** 1.7, 0)
    noise = np.fft.ifft2(np.fft.fft2(rng.standard_normal((height, width))) * spectrum).real
    noise = (noise - noise.mean()) / noise.std()
    return np.clip((noise - 0.15) / 1.6, 0, 1) ** 0.9


def blob(size: int = 32) -> np.ndarray:
    y, x = (np.mgrid[0:size, 0:size] + 0.5) / size * 2 - 1
    t = np.clip((1 - np.hypot(x, y)) / 0.75, 0, 1)
    return t * t * (3 - 2 * t)


OUT.mkdir(parents=True, exist_ok=True)
save("waves.png", waves())
save("clouds.png", clouds())
save("blob.png", blob())
