#!/usr/bin/env python3
"""Grobe 3D-Vorschau der exportierten Modelle (Kontaktbogen als PNG).
Aufruf: python3 tests/tools/render_models.py <eingabe.json> <ausgabe.png> [spalten]"""
import json, math, sys
import numpy as np
import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
from mpl_toolkits.mplot3d.art3d import Poly3DCollection

def unit_mesh(shape):
    if shape in ("ellipsoid", "ball"):
        u, v = np.mgrid[0:2*np.pi:14j, 0:np.pi:8j]
        pts = np.stack([np.cos(u)*np.sin(v), np.cos(v), np.sin(u)*np.sin(v)], -1) * 0.5
        quads = []
        for i in range(pts.shape[0]-1):
            for j in range(pts.shape[1]-1):
                quads.append([pts[i,j], pts[i+1,j], pts[i+1,j+1], pts[i,j+1]])
        return quads
    if shape == "cylinder":  # Achse X
        quads = []
        n = 12
        for i in range(n):
            a0, a1 = 2*np.pi*i/n, 2*np.pi*(i+1)/n
            p = lambda x, a: np.array([x, 0.5*np.cos(a), 0.5*np.sin(a)])
            quads.append([p(-.5,a0), p(.5,a0), p(.5,a1), p(-.5,a1)])
            quads.append([np.array([.5,0,0]), p(.5,a0), p(.5,a1), np.array([.5,0,0])])
            quads.append([np.array([-.5,0,0]), p(-.5,a0), p(-.5,a1), np.array([-.5,0,0])])
        return quads
    c = np.array([[x, y, z] for x in (-.5, .5) for y in (-.5, .5) for z in (-.5, .5)])
    if shape == "wedge":  # Roblox-Keil: Schräge von oben hinten (+Z) nach unten vorne (-Z)
        b = [np.array(v) for v in ([-.5,-.5,-.5],[.5,-.5,-.5],[.5,-.5,.5],[-.5,-.5,.5],[-.5,.5,.5],[.5,.5,.5])]
        return [[b[0],b[1],b[2],b[3]], [b[3],b[2],b[5],b[4]], [b[0],b[1],b[5],b[4]], [b[0],b[3],b[4],b[4]], [b[1],b[2],b[5],b[5]]]
    faces = [(0,1,3,2),(4,5,7,6),(0,1,5,4),(2,3,7,6),(0,2,6,4),(1,3,7,5)]
    return [[c[i] for i in f] for f in faces]

MESHES = {}
def mesh(shape):
    if shape not in MESHES:
        MESHES[shape] = unit_mesh(shape)
    return MESHES[shape]

def main():
    data = json.load(open(sys.argv[1]))
    out = sys.argv[2]
    cols = int(sys.argv[3]) if len(sys.argv) > 3 else 4
    rows = math.ceil(len(data) / cols)
    fig = plt.figure(figsize=(cols*3.2, rows*3.2))
    for idx, m in enumerate(data):
        ax = fig.add_subplot(rows, cols, idx+1, projection="3d")
        allpts = []
        for p in m["parts"]:
            size = np.array(p["size"])
            R = np.array(p["r"]).reshape(3, 3)
            pos = np.array(p["p"])
            polys = []
            for q in mesh(p["s"]):
                pts = [R @ (np.array(v) * size) + pos for v in q]
                # Roblox: Y oben -> matplotlib: Z oben; Blick von vorne (-Z) => x, -z, y
                polys.append([[v[0], -v[2], v[1]] for v in pts])
                allpts.extend(pts)
            col = Poly3DCollection(polys, facecolor=p["c"], edgecolor="none", alpha=max(0.15, 1-p["t"]))
            ax.add_collection3d(col)
        if allpts:
            a = np.array(allpts)
            mn, mx = a.min(0), a.max(0)
            c = (mn + mx) / 2
            r = max(mx - mn) / 2 + 0.2
            ax.set_xlim(c[0]-r, c[0]+r); ax.set_ylim(-c[2]-r, -c[2]+r); ax.set_zlim(c[1]-r, c[1]+r)
        ax.set_box_aspect((1, 1, 1))
        ax.view_init(elev=18, azim=-60)
        ax.set_axis_off()
        ax.set_title(m["id"], fontsize=8)
    plt.tight_layout()
    plt.savefig(out, dpi=80)
    print("gespeichert:", out)

if __name__ == "__main__":
    main()
