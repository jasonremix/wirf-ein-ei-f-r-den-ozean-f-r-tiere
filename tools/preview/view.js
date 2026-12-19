// Vorschau-Renderer für exportierte Roblox-Teile (tools/preview/export.luau).
// ?data=<url>&mode=sheet|scene&view=<name>&w=&h=  (Kamera für scene: view=island|throw|aerial|hub|side
// oder cam=x,y,z&at=x,y,z). Setzt window.__done = true, wenn das Bild fertig ist.
// Die Darstellung ist eine Annäherung an Roblox (gleiche Formen, Farben und Lichtrichtung), kein Ersatz.
import * as THREE from 'three';
import { mergeGeometries } from 'three/addons/utils/BufferGeometryUtils.js';
import { RoomEnvironment } from 'three/addons/environments/RoomEnvironment.js';

const Q = new URLSearchParams(location.search);
const W = Number(Q.get('w') || 1280), H = Number(Q.get('h') || 720);

// ------------------------------------------------------------------ Formen (Größe 1, zentriert)
function fromTris(v, tri) {
  const pos = [];
  for (const [a, b, c] of tri) pos.push(...v[a], ...v[b], ...v[c]);
  const g = new THREE.BufferGeometry();
  g.setAttribute('position', new THREE.Float32BufferAttribute(pos, 3));
  g.computeVertexNormals();
  return g;
}
const wedgeGeo = () => fromTris(
  [[-0.5, -0.5, -0.5], [0.5, -0.5, -0.5], [0.5, -0.5, 0.5], [-0.5, -0.5, 0.5], [-0.5, 0.5, 0.5], [0.5, 0.5, 0.5]],
  [[0, 2, 1], [0, 3, 2], [3, 5, 2], [3, 4, 5], [0, 1, 5], [0, 5, 4], [0, 4, 3], [1, 2, 5]]);
// Roblox-CornerWedge: Spitze über der Ecke (+x, +y, -z)
const cornerGeo = () => fromTris(
  [[-0.5, -0.5, -0.5], [0.5, -0.5, -0.5], [0.5, -0.5, 0.5], [-0.5, -0.5, 0.5], [0.5, 0.5, -0.5]],
  [[0, 2, 1], [0, 3, 2], [0, 1, 4], [1, 2, 4], [2, 3, 4], [3, 0, 4]]);
const UNIT = {};
function unit(shape) {
  if (UNIT[shape]) return UNIT[shape];
  let g;
  if (shape === 'ball' || shape === 'ellipsoid') g = new THREE.SphereGeometry(0.5, 20, 14);
  else if (shape === 'cylinder') { g = new THREE.CylinderGeometry(0.5, 0.5, 1, 22, 1); g.rotateZ(-Math.PI / 2); }
  else if (shape === 'wedge') g = wedgeGeo();
  else if (shape === 'cornerwedge') g = cornerGeo();
  else g = new THREE.BoxGeometry(1, 1, 1);
  g = g.index ? g.toNonIndexed() : g;
  g.deleteAttribute('uv');
  if (!g.attributes.normal) g.computeVertexNormals();
  UNIT[shape] = g;
  return g;
}
function drawSize(shape, [x, y, z]) {
  if (shape === 'ball') { const d = Math.min(x, y, z); return [d, d, d]; }
  if (shape === 'cylinder') { const d = Math.min(y, z); return [x, d, d]; }
  return [x, y, z];
}
function matrixOf(p, out = new THREE.Matrix4()) {
  const r = p.r, [sx, sy, sz] = drawSize(p.s, p.z);
  return out.set(r[0] * sx, r[1] * sy, r[2] * sz, p.p[0], r[3] * sx, r[4] * sy, r[5] * sz, p.p[1],
    r[6] * sx, r[7] * sy, r[8] * sz, p.p[2], 0, 0, 0, 1);
}
const cfMatrix = (c) => new THREE.Matrix4().set(c.r[0], c.r[1], c.r[2], c.p[0], c.r[3], c.r[4], c.r[5], c.p[1], c.r[6], c.r[7], c.r[8], c.p[2], 0, 0, 0, 1);

// ------------------------------------------------------------------ Materialgruppen
const SHINY = new Set(['Metal', 'Foil', 'DiamondPlate', 'CorrodedMetal']);
const GLASSY = new Set(['Glass', 'Ice', 'ForceField']);
function bucketOf(p) {
  if (p.m === 'Neon') return p.t > 0.02 ? `neon:${Math.round(p.t * 10) / 10}` : 'neon';
  if (p.t > 0.02 || GLASSY.has(p.m)) return `glass:${Math.round(Math.max(p.t, p.m === 'ForceField' ? 0.5 : 0.15) * 10) / 10}`;
  if (SHINY.has(p.m)) return 'metal';
  if (p.m === 'SmoothPlastic' || p.m === 'Plastic') return 'plastic';
  return 'rough';
}
function materialFor(b) {
  if (b.startsWith('neon')) {
    const t = b.includes(':') ? Number(b.split(':')[1]) : 0;
    return new THREE.MeshBasicMaterial({ vertexColors: true, toneMapped: false, transparent: t > 0, opacity: 1 - t, depthWrite: t === 0 });
  }
  if (b === 'metal') return new THREE.MeshStandardMaterial({ vertexColors: true, roughness: 0.3, metalness: 0.6 });
  if (b.startsWith('glass')) {
    const t = Number(b.split(':')[1]);
    return new THREE.MeshStandardMaterial({ vertexColors: true, roughness: 0.1, transparent: true, opacity: 1 - t, depthWrite: false });
  }
  if (b === 'plastic') return new THREE.MeshStandardMaterial({ vertexColors: true, roughness: 0.55, metalness: 0 });
  return new THREE.MeshStandardMaterial({ vertexColors: true, roughness: 0.9, metalness: 0 });
}
function merged(parts, base = null) {
  const group = new THREE.Group();
  const buckets = new Map();
  const m = new THREE.Matrix4();
  for (const p of parts) {
    const g = unit(p.s).clone();
    const c = new THREE.Color(p.c);
    const k = p.m === 'Neon' ? 1.5 : 1;
    const n = g.attributes.position.count, col = new Float32Array(n * 3);
    for (let v = 0; v < n; v++) { col[v * 3] = c.r * k; col[v * 3 + 1] = c.g * k; col[v * 3 + 2] = c.b * k; }
    g.setAttribute('color', new THREE.BufferAttribute(col, 3));
    matrixOf(p, m);
    if (base) m.premultiply(base);
    g.applyMatrix4(m);
    const b = bucketOf(p);
    if (!buckets.has(b)) buckets.set(b, []);
    buckets.get(b).push(g);
  }
  for (const [b, geos] of buckets) {
    const mesh = new THREE.Mesh(mergeGeometries(geos, false), materialFor(b));
    const solid = !b.startsWith('glass') && !b.startsWith('neon');
    mesh.castShadow = solid; mesh.receiveShadow = solid;
    if (!solid) mesh.renderOrder = 2;
    group.add(mesh);
  }
  return group;
}

// ------------------------------------------------------------------ Umgebung
function skyDome(top, bottom) {
  const g = new THREE.SphereGeometry(7000, 32, 16);
  const mat = new THREE.ShaderMaterial({
    side: THREE.BackSide, depthWrite: false, fog: false,
    uniforms: { top: { value: new THREE.Color(top) }, bottom: { value: new THREE.Color(bottom) } },
    vertexShader: 'varying vec3 vP; void main(){ vP = normalize(position); gl_Position = projectionMatrix*modelViewMatrix*vec4(position,1.0); }',
    fragmentShader: 'uniform vec3 top; uniform vec3 bottom; varying vec3 vP; void main(){ float k = smoothstep(-0.05, 0.6, vP.y); gl_FragColor = vec4(mix(bottom, top, k), 1.0); }',
  });
  return new THREE.Mesh(g, mat);
}

function sunDirection(clock) {
  // Roblox: Sonne geht im Osten (+X) auf ... wir brauchen nur eine plausible Richtung
  const a = ((clock - 6) / 12) * Math.PI;
  const y = Math.max(0.15, Math.sin(a));
  return new THREE.Vector3(Math.cos(a) * 0.8, y, -0.45).normalize();
}

const renderer = new THREE.WebGLRenderer({ antialias: true, preserveDrawingBuffer: true });
renderer.setPixelRatio(1);
renderer.setSize(W, H);
renderer.outputColorSpace = THREE.SRGBColorSpace;
renderer.toneMapping = THREE.ACESFilmicToneMapping;
renderer.toneMappingExposure = 1.05;
renderer.shadowMap.enabled = true;
renderer.shadowMap.type = THREE.PCFSoftShadowMap;
document.body.appendChild(renderer.domElement);
const envTex = new THREE.PMREMGenerator(renderer).fromScene(new RoomEnvironment(), 0.04).texture;

function label(text, scale = 1) {
  const cv = document.createElement('canvas');
  cv.width = 512; cv.height = 128;
  const ctx = cv.getContext('2d');
  ctx.font = '64px Fredoka, sans-serif';
  ctx.textAlign = 'center'; ctx.textBaseline = 'middle';
  ctx.lineWidth = 10; ctx.strokeStyle = 'rgba(0,0,0,0.6)';
  ctx.strokeText(text, 256, 64);
  ctx.fillStyle = '#fff8dc';
  ctx.fillText(text, 256, 64);
  const tex = new THREE.CanvasTexture(cv);
  tex.colorSpace = THREE.SRGBColorSpace;
  const s = new THREE.Sprite(new THREE.SpriteMaterial({ map: tex, depthWrite: false, sizeAttenuation: false }));
  s.scale.set(0.16 * scale, 0.04 * scale, 1);
  return s;
}

// ------------------------------------------------------------------ Terrain
const TERRAIN_DEFAULT = {
  Sand: '#E6D29C', Grass: '#6CC24A', LeafyGrass: '#3E8F3A', Rock: '#8A8A88', Slate: '#6E6F73', Ground: '#8A6B45',
  Mud: '#5C4430', Snow: '#F4F8FF', Glacier: '#A9D6F2', Ice: '#BFE4F7', Basalt: '#3A3434', CrackedLava: '#5A2A1A',
  Salt: '#E8E8EA', Limestone: '#D8D0B8', Sandstone: '#C79A6A', Asphalt: '#555', Pavement: '#999', Cobblestone: '#888',
};
function terrainGroup(ops, colors, water) {
  const g = new THREE.Group();
  const solid = [];
  for (const op of ops) {
    if (op.m === 'Air') continue;
    const shape = op.k === 'ball' ? 'ball' : op.k === 'cylinder' ? 'cylinder' : op.k === 'wedge' ? 'wedge' : 'block';
    const p = { s: shape, z: op.z, p: op.p, r: op.r, c: (colors && colors[op.m]) || TERRAIN_DEFAULT[op.m] || '#888888', t: 0, m: op.m };
    if (shape === 'cylinder') {
      // FillCylinder: Achse entlang Y der CFrame (Höhe = z[1]? ) – export liefert Größe (Radius*2, Höhe, Radius*2)
      p.s = 'cylinder'; p.z = [op.z[1], op.z[0], op.z[2]];
      const rz = new THREE.Matrix4().makeRotationZ(Math.PI / 2);
      const m = cfMatrix(op).multiply(rz);
      const e = m.elements;
      p.r = [e[0], e[4], e[8], e[1], e[5], e[9], e[2], e[6], e[10]];
    }
    if (op.m === 'Water') {
      const top = op.p[1] + op.z[1] / 2;
      const geo = new THREE.PlaneGeometry(op.z[0], op.z[2], 1, 1);
      geo.rotateX(-Math.PI / 2);
      const mesh = new THREE.Mesh(geo, new THREE.MeshStandardMaterial({
        color: new THREE.Color(water.color), roughness: 0.08, metalness: 0.1, transparent: true,
        opacity: 1 - water.transparency * 0.55, envMap: envTex, envMapIntensity: 0.9, depthWrite: false,
      }));
      mesh.position.set(op.p[0], top - 0.05, op.p[2]);
      mesh.receiveShadow = true;
      mesh.renderOrder = 3;
      g.add(mesh);
    } else solid.push(p);
  }
  if (solid.length) g.add(merged(solid));
  return g;
}

// ------------------------------------------------------------------ Modi
async function load() {
  const res = await fetch(Q.get('data'));
  return res.json();
}

function lookAt(cam, from, to) {
  cam.position.set(...from);
  cam.lookAt(new THREE.Vector3(...to));
}

function boundsOf(parts) {
  const box = new THREE.Box3();
  const m = new THREE.Matrix4();
  for (const p of parts) {
    const b = new THREE.Box3(new THREE.Vector3(-0.5, -0.5, -0.5), new THREE.Vector3(0.5, 0.5, 0.5));
    b.applyMatrix4(matrixOf(p, m));
    box.union(b);
  }
  return box;
}

async function sheet(list) {
  const cols = Number(Q.get('cols') || Math.ceil(Math.sqrt(list.length * W / H)));
  const rows = Math.ceil(list.length / cols);
  const cw = Math.floor(W / cols), ch = Math.floor(H / rows);
  renderer.setScissorTest(true);
  renderer.setClearColor(new THREE.Color(Q.get('bg') || '#9fd8f0'));
  const yaw = Number(Q.get('yaw') || 35) * Math.PI / 180;
  const pitch = Number(Q.get('pitch') || 14) * Math.PI / 180;
  list.forEach((entry, i) => {
    const scene = new THREE.Scene();
    scene.environment = envTex;
    scene.environmentIntensity = 0.35;
    const inv = cfMatrix(entry.pivot).invert();
    const parts = entry.parts.map((p) => {
      const m = matrixOf(p).premultiply(inv);
      const e = m.elements; const [sx, sy, sz] = drawSize(p.s, p.z);
      return { ...p, p: [e[12], e[13], e[14]], r: [e[0] / sx, e[4] / sy, e[8] / sz, e[1] / sx, e[5] / sy, e[9] / sz, e[2] / sx, e[6] / sy, e[10] / sz] };
    });
    const model = merged(parts);
    scene.add(model);
    const box = boundsOf(parts);
    const size = box.getSize(new THREE.Vector3()), center = box.getCenter(new THREE.Vector3());
    const ground = new THREE.Mesh(new THREE.CircleGeometry(Math.max(size.x, size.z) * 1.2, 40), new THREE.MeshStandardMaterial({ color: '#cfe9c2', roughness: 1 }));
    ground.rotateX(-Math.PI / 2); ground.position.y = box.min.y - 0.01; ground.receiveShadow = true;
    scene.add(ground);
    const sun = new THREE.DirectionalLight('#fff6e8', 2.4);
    sun.position.set(center.x - 8, center.y + 14, center.z - 10);
    sun.target.position.copy(center);
    sun.castShadow = true; sun.shadow.mapSize.set(1024, 1024);
    const r = Math.max(size.x, size.y, size.z);
    Object.assign(sun.shadow.camera, { left: -r * 1.5, right: r * 1.5, top: r * 1.5, bottom: -r * 1.5, near: 0.1, far: 80 });
    sun.shadow.bias = -0.0005;
    scene.add(sun, sun.target, new THREE.HemisphereLight('#dff3ff', '#8a9a70', 1.2));
    const cam = new THREE.PerspectiveCamera(30, cw / ch, 0.05, 500);
    const dist = Math.max(size.y, Math.max(size.x, size.z) * (ch / cw)) / (2 * Math.tan(15 * Math.PI / 180)) * 1.25 + r * 0.5;
    cam.position.set(center.x - Math.sin(yaw) * Math.cos(pitch) * dist, center.y + Math.sin(pitch) * dist, center.z - Math.cos(yaw) * Math.cos(pitch) * dist);
    cam.lookAt(center);
    const col = i % cols, row = Math.floor(i / cols);
    const x = col * cw, y = H - (row + 1) * ch;
    renderer.setViewport(x, y, cw, ch); renderer.setScissor(x, y, cw, ch);
    renderer.render(scene, cam);
    if (Q.get('labels') !== '0') {
      const lab = new THREE.Scene(); const s = label(entry.name, 0.8); s.position.set(0, -0.85, 0); lab.add(s);
      const oc = new THREE.OrthographicCamera(-1, 1, 1, -1, 0, 2); oc.position.z = 1;
      renderer.autoClear = false; renderer.render(lab, oc); renderer.autoClear = true;
    }
  });
}

async function scene(data) {
  const w = data.world, a = w.atmosphere, look = data.look || {};
  const scene = new THREE.Scene();
  scene.environment = envTex;
  scene.environmentIntensity = 0.3;
  const skyTop = a.decay, skyBottom = a.atmosphereColor;
  const sky = skyDome(skyTop, skyBottom);
  scene.add(sky);
  scene.fog = new THREE.Fog(new THREE.Color(a.fogColor || skyBottom), Math.min(a.fogEnd * 0.25, 600), a.fogEnd);
  const dir = sunDirection(a.clockTime);
  const sun = new THREE.DirectionalLight(new THREE.Color(a.tint), a.brightness * 0.9);
  sun.castShadow = true; sun.shadow.mapSize.set(4096, 4096); sun.shadow.bias = -0.0004; sun.shadow.normalBias = 0.05;
  scene.add(sun, sun.target);
  scene.add(new THREE.HemisphereLight(new THREE.Color(a.outdoorAmbient), new THREE.Color(w.groundColor), 1.0));
  scene.add(new THREE.AmbientLight(new THREE.Color(a.ambient), 0.4));
  scene.add(merged(data.parts));
  scene.add(merged(data.zone));
  if (data.terrain && data.terrain.length) {
    const wa = look.water || { color: w.oceanColor, transparency: 0.3 };
    // Tiefe: Roblox-Wasser wird mit der Tiefe zur Wasserfarbe – hier ein dunkler Grund
    const deep = new THREE.Mesh(new THREE.PlaneGeometry(20000, 20000), new THREE.MeshBasicMaterial({ color: new THREE.Color(wa.color).multiplyScalar(0.45), fog: true }));
    deep.rotateX(-Math.PI / 2); deep.position.set(data.origin, -12.5, 1000);
    scene.add(deep);
    scene.add(terrainGroup(data.terrain, data.terrainColors, { color: wa.color, transparency: wa.transparency }));
  }
  for (const l of (data.lights || []).slice(0, 40)) {
    const pl = new THREE.PointLight(new THREE.Color(l.c), l.b * 4, l.range * 1.5, 1.2);
    pl.position.set(...l.p); scene.add(pl);
  }
  if (Q.get('labels') !== '0') for (const l of data.labels || []) { const s = label(l.text, 0.7); s.position.set(...l.p); scene.add(s); }

  const I = data.island;
  const cx = I.cx, cy = I.cy, cz = I.cz, half = I.size / 2;
  const views = {
    island: [[cx - 6, cy + 16, cz - half - 26], [cx, cy + 2, cz + half * 0.4]],
    throw: [[cx + 3, cy + 14, cz + half + 2], [cx, cy - 6, cz + half + 160]],
    aerial: [[cx - half * 2.6, 120, cz - half * 2.2], [cx, 0, cz + 60]],
    side: [[cx + half * 2.2, 18, cz + half * 1.6], [cx, cy, cz]],
    hub: [[data.origin, 40, -120], [data.origin, 6, -250]],
    wide: [[cx, 220, cz - 420], [cx, 0, cz + 500]],
  };
  let from, to;
  if (Q.get('cam')) { from = Q.get('cam').split(',').map(Number); to = Q.get('at').split(',').map(Number); }
  else [from, to] = views[Q.get('view') || 'island'];
  const cam = new THREE.PerspectiveCamera(Number(Q.get('fov') || 70), W / H, 0.3, 9000);
  lookAt(cam, from, to);
  sky.position.copy(cam.position); // Kuppel folgt der Kamera, sonst schneidet far-Plane die Kuppel ab
  const focus = new THREE.Vector3(...to);
  const span = Number(Q.get('shadow') || 140);
  sun.position.copy(focus).addScaledVector(dir, 600);
  sun.target.position.copy(focus);
  Object.assign(sun.shadow.camera, { left: -span, right: span, top: span, bottom: -span, near: 1, far: 1400 });
  sun.shadow.camera.updateProjectionMatrix();
  renderer.render(scene, cam);
}

const data = await load();
await document.fonts.load('64px Fredoka');
if ((Q.get('mode') || 'scene') === 'sheet') await sheet(data);
else await scene(data);
window.__done = true;
