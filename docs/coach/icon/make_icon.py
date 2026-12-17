#!/usr/bin/env python3
"""Generates TrainingLoop Coach icon SVGs: coach goose (cap + clipboard) in the style
of the TrainingLoop running goose (docs/icon/AppIcon.svg on design/goose-icon)."""
import sys

TEAL, CORAL, INK, AMBER, WHITE = "#0E7C9E", "#FF6B52", "#0F2F3A", "#FFB23F", "#FFFFFF"
SKEW = 'transform="translate(110 0) skewX(-12)"'

LETTERS = {
    # slanted block letters, same skew and stroke weight as the TL ligature
    "C": ['<rect x="215" y="170" width="170" height="690"/>',
          '<rect x="215" y="170" width="470" height="150"/>',
          '<rect x="215" y="710" width="560" height="150"/>'],
    "TL": ['<rect x="120" y="170" width="440" height="150"/>',
           '<rect x="255" y="170" width="170" height="690"/>',
           '<rect x="255" y="700" width="560" height="160"/>'],
    "": [],
}

FOOT = "M-4 -14 L92 -22 L80 2 L106 18 L72 24 L84 46 L-4 32 Z"
BODY = ("M300 430 C380 470 460 450 560 440 C690 430 730 520 690 600 "
        "C650 680 520 700 430 660 C350 625 320 540 300 430 Z")
NECK = "M640 470 C650 400 630 350 670 300"
NECK2 = "M640 470 C650 420 640 380 660 340"
# cap: crown and bill as one shape, one outline
CAP = ("M620 266 C606 178 774 166 788 232 L858 232 C876 232 876 258 858 258 "
       "L770 262 C720 262 668 262 620 266 Z")
BOARD_T = 'transform="translate(470 560) rotate(-10) scale(0.88) translate(-470 -560)"'
WING = "M650 480 C610 480 545 520 505 585 C565 600 625 575 655 535 Z"


def goose(halo):
    """Returns the goose: halo layer (background colour) then the drawing."""
    h = []
    hw = 46
    for d in ("M482 650 L470 790", "M592 650 L612 790"):
        h.append(f'<path d="{d}" fill="none" stroke="{halo}" stroke-width="80"/>')
    for x, y in ((470, 790), (612, 790)):
        h.append(f'<path d="{FOOT}" transform="translate({x} {y})" fill="{halo}" stroke="{halo}" stroke-width="42"/>')
    h.append(f'<path d="{NECK}" fill="none" stroke="{halo}" stroke-width="136"/>')
    h.append(f'<path d="{BODY}" fill="{halo}" stroke="{halo}" stroke-width="{hw}"/>')
    h.append(f'<circle cx="700" cy="280" r="72" fill="{halo}" stroke="{halo}" stroke-width="{hw}"/>')
    h.append(f'<path d="M758 262 L890 292 L760 328 Z" fill="{halo}" stroke="{halo}" stroke-width="{hw}"/>')
    h.append(f'<path d="{CAP}" fill="{halo}" stroke="{halo}" stroke-width="{hw}"/>')
    h.append(f'<circle cx="694" cy="180" r="15" fill="{halo}" stroke="{halo}" stroke-width="42"/>')
    h.append(f'<rect x="375" y="420" width="200" height="250" rx="14" {BOARD_T} fill="{halo}" stroke="{halo}" stroke-width="{hw}"/>')

    g = []
    for d in ("M482 650 L470 790", "M592 650 L612 790"):
        g.append(f'<path d="{d}" fill="none" stroke="{INK}" stroke-width="50"/>')
        g.append(f'<path d="{d}" fill="none" stroke="{AMBER}" stroke-width="32"/>')
    for x, y in ((470, 790), (612, 790)):
        g.append(f'<path d="{FOOT}" transform="translate({x} {y})" fill="{AMBER}" stroke="{INK}" stroke-width="12"/>')
    g.append(f'<path d="{NECK}" fill="none" stroke="{INK}" stroke-width="106"/>')
    g.append(f'<path d="{BODY}" fill="{WHITE}" stroke="{INK}" stroke-width="16"/>')
    g.append(f'<path d="{NECK}" fill="none" stroke="{WHITE}" stroke-width="74"/>')
    g.append(f'<circle cx="700" cy="280" r="72" fill="{WHITE}" stroke="{INK}" stroke-width="16"/>')
    g.append(f'<path d="{NECK2}" fill="none" stroke="{WHITE}" stroke-width="74"/>')
    g.append(f'<path d="M758 262 L890 292 L760 328 Z" fill="{AMBER}" stroke="{INK}" stroke-width="16"/>')
    # cap: button sticks out on top, crown and bill are one outline
    g.append(f'<circle cx="694" cy="180" r="15" fill="{CORAL}" stroke="{INK}" stroke-width="12"/>')
    g.append(f'<path d="{CAP}" fill="{CORAL}" stroke="{INK}" stroke-width="16"/>')
    g.append(f'<circle cx="724" cy="296" r="14" fill="{INK}"/>')
    g.append(f'<path d="M704 272 L748 280" stroke="{INK}" stroke-width="12"/>')
    # clipboard
    g.append(f'<g {BOARD_T}>'
             f'<rect x="375" y="420" width="200" height="250" rx="14" fill="{AMBER}" stroke="{INK}" stroke-width="16"/>'
             f'<rect x="400" y="458" width="150" height="190" rx="4" fill="{WHITE}" stroke="{INK}" stroke-width="10"/>'
             f'<path d="M424 510 L438 526 L462 496 M480 512 H528 M424 568 L438 584 L462 554 M480 570 H528 M424 620 H500" '
             f'fill="none" stroke="{INK}" stroke-width="10"/>'
             f'<rect x="435" y="398" width="80" height="44" rx="12" fill="{INK}"/></g>')
    # wing holding the board
    g.append(f'<path d="{WING}" fill="{WHITE}" stroke="{INK}" stroke-width="16"/>')
    g.append(f'<path d="M585 540 L600 565 M620 520 L632 545" stroke="{INK}" stroke-width="12"/>')
    return ('<g stroke-linecap="round" stroke-linejoin="round">' + "".join(h) + "</g>"
            '<g stroke-linecap="round" stroke-linejoin="round">' + "".join(g) + "</g>")


def icon(letter="C", bg=TEAL, letter_fill=CORAL):
    parts = [f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1024 1024" width="1024" height="1024">',
             f'<rect width="1024" height="1024" fill="{bg}"/>']
    if LETTERS[letter]:
        parts.append(f'<g fill="{letter_fill}" {SKEW}>' + "".join(LETTERS[letter]) + "</g>")
    parts.append(goose(bg))
    parts.append("</svg>")
    return "\n".join(parts) + "\n"


if __name__ == "__main__":
    letter = sys.argv[1] if len(sys.argv) > 1 else "C"
    bg = sys.argv[2] if len(sys.argv) > 2 else TEAL
    fill = sys.argv[3] if len(sys.argv) > 3 else CORAL
    sys.stdout.write(icon(letter, bg, fill))
