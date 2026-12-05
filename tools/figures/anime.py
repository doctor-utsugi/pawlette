"""What makes a MakeHuman head read as anime: big eyes with highlights, small nose and mouth,
lashes, brows, a mouth line and clumped hair. Used by make_figures.py for the anime figures.
"""
import numpy as np

# eyes: how much wider and taller; hair: colour name and cut.
STYLES = {
    "woman": {"eyes": (1.28, 1.55), "iris": 0.80, "nose": 0.66, "mouth": 0.80, "lash": 1.0, "brow": 0.7},
    "man": {"eyes": (1.15, 1.30), "iris": 0.72, "nose": 0.80, "mouth": 0.90, "lash": 0.55, "brow": 1.25},
}


def smooth(d, inner, outer):
    t = np.clip((outer - d) / (outer - inner), 0, 1)
    return t * t * (3 - 2 * t)


def eye_balls(data, v):
    """Centre and half sizes of each eyeball."""
    out = []
    for name in ("helper-l-eye", "helper-r-eye"):
        ball = v[data.groups[name]]
        out.append(((ball.max(axis=0) + ball.min(axis=0)) / 2, (ball.max(axis=0) - ball.min(axis=0)) / 2))
    return out


def grow(v, centre, reach, factor):
    """The points near `centre` scaled about it, fading out at twice the reach."""
    d = np.linalg.norm((v - centre) / reach, axis=1)
    k = smooth(d, 1.0, 2.2)[:, None]
    return v + (v - centre) * (np.array(factor) - 1) * k


def lip_line(data, v):
    """How high the mouth opens: between the upper and lower teeth."""
    return (v[data.groups["helper-upper-teeth"]][:, 1].min() + v[data.groups["helper-lower-teeth"]][:, 1].max()) / 2


def face(data, v, style):
    """The head reshaped: eyes bigger, nose and mouth smaller."""
    s = STYLES[style]
    eyes = eye_balls(data, v)
    r = eyes[0][1][0]
    eye_y = eyes[0][0][1]
    mouth_y = lip_line(data, v)
    skin = v[data.groups["body"]]
    middle = skin[(np.abs(skin[:, 0]) < r * 0.3) & (skin[:, 1] < eye_y) & (skin[:, 1] > mouth_y + r * 0.4)]
    nose = middle[np.argmax(middle[:, 2])]
    lips = skin[(np.abs(skin[:, 0]) < r * 0.15) & (np.abs(skin[:, 1] - mouth_y) < r * 0.5)]
    lips = np.array([0.0, mouth_y, lips[:, 2].max()])
    v = grow(v, nose, r * 1.2, (s["nose"], s["nose"], s["nose"] * 0.5 + 0.5))
    v = grow(v, lips, r * 1.3, (s["mouth"], s["mouth"] * 0.8, 1.0))
    for centre, half in eyes:
        v = grow(v, centre, r * 1.35, (s["eyes"][0], s["eyes"][1], 1.0))
    return v


class Surface:
    """The front of the face: how far forward the skin is at (x, y)."""

    def __init__(self, verts, tris):
        t = verts[tris]
        self.t = t[t[:, :, 2].max(axis=1) > 0]

    def z(self, x, y):
        a, b, c = self.t[:, 0], self.t[:, 1], self.t[:, 2]
        area = (b[:, 0] - a[:, 0]) * (c[:, 1] - a[:, 1]) - (b[:, 1] - a[:, 1]) * (c[:, 0] - a[:, 0])
        area = np.where(np.abs(area) < 1e-12, np.nan, area)
        u = ((b[:, 0] - x) * (c[:, 1] - y) - (b[:, 1] - y) * (c[:, 0] - x)) / area
        w = ((c[:, 0] - x) * (a[:, 1] - y) - (c[:, 1] - y) * (a[:, 0] - x)) / area
        q = 1 - u - w
        inside = (u >= -1e-6) & (w >= -1e-6) & (q >= -1e-6)
        z = u * a[:, 2] + w * b[:, 2] + q * c[:, 2]
        return float(z[inside].max()) if inside.any() else None


def strip(points, widths, up=(0, 1, 0)):
    """A flat band along `points`, facing +Z."""
    points = np.array(points)
    v, tris = [], []
    for i, (p, w) in enumerate(zip(points, widths)):
        v += [p - np.array(up) * w / 2, p + np.array(up) * w / 2]
        if i:
            a = 2 * i - 2
            quad = [[a, a + 2, a + 3], [a, a + 3, a + 1]]
            tris += quad if points[i][0] >= points[i - 1][0] else [t[::-1] for t in quad]
    return np.array(v), np.array(tris)


def dome(centre, half, rx, ry, offset, lift, rings=5, around=28):
    """An ellipse lying on the front of an eyeball, `offset` from its middle."""
    def at(x, y):
        inside = max(0.0, 1 - ((x - centre[0]) / half[0]) ** 2 - ((y - centre[1]) / half[1]) ** 2)
        return np.array([x, y, centre[2] + half[2] * np.sqrt(inside) + lift])

    cx, cy = centre[0] + offset[0], centre[1] + offset[1]
    v = [at(cx, cy)]
    for k in range(1, rings + 1):
        v += [at(cx + rx * k / rings * np.cos(a), cy + ry * k / rings * np.sin(a))
              for a in np.linspace(0, 2 * np.pi, around, endpoint=False)]
    tris = [[0, 1 + i, 1 + (i + 1) % around] for i in range(around)]
    for k in range(1, rings):
        a, b = 1 + (k - 1) * around, 1 + k * around
        for i in range(around):
            j = (i + 1) % around
            tris += [[a + i, b + i, b + j], [a + i, b + j, a + j]]
    return np.array(v), np.array(tris)


def joined(pieces):
    v, tris, base = [], [], 0
    for pv, pt in pieces:
        v.append(pv)
        tris.append(pt + base)
        base += len(pv)
    return np.concatenate(v), np.concatenate(tris)


def eyes_on(data, v, style, surface):
    """Iris, pupil, highlights, the upper lash line, brows and the mouth: [(material, verts, tris)]."""
    s = STYLES[style]
    balls = eye_balls(data, v)
    parts = {name: [] for name in ("iris", "iris_low", "pupil", "glint", "lash", "brow", "lip")}
    for centre, half in balls:
        side = np.sign(centre[0])
        r = half[0]
        rx, ry = r * s["iris"] * 0.9, min(r * s["iris"] * 1.1, half[1] * 0.78)
        lift = r * 0.06
        parts["iris"].append(dome(centre, half, rx, ry, (0, 0), lift))
        parts["iris_low"].append(dome(centre, half, rx * 0.68, ry * 0.45, (0, -ry * 0.45), lift * 1.4))
        parts["pupil"].append(dome(centre, half, rx * 0.46, ry * 0.52, (0, ry * 0.08), lift * 1.7))
        parts["glint"].append(dome(centre, half, rx * 0.27, ry * 0.2, (-rx * 0.38, ry * 0.42), lift * 2.4))
        parts["glint"].append(dome(centre, half, rx * 0.12, ry * 0.09, (rx * 0.36, -ry * 0.36), lift * 2.4))
        # Upper lash: a thick arc along the top of the eye, flicking out at the outer end.
        path, widths = [], []
        for k, t in enumerate(np.linspace(-1.0, 1.15, 18)):
            x = centre[0] + side * t * half[0] * 1.02
            y = centre[1] + half[1] * (0.80 * (1 - min(abs(t), 1) ** 2.2) + 0.10) - (max(t - 1, 0) * half[1] * 0.3)
            z = surface.z(x, y + half[1] * 0.1)
            z = max(z if z is not None else 0, centre[2] + half[2] * 0.55) + r * 0.16
            path.append((x, y, z))
            widths.append(r * s["lash"] * (0.10 + 0.24 * np.clip((t + 1) / 1.9, 0, 1)) * (1 - max(t - 0.9, 0) * 3))
        parts["lash"].append(strip(path, np.maximum(widths, r * 0.02)))
        path, widths = [], []
        for t in np.linspace(-0.95, 1.1, 14):
            x = centre[0] + side * t * half[0]
            y = centre[1] + half[1] * 1.45 + half[1] * 0.2 * (1 - (t - 0.25) ** 2)
            z = surface.z(x, y)
            path.append((x, y, (z if z is not None else centre[2] + half[2]) + r * 0.12))
            widths.append(r * s["brow"] * 0.16 * (1 - 0.75 * max(t, 0) / 1.1))
        parts["brow"].append(strip(path, widths))
    mouth_y = lip_line(data, v)
    r = balls[0][1][0]
    path = []
    for t in np.linspace(-1, 1, 15):
        x, y = t * r * 0.95, mouth_y + r * 0.16 * (t * t - 0.4)
        z = max((surface.z(x, y + dy) or 0) for dy in (-r * 0.12, 0.0, r * 0.12))
        path.append((x, y, z + r * 0.05))
    parts["lip"].append(strip(path, [r * 0.09 * (1 - 0.7 * t * t) for t in np.linspace(-1, 1, 15)]))
    return [(name,) + joined(pieces) for name, pieces in parts.items()]


# ---------------------------------------------------------------- hair


class Skull:
    """The ellipsoid round the top of the head that the hair follows."""

    def __init__(self, head_verts, eye_y):
        top = head_verts[:, 1].max()
        upper = head_verts[head_verts[:, 1] > eye_y + (top - eye_y) * 0.25]
        low, high = upper.min(axis=0), upper.max(axis=0)
        self.c = np.array([0.0, eye_y + (top - eye_y) * 0.18, (low[2] + high[2]) / 2])
        self.r = np.array([max(-low[0], high[0]), top - self.c[1], (high[2] - low[2]) / 2])

    def at(self, el, az, out=1.0):
        """el from the crown (0) down, az round from the face (0); below the middle it hangs straight."""
        wide = np.sin(min(el, np.pi / 2))
        y = np.cos(el) if el <= np.pi / 2 else -(el - np.pi / 2)
        return self.c + self.r * out * np.array([wide * np.sin(az), y, wide * np.cos(az)])


def lock(skull, az, end, width, out=1.08, sweep=0.0, flick=0.0, steps=14):
    """One clump from the crown: a lens in section, tapering to a point."""
    path = []
    for t in np.linspace(0, 1, steps):
        el = 0.04 + (end - 0.04) * t
        turn = az + sweep * t * t
        p = skull.at(el, turn, out * (1 + flick * t ** 3))
        path.append(p)
    path = np.array(path)
    v, tris = [], []
    n = 8
    for i, p in enumerate(path):
        t = i / (steps - 1)
        along = path[min(i + 1, steps - 1)] - path[max(i - 1, 0)]
        along /= np.linalg.norm(along)
        away = (p - skull.c) / skull.r ** 2
        if p[1] < skull.c[1]:
            away[1] = 0
        away /= np.linalg.norm(away)
        side = np.cross(along, away)
        side /= np.linalg.norm(side)
        away = np.cross(side, along)
        w = width * skull.r[0] * (1 - t ** 2.4) * (0.55 + 0.45 * min(t * 4, 1))
        for a in np.linspace(0, 2 * np.pi, n, endpoint=False):
            v.append(p + side * np.cos(a) * w + away * np.sin(a) * w * 0.28)
    for i in range(steps - 1):
        for k in range(n):
            a, b = i * n + k, i * n + (k + 1) % n
            tris += [[a, b, b + n], [a, b + n, a + n]]
    v, tris = np.array(v), np.array(tris)
    a, b, c = (v[tris[:, k]] - path[(tris[:, k] // n)] for k in range(3))
    normal = np.cross(v[tris[:, 1]] - v[tris[:, 0]], v[tris[:, 2]] - v[tris[:, 0]])
    if np.einsum("ij,ij->i", normal, a + b + c).sum() < 0:
        tris = tris[:, ::-1]
    return v, tris


def cap(skull, back, out=1.035, rings=14, around=40):
    """The scalp under the locks, open over the face."""
    v, tris = [], []
    for i in range(rings + 1):
        for k in range(around):
            az = 2 * np.pi * k / around
            front = np.cos(az)
            low = np.pi * (back - (back - 0.25) * smooth(-front, -0.75, -0.3))  # high over the face, low behind
            low += np.pi * 0.05 * abs(np.sin(az * 11)) * (front < 0.5)  # a ragged edge
            v.append(skull.at(max(low * i / rings, 0.001), az, out))
    for i in range(rings):
        for k in range(around):
            a, b = i * around + k, i * around + (k + 1) % around
            tris += [[a, a + around, b + around], [a, b + around, b]]
    return np.array(v), np.array(tris)


def hair(data, v, style, head_verts):
    skull = Skull(head_verts, eye_balls(data, v)[0][0][1])
    rng = np.random.default_rng(7)
    pieces = [cap(skull, 0.62 if style == "woman" else 0.48, around=40 if style == "woman" else 88)]
    if style == "woman":
        for az, end in zip(np.linspace(-0.78, 0.78, 9), (1.5, 1.32, 1.24, 1.30, 1.18, 1.28, 1.22, 1.34, 1.5)):  # bangs
            pieces.append(lock(skull, az, end, 0.17, 1.12, sweep=0.12))
        for side in (-1, 1):
            for az, end, out in ((0.92, 2.75, 1.13), (1.15, 2.55, 1.10), (1.42, 2.35, 1.08), (1.7, 2.5, 1.11)):
                pieces.append(lock(skull, side * az, end, 0.23, out, flick=-0.05))
        for k, az in enumerate(np.linspace(1.8, 2 * np.pi - 1.8, 17)):
            pieces.append(lock(skull, az, 2.95 + 0.2 * rng.random(), 0.27, 1.07 + 0.035 * (k % 2), flick=-0.07))
    else:
        for az, end, sweep in zip(np.linspace(-0.85, 0.85, 8), (1.45, 1.15, 1.26, 1.05, 1.2, 1.02, 1.22, 1.4),
                                  (-0.2, 0.22, 0.2, 0.25, 0.22, 0.2, 0.18, 0.2)):
            pieces.append(lock(skull, az, end, 0.19, 1.14, sweep=sweep, flick=0.04))
        for side in (-1, 1):
            for az, end in ((0.78, 1.5), (1.05, 1.85), (1.3, 1.55), (1.55, 1.5), (1.85, 1.8)):
                pieces.append(lock(skull, side * az, end, 0.31, 1.09, sweep=side * 0.1, flick=0.08))
        for k, az in enumerate(np.linspace(1.9, 2 * np.pi - 1.9, 12)):
            pieces.append(lock(skull, az, 2.05 + 0.25 * rng.random(), 0.29, 1.08 + 0.04 * (k % 2), flick=0.12))
        for k, az in enumerate(np.linspace(0, 2 * np.pi, 11, endpoint=False)):  # tufts standing off the crown
            pieces.append(lock(skull, az + 0.3, 0.8 + 0.4 * rng.random(), 0.19, 1.09, sweep=0.5, flick=0.14 + 0.1 * (k % 2)))
    return ("hair_" + style,) + joined(pieces)
