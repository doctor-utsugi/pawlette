"""What makes a MakeHuman figure read as a furry: a muzzle in place of the nose and mouth, the
human ears pressed flat (the animal's come from figures/parts), and a two-tone coat, lighter
down the front. Used by make_figures.py for the furry figures.
"""
import numpy as np

from anime import eye_balls, grow, smooth

# muzzle length and width in head widths, how much it narrows to the tip; coat and front colours
# (linear, as glTF wants them); the ears and tail the figure wears unless changed.
SPECIES = {
    "wolf": {"muzzle": (0.46, 0.40, 0.4), "coat": (0.16, 0.17, 0.19), "front": (0.62, 0.6, 0.57), "ears": "ears_wolf", "tail": "tail_wolf"},
    "fox": {"muzzle": (0.46, 0.36, 0.5), "coat": (0.62, 0.16, 0.03), "front": (0.86, 0.83, 0.78), "ears": "ears_fox", "tail": "tail_fox"},
    "cat": {"muzzle": (0.2, 0.34, 0.2), "coat": (0.36, 0.3, 0.26), "front": (0.78, 0.72, 0.64), "ears": "ears_cat", "tail": "tail_cat"},
    "dog": {"muzzle": (0.38, 0.40, 0.25), "coat": (0.45, 0.25, 0.1), "front": (0.82, 0.72, 0.56), "ears": "ears_dog", "tail": "tail_wolf"},
    "rabbit": {"muzzle": (0.18, 0.32, 0.15), "coat": (0.55, 0.53, 0.5), "front": (0.88, 0.87, 0.85), "ears": "ears_rabbit", "tail": "tail_rabbit"},
    "bear": {"muzzle": (0.28, 0.42, 0.2), "coat": (0.12, 0.065, 0.035), "front": (0.36, 0.24, 0.14), "ears": "ears_bear", "tail": "tail_bear"},
}
NOSE = (0.012, 0.01, 0.01)


def head_of(data, v, weight, index):
    """The body's vertices that follow the head, and the head's box."""
    body = np.zeros(len(v), bool)
    body[data.groups["body"]] = True
    head = body & (weight[:, index["Head"]] > 0.5)
    return head, v[head].min(axis=0), v[head].max(axis=0)


def taubin(v, tris, move, rounds):
    edges = np.concatenate([tris[:, [0, 1]], tris[:, [1, 2]], tris[:, [2, 0]]])
    edges = np.concatenate([edges, edges[:, ::-1]])
    count = np.maximum(np.bincount(edges[:, 0], minlength=len(v)), 1)[:, None]
    out = v.copy()
    for k in range(rounds * 2):
        total = np.zeros_like(out)
        np.add.at(total, edges[:, 0], out[edges[:, 1]])
        step = (0.6 if k % 2 == 0 else -0.62) * (total / count - out)
        out += step * move[:, None]
    return out


def body_tris(data):
    return np.array([t for f in data.faces["body"] for t in ([f[0], f[1], f[2]], [f[0], f[2], f[3]])[: len(f) - 2]])


def muzzle(data, v, weight, index, species):
    """The face drawn out into a muzzle, the nose and lips smoothed away, the ears pressed flat.
    Returns the new vertices and how much of the muzzle each vertex is (0 to 1)."""
    length, width, taper = SPECIES[species]["muzzle"]
    head, lo, hi = head_of(data, v, weight, index)
    size = hi - lo
    (left, l_half), (right, r_half) = eye_balls(data, v)
    eye_y = (left[1] + right[1]) / 2
    eye_r = (l_half[1] + r_half[1]) / 2
    chin = v[head & (np.abs(v[:, 0]) < size[0] * 0.08) & (v[:, 2] > left[2] - size[2] * 0.2), 1].min()
    top, bottom = eye_y - eye_r * 1.3, chin - size[1] * 0.02
    cy, ry, rx = (top + bottom) / 2, (top - bottom) / 2, width * size[0]
    front = v[head & (np.abs(v[:, 0]) < size[0] * 0.08), 2].max()
    # Up the middle the muzzle rises between the eyes, as an animal's nose bridge does.
    bridge = (eye_y + eye_r * 0.8 - top) * np.clip(1 - (v[:, 0] / (rx * 0.4)) ** 2, 0, 1)
    up = np.where(v[:, 1] > cy, ry + bridge, ry)
    d = np.sqrt((v[:, 0] / rx) ** 2 + ((v[:, 1] - cy) / up) ** 2)
    facing = np.clip((v[:, 2] - (front - size[2] * 0.45)) / (size[2] * 0.25), 0, 1)
    share = smooth(d, 0.35, 1.0) * facing * head
    out = v.copy()
    out[:, 2] += length * size[0] * share
    shrink = 1 - taper * share
    out[:, 0] *= shrink
    out[:, 1] = cy + (out[:, 1] - cy) * (1 - taper * 0.6 * share)
    tris = body_tris(data)
    out = taubin(out, tris, np.clip(share * 1.4, 0, 1), 160)
    # The rest of the face evened out too (brows, cheekbones), the eyes and their lids kept.
    from_eye = np.minimum(np.linalg.norm(v - left, axis=1), np.linalg.norm(v - right, axis=1)) / eye_r
    face = head & (facing > 0) & (v[:, 1] > bottom)
    out = taubin(out, tris, face * smooth(-from_eye, -2.1, -1.4), 120)
    for centre in (left, right):  # an animal's bigger eyes
        out = grow(out, centre, eye_r * 1.4, 1.22)
    # The human ears, pressed against the skull.
    side = head & (np.abs(v[:, 0]) > size[0] * 0.36) & (np.abs(v[:, 1] - eye_y) < size[1] * 0.28) \
        & (v[:, 2] < left[2] - size[2] * 0.15)
    out[side, 0] = np.sign(out[side, 0]) * np.minimum(np.abs(out[side, 0]), size[0] * 0.36)
    near = head & (np.abs(v[:, 0]) > size[0] * 0.33) & (np.abs(v[:, 1] - eye_y) < size[1] * 0.35)
    out = taubin(out, tris, near.astype(float), 30)
    return out, share


def coat(data, v, weight, index, share, tris, source):
    """Which of the skin's triangles are the lighter front (chest, belly, throat, the muzzle's
    underside) and which the dark nose at the muzzle's tip: (front, nose) masks."""
    n = np.zeros_like(v)
    face = np.cross(v[tris[:, 1]] - v[tris[:, 0]], v[tris[:, 2]] - v[tris[:, 0]])
    for k in range(3):
        np.add.at(n, tris[:, k], face)
    n /= np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-12)
    bone = np.argmax(weight[source], axis=1)
    trunk = np.isin(bone, [index[b] for b in ("Hips", "Spine", "Spine1", "Spine2", "Neck")])
    hips_y = v[np.isin(bone, [index["LeftUpLeg"], index["RightUpLeg"]]), 1].max()
    width = np.abs(v[trunk, 0]).max()
    light = trunk & (n[:, 2] > 0.35) & (np.abs(v[:, 0]) < width * 0.45) & (v[:, 1] > hips_y - width * 0.1)
    s = share[source]
    tip = v[s > 0.5, 2].max() if (s > 0.5).any() else v[:, 2].max()
    mid_y = v[s > 0.5, 1].mean() if (s > 0.5).any() else 0
    light |= (s > 0.06) & (v[:, 1] < mid_y)  # the muzzle's underside, out over the cheeks
    nose = (s > 0.6) & (v[:, 2] > tip - (tip - v[s > 0.6, 2].min()) * 0.18) & (v[:, 1] > mid_y)
    return light[tris].sum(axis=1) >= 2, nose[tris].all(axis=1)
