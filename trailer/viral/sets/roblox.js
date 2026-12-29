// roblox.js: the game's own parts (exported by trailer/tools/export_models.luau) as three.js meshes.
// A part is { n name, s shape, z size, p position, r 3x3 rotation (row-major), c colour, t transparency, m material }.
// Static scenery is merged into a handful of meshes (one per material bucket); animated pieces
// (the catapult arm, hatch timelines) stay separate.
import { THREE } from '../lib/gl.js';
import { mergeGeometries } from 'three/addons/utils/BufferGeometryUtils.js';

// ---------------------------------------------------------------- unit shapes (size 1, centred)
function wedgeGeo() {
  // Roblox WedgePart: full bottom (-y) and back (+z) faces, the slope faces front (-z)
  const v = [
    [-0.5, -0.5, -0.5], [0.5, -0.5, -0.5], [0.5, -0.5, 0.5], [-0.5, -0.5, 0.5], // bottom
    [-0.5, 0.5, 0.5], [0.5, 0.5, 0.5], // top back edge
  ];
  const tri = [
    [0, 2, 1], [0, 3, 2], // bottom
    [3, 5, 2], [3, 4, 5], // back
    [0, 1, 5], [0, 5, 4], // slope
    [0, 4, 3], // left
    [1, 2, 5], // right
  ];
  const pos = [];
  for (const [a, b, c] of tri) pos.push(...v[a], ...v[b], ...v[c]);
  const g = new THREE.BufferGeometry();
  g.setAttribute('position', new THREE.Float32BufferAttribute(pos, 3));
  g.computeVertexNormals();
  return g;
}
function cornerWedgeGeo() {
  // Roblox CornerWedgePart: bottom square, apex above the (+x, -z) corner... approximated as a pyramid
  const v = [[-0.5, -0.5, -0.5], [0.5, -0.5, -0.5], [0.5, -0.5, 0.5], [-0.5, -0.5, 0.5], [0.5, 0.5, -0.5]];
  const tri = [[0, 2, 1], [0, 3, 2], [0, 1, 4], [1, 2, 4], [2, 3, 4], [3, 0, 4]];
  const pos = [];
  for (const [a, b, c] of tri) pos.push(...v[a], ...v[b], ...v[c]);
  const g = new THREE.BufferGeometry();
  g.setAttribute('position', new THREE.Float32BufferAttribute(pos, 3));
  g.computeVertexNormals();
  return g;
}
const UNIT = {};
export function unit(shape, detail = 1) {
  const key = `${shape}|${detail}`;
  if (UNIT[key]) return UNIT[key];
  let g;
  if (shape === 'ball' || shape === 'ellipsoid') g = new THREE.SphereGeometry(0.5, Math.round(18 * detail), Math.round(12 * detail));
  else if (shape === 'cylinder') { g = new THREE.CylinderGeometry(0.5, 0.5, 1, Math.round(18 * detail), 1); g.rotateZ(-Math.PI / 2); }
  else if (shape === 'wedge') g = wedgeGeo();
  else if (shape === 'cornerwedge') g = cornerWedgeGeo();
  else g = new THREE.BoxGeometry(1, 1, 1);
  g = g.index ? g.toNonIndexed() : g;
  g.deleteAttribute('uv');
  UNIT[key] = g;
  return g;
}

// the size a Roblox shape really draws at
export function drawSize(shape, [x, y, z]) {
  if (shape === 'ball') { const d = Math.min(x, y, z); return [d, d, d]; }
  if (shape === 'cylinder') { const d = Math.min(y, z); return [x, d, d]; }
  return [x, y, z];
}

export function partMatrix(p, size = p.z, out = new THREE.Matrix4()) {
  const r = p.r;
  const [sx, sy, sz] = drawSize(p.s, size);
  out.set(
    r[0] * sx, r[1] * sy, r[2] * sz, p.p[0],
    r[3] * sx, r[4] * sy, r[5] * sz, p.p[1],
    r[6] * sx, r[7] * sy, r[8] * sz, p.p[2],
    0, 0, 0, 1,
  );
  return out;
}

// ---------------------------------------------------------------- materials
const GLOWING = new Set(['Neon']);
const SHINY = new Set(['Metal', 'Foil', 'DiamondPlate', 'CorrodedMetal']);
const GLASSY = new Set(['Glass', 'Ice', 'ForceField']);
export function bucketOf(p) {
  if (GLOWING.has(p.m)) return 'neon';
  if (p.t > 0.02 || GLASSY.has(p.m)) return `glass:${Math.round(Math.max(p.t, 0.2) * 10) / 10}`;
  if (SHINY.has(p.m)) return 'metal';
  return 'solid';
}
export function materialFor(bucket) {
  if (bucket === 'neon') return new THREE.MeshBasicMaterial({ vertexColors: true, toneMapped: false });
  if (bucket === 'metal') return new THREE.MeshStandardMaterial({ vertexColors: true, roughness: 0.35, metalness: 0.55 });
  if (bucket.startsWith('glass')) {
    const t = Number(bucket.split(':')[1]);
    return new THREE.MeshStandardMaterial({ vertexColors: true, roughness: 0.15, metalness: 0, transparent: true, opacity: 1 - t, depthWrite: false });
  }
  return new THREE.MeshStandardMaterial({ vertexColors: true, roughness: 0.82, metalness: 0 });
}

// deterministic per-part brightness jitter so flat Roblox colours read as separate pieces
function jitter(i) { const x = Math.sin(i * 127.1 + 311.7) * 43758.5453; return (x - Math.floor(x)) - 0.5; }

const NEON_BOOST = 1.6;
function coloured(geo, hex, i, bucket) {
  const g = geo.clone();
  const c = new THREE.Color(hex);
  const k = bucket === 'neon' ? NEON_BOOST : 1 + jitter(i) * 0.06;
  const n = g.attributes.position.count;
  const col = new Float32Array(n * 3);
  for (let v = 0; v < n; v++) { col[v * 3] = c.r * k; col[v * 3 + 1] = c.g * k; col[v * 3 + 2] = c.b * k; }
  g.setAttribute('color', new THREE.BufferAttribute(col, 3));
  return g;
}

// Merge parts into one mesh per material bucket. opts.filter(p) keeps a part; opts.base is a Matrix4
// applied before each part's own (to place parts relative to a pivot).
export function merged(parts, { filter = null, base = null, detail = 1, shadows = true } = {}) {
  const group = new THREE.Group();
  const buckets = new Map();
  const m = new THREE.Matrix4();
  parts.forEach((p, i) => {
    if (filter && !filter(p)) return;
    const g = coloured(unit(p.s, detail), p.c, i, bucketOf(p));
    partMatrix(p, p.z, m);
    if (base) m.premultiply(base);
    g.applyMatrix4(m);
    const b = bucketOf(p);
    if (!buckets.has(b)) buckets.set(b, []);
    buckets.get(b).push(g);
  });
  for (const [b, geos] of buckets) {
    const mesh = new THREE.Mesh(mergeGeometries(geos, false), materialFor(b));
    mesh.castShadow = shadows && b !== 'neon' && !b.startsWith('glass');
    mesh.receiveShadow = shadows && !b.startsWith('glass') && b !== 'neon';
    mesh.name = b;
    if (b.startsWith('glass')) mesh.renderOrder = 2;
    group.add(mesh);
  }
  return group;
}

export function cframe(cf) {
  const r = cf.r, p = cf.p;
  return new THREE.Matrix4().set(r[0], r[1], r[2], p[0], r[3], r[4], r[5], p[1], r[6], r[7], r[8], p[2], 0, 0, 0, 1);
}

// The player's island with its catapult; returns { group, arm, setArm(angle), slot }.
export function island(world) {
  const group = new THREE.Group();
  group.add(merged(world.parts, { filter: (p) => p.g !== 'arm' }));
  const cat = world.catapult;
  const pivotRest = cframe(cat.pivot);
  const inv = pivotRest.clone().invert();
  const arm = new THREE.Group();
  arm.add(merged(world.parts, { filter: (p) => p.g === 'arm', base: inv }));
  arm.matrixAutoUpdate = false;
  group.add(arm);
  const rot = new THREE.Matrix4();
  // angle in the game's units: arm = pivotRest * Rx(angle - rest)
  const setArm = (angle) => {
    rot.makeRotationX(angle - cat.rest);
    arm.matrix.copy(pivotRest).multiply(rot);
    arm.matrixWorldNeedsUpdate = true;
  };
  setArm(cat.rest);
  // the egg slot rides on the arm: its position for an arm angle
  const slotLocal = new THREE.Vector3(...cat.slot).applyMatrix4(inv);
  const slotAt = (angle) => { setArm(angle); return slotLocal.clone().applyMatrix4(arm.matrix); };
  return { group, arm, setArm, slotAt, rest: cat.rest, fire: cat.fire };
}

// A single model (egg, animal) centred on its pivot: returns a Group you can place and spin.
export function model(entry, { shadows = true } = {}) {
  const inv = cframe(entry.pivot).invert();
  const g = new THREE.Group();
  g.add(merged(entry.parts, { base: inv, shadows }));
  return g;
}

// A recorded hatch (hatch_*.json): meshes per part, posed from the timeline at any time s (seconds
// into the game's own animation). Linear interpolation between the 30 fps samples.
export function hatchTimeline(data, { skip = () => false } = {}) {
  const group = new THREE.Group();
  const meshes = data.parts.map((p) => {
    if (skip(p)) return null;
    const neon = p.m === 'Neon';
    const glow = p.n === 'Beam' || p.n === 'Flash';
    const mat = glow ? new THREE.MeshBasicMaterial({ color: 0xffffff, transparent: true, toneMapped: false, blending: THREE.AdditiveBlending, depthWrite: false })
      : neon ? new THREE.MeshBasicMaterial({ color: 0xffffff, transparent: true, toneMapped: false })
      : new THREE.MeshStandardMaterial({ color: 0xffffff, roughness: p.m === 'Glass' || p.m === 'Ice' ? 0.15 : 0.7, transparent: true });
    const mesh = new THREE.Mesh(unit(p.s, 1.3), mat);
    mesh.matrixAutoUpdate = false;
    mesh.castShadow = !neon;
    mesh.userData.part = p;
    group.add(mesh);
    return mesh;
  });
  // index rows per frame by part id
  const frames = data.frames.map((rows) => { const m = new Map(); for (const r of rows) m.set(r[0], r); return m; });
  const A = new THREE.Matrix4(), B = new THREE.Matrix4();
  const ca = new THREE.Color(), cb = new THREE.Color();
  const pose = (row, out) => {
    const p = { s: data.parts[row[0]].s, z: [row[13], row[14], row[15]], p: [row[1], row[2], row[3]], r: row.slice(4, 13) };
    return partMatrix(p, p.z, out);
  };
  function at(s) {
    const f = Math.max(0, Math.min(frames.length - 1, s * data.fps));
    const i = Math.floor(f), j = Math.min(frames.length - 1, i + 1), k = f - i;
    meshes.forEach((mesh, id) => {
      if (!mesh) return;
      const ra = frames[i].get(id), rb = frames[j].get(id);
      const row = ra || rb;
      if (!row) { mesh.visible = false; return; }
      mesh.visible = true;
      pose(row, A);
      if (ra && rb && k > 0) {
        pose(rb, B);
        for (let e = 0; e < 16; e++) A.elements[e] += (B.elements[e] - A.elements[e]) * k;
      }
      mesh.matrix.copy(A);
      ca.set(row[16]);
      if (ra && rb) { cb.set(rb[16]); ca.lerp(cb, k); }
      if (mesh.material.isMeshBasicMaterial) ca.multiplyScalar(NEON_BOOST);
      mesh.material.color.copy(ca);
      const tr = ra && rb ? ra[17] + (rb[17] - ra[17]) * k : row[17];
      const glow = mesh.material.blending === THREE.AdditiveBlending;
      mesh.material.opacity = (1 - tr) * (glow ? 0.34 : 1);
      if (!glow) mesh.material.depthWrite = tr < 0.05;
    });
  }
  return { group, at, burstAt: data.burstAt, total: data.total, tags: data.tags };
}

// The egg-shell cup an animal stands in (Bowl + Tooth parts of a recorded hatch at game time s),
// merged and centred on the bowl: for animals floating on the water. recolor(name, hex) -> hex
export function cupFrom(data, s, recolor = null) {
  const f = Math.min(data.frames.length - 1, Math.round(s * data.fps));
  const rows = data.frames[f].filter((r) => ['Bowl', 'Tooth'].includes(data.parts[r[0]].n));
  const bowl = rows.find((r) => data.parts[r[0]].n === 'Bowl');
  const parts = rows.map((r) => ({ n: data.parts[r[0]].n, s: data.parts[r[0]].s, m: data.parts[r[0]].m, z: [r[13], r[14], r[15]],
    p: [r[1] - bowl[1], r[2] - bowl[2], r[3] - bowl[3]], r: r.slice(4, 13), c: recolor ? recolor(data.parts[r[0]].n, r[16]) : r[16], t: r[17] }));
  return merged(parts);
}

// Where an animal stands at game time s in a recorded hatch: the Body part's position
export function partPos(data, name, s) {
  const f = Math.min(data.frames.length - 1, Math.round(s * data.fps));
  const r = data.frames[f].find((row) => data.parts[row[0]].n === name);
  return r ? [r[1], r[2], r[3]] : null;
}
