#!/usr/bin/env python3
"""
Pixelate & Downsampling Engine for Vanguard-Expedition.
Performs:
1. Precision horizontal slicing of transparent PNG strips into N frames
   (Supports single strip OR multiple split-part strips, e.g. Part1 4-frames + Part2 4-frames)
2. Nearest-neighbor downsampling (Image.NEAREST) to target character height
3. Ground baseline alignment and horizontal frame centering
4. 1xN horizontal strip stitching with minimum gap verification
"""
import argparse
import sys
from pathlib import Path
from PIL import Image, ImageDraw

# Backward compatibility for Pillow < 9
NEAREST = getattr(Image, 'Resampling', Image).NEAREST

TIERS = {
    '5head': {'height': 61, 'canvas': (162, 162), 'baseline': 101},
    '3.5head': {'height': 50, 'canvas': (162, 162), 'baseline': 101},
    '3head': {'height': 39, 'canvas': (162, 162), 'baseline': 101},
    '2head': {'height': 24, 'canvas': (100, 100), 'baseline': 64},
}


def visible_bbox(image):
    """Return bounding box of non-transparent pixels (left, top, right, bottom)."""
    alpha = image.getchannel('A')
    return alpha.getbbox()


def process(input_paths, output_path, total_frames, canvas, target_height, baseline,
            frames_per_part=None, min_gap=50):
    canvas_w, canvas_h = canvas
    if total_frames < 1 or canvas_w < 1 or canvas_h < 1:
        raise ValueError('Frames and canvas dimensions must be positive numbers')
    if not 0 <= min_gap < canvas_w:
        raise ValueError('--min-gap must be nonnegative and smaller than the frame width')

    # Resolve frames per input image
    num_inputs = len(input_paths)
    if frames_per_part:
        if len(frames_per_part) != num_inputs:
            raise ValueError(f'--frames-per-part count ({len(frames_per_part)}) must match input files ({num_inputs})')
        if sum(frames_per_part) != total_frames:
            raise ValueError(f'Sum of --frames-per-part ({sum(frames_per_part)}) must equal total --frames ({total_frames})')
        part_counts = frames_per_part
    else:
        # Default: evenly divide total_frames
        base_n = total_frames // num_inputs
        rem = total_frames % num_inputs
        part_counts = [base_n + (1 if i < rem else 0) for i in range(num_inputs)]

    all_pieces = []
    all_boxes = []

    for idx, (p_path, n_frames) in enumerate(zip(input_paths, part_counts)):
        src = Image.open(p_path).convert('RGBA')

        # Verify alpha channel or auto-key pure black background
        extrema = src.getextrema()
        if extrema[3][0] == 255 and extrema[3][1] == 255:
            w, h = src.size
            corners = [(0, 0), (w - 1, 0), (0, h - 1), (w - 1, h - 1)]
            is_black_bg = all(max(src.getpixel(c)[:3]) <= 25 for c in corners)
            if is_black_bg:
                border_seeds = (
                    [(x, 0) for x in range(0, w, 8)] +
                    [(x, h - 1) for x in range(0, w, 8)] +
                    [(0, y) for y in range(0, h, 8)] +
                    [(w - 1, y) for y in range(0, h, 8)]
                )
                for seed in border_seeds:
                    if src.getpixel(seed)[3] != 0 and max(src.getpixel(seed)[:3]) <= 25:
                        ImageDraw.floodfill(src, seed, (0, 0, 0, 0), thresh=25)
                extrema = src.getextrema()

            if extrema[3][0] == 255 and extrema[3][1] == 255:
                raise ValueError(
                    f'Input image "{p_path}" is completely opaque and not on a solid black background. '
                    'Please provide a transparent PNG or an image with pure black (#000000) background.'
                )

        # Clean up near-invisible compression noise specks (alpha < 8)
        src.putalpha(src.getchannel('A').point(lambda a: 0 if a < 8 else a))

        # Horizontal slice boundaries for this part
        cuts = [round(i * src.width / n_frames) for i in range(n_frames + 1)]
        pieces = [src.crop((cuts[i], 0, cuts[i + 1], src.height)) for i in range(n_frames)]
        boxes = [visible_bbox(p) for p in pieces]

        if not any(boxes):
            raise ValueError(f'Input image "{p_path}" contains no visible character pixels')

        empty_indices = [i + 1 for i, box in enumerate(boxes) if box is None]
        if empty_indices:
            raise ValueError(f'Frame(s) {empty_indices} in "{p_path}" are completely empty! Please check image.')

        all_pieces.extend(pieces)
        all_boxes.extend(boxes)

    # Global scale and baseline across all frames
    heights = sorted(b[3] - b[1] for b in all_boxes)
    typical_height = heights[len(heights) // 2]
    source_baseline = max(b[3] for b in all_boxes)
    top = min(b[1] for b in all_boxes)
    max_width = max(b[2] - b[0] for b in all_boxes)

    # Scale calculation
    scale = (target_height / typical_height) if target_height else 1.0

    # Ensure character fits horizontally inside cell and vertically above baseline
    max_allowed_w = max(10, canvas_w - min_gap)
    max_allowed_h = max(10, baseline)
    scale = min(scale, max_allowed_w / max_width, max_allowed_h / max(1, source_baseline - top))

    if scale <= 0:
        raise ValueError('Computed scale is non-positive. Frame canvas is too small for this sprite')

    sheet = Image.new('RGBA', (canvas_w * total_frames, canvas_h), (0, 0, 0, 0))
    final_boxes = []

    for i, (piece, box) in enumerate(zip(all_pieces, all_boxes)):
        sprite = piece.crop(box)
        w = max(1, round(sprite.width * scale))
        h = max(1, round(sprite.height * scale))

        # Nearest-Neighbor resampling for sharp pixel art
        scaled = sprite.resize((w, h), NEAREST)

        # Horizontal centering within frame cell
        x = (canvas_w - w) // 2

        # Vertical ground baseline alignment (preserves jump / crouch / recoil offsets)
        y = baseline - round((source_baseline - box[1]) * scale)

        # Safety clamp if slightly out of bounds due to rounding
        if y < 0:
            y = 0
        if y + h > canvas_h:
            y = canvas_h - h
        if x < 0:
            x = 0

        sheet.alpha_composite(scaled, (i * canvas_w + x, y))
        final_boxes.append((x, x + w))

    # Gap verification between adjacent frames
    gaps = []
    for i in range(total_frames - 1):
        # Gap = space on right side of frame i + space on left side of frame i+1
        gap = (canvas_w - final_boxes[i][1]) + final_boxes[i + 1][0]
        gaps.append(gap)
        if gap < min_gap:
            raise ValueError(
                f'frames {i + 1} and {i + 2} have only {gap}px blank gap (minimum required: {min_gap}px). '
                'Enlarge canvas or reduce --char-height.'
            )

    output_path = Path(output_path)
    output_path.parent.mkdir(parents=True, exist_ok=True)
    sheet.save(output_path)

    min_actual_gap = min(gaps) if gaps else 0
    print('============================================================')
    print(' [PIXELATE ENGINE COMPLETED]')
    print('------------------------------------------------------------')
    print(f' Output Strip  : {output_path}')
    print(f' Sheet Size    : {sheet.width} x {sheet.height} px ({total_frames} frames)')
    print(f' Cell Size     : {canvas_w} x {canvas_h} px')
    print(f' Target Height : {target_height or "auto"} px (source median: {typical_height}px, scale: {scale:.4f})')
    print(f' Baseline Y    : {baseline} (ground alignment applied)')
    print(f' Input Parts   : {len(input_paths)} image(s) -> {part_counts} frames')
    print(f' Min Frame Gap : {min_actual_gap} px (requirement >= {min_gap}px: PASSED)')
    print('============================================================')


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('--input', nargs='+', required=True, help='Path(s) to raw sprite strip PNG(s) (transparent or pure black background)')
    p.add_argument('--output', required=True, help='Path to save output transparent pixel strip PNG')
    p.add_argument('--frames', type=int, required=True, help='Total number of animation frames (e.g. 8)')
    p.add_argument('--frames-per-part', type=int, nargs='*', help='Frames per input part (e.g. 4 4 for two 4-frame parts)')
    p.add_argument('--tier', choices=['5head', '3.5head', '3head', '2head'], help='Preset proportion tier (auto configures canvas, height, baseline)')
    p.add_argument('--canvas-size', help='Frame canvas dimension WxH (default: 162x162, or 100x100 for familiar)')
    p.add_argument('--char-height', type=int, help='Target character net height in pixels (e.g. 50, 61, 39, 24)')
    p.add_argument('--baseline', type=int, help='Ground baseline Y coordinate (default: ~101 for 162, ~64 for 100)')
    p.add_argument('--min-gap', type=int, default=50, help='Minimum required transparent blank gap between adjacent frames (default: 50)')

    args = p.parse_args()

    try:
        if args.tier:
            tinfo = TIERS[args.tier]
            w, h = tinfo['canvas']
            char_height = args.char_height or tinfo['height']
            baseline = args.baseline if args.baseline is not None else tinfo['baseline']
            if args.canvas_size:
                w, h = map(int, args.canvas_size.lower().split('x'))
        else:
            csize = args.canvas_size or '162x162'
            w, h = map(int, csize.lower().split('x'))
            char_height = args.char_height
            if args.baseline is not None:
                baseline = args.baseline
            else:
                baseline = round(h * 101 / 162) if h == 162 else round(h * 64 / 100)

        if char_height is not None and char_height < 1:
            raise ValueError('--char-height must be a positive integer')

        if not 0 <= baseline < h:
            raise ValueError(f'--baseline ({baseline}) must lie within canvas height ({h})')

        process(
            input_paths=args.input,
            output_path=args.output,
            total_frames=args.frames,
            canvas=(w, h),
            target_height=args.char_height,
            baseline=baseline,
            frames_per_part=args.frames_per_part,
            min_gap=args.min_gap,
        )
    except (ValueError, OSError) as exc:
        p.error(str(exc))


if __name__ == '__main__':
    main()
