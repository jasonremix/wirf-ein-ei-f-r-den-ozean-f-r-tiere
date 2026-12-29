// WIRF EIN EI ÜBER DEN OZEAN FÜR TIERE! – cinematic trailer, 9:16, 30 s.
// A pure function of time: window.seek(t) paints frame t. Timing is in beats (u) on beats.json;
// docs/shotlist.md is the plan. Every 3-D thing is the game's own model (assets/models/*.json,
// exported from the Luau builders); the motion of the catapult arm, the egg's flight path, the
// splash and the hatch replay the game's own code (Catapult.luau, Hatch.luau).
import * as M from './lib/motion.js';
import * as G from './lib/gl.js';
import { THREE } from './lib/gl.js';
import * as RB from './sets/roblox.js';
import { worldSet } from './sets/world.js';
import * as RIG from './sets/rig.js';
import { fireworks } from './sets/fireworks.js';

const { W, H, E, prog, lerp, clamp, springU, SPRING, wobble, font, layout, kf } = M;

// ---------------------------------------------------------------- brand
const C = { white: '#FFFFFF', ink: '#13203F', accent: '#FF8A3D', divine: '#7FFFF4', cream: '#FFF4D6' };
const DISPLAY = 'Display', UI = 'UI';

// ---------------------------------------------------------------- hits: [beat, label, sfx, opts]
// Timed in TRAILER beats: the viral cut plays trailer beats 16-64, and init() hands sfx.mjs the
// shifted copy (VHITS) once the buoy blips have been added.
const SHIFT = 16; // viral beat 0 = trailer beat 16
const VHITS = [], BUOYS = [];
const HITS = [
  [16, 'hook: WIE WEIT', 'impact'],
  [16.35, 'FLIEGT DIESES', 'pop', { pitch: 'A5' }],
  [16.7, 'EI?', 'thud'],
  [17, 'creak', 'tok', { pitch: 'D3' }],
  [18, 'creak', 'tok', { pitch: 'E3' }],
  [19, 'creak', 'tok', { pitch: 'F3' }],
  [20, 'creak', 'tok', { pitch: 'G3' }],
  [21, 'DREI', 'thud', { pitch: 70, to: 48 }],
  [22, 'ZWEI', 'thud', { pitch: 78, to: 52 }],
  [23, 'EINS', 'thud', { pitch: 88, to: 56 }],
  [23.5, 'MAX!', 'blip', { pitch: 'E6' }],
  [24, 'riser into the launch', 'riser', { len: 1.6 }],
  [24, 'LAUNCH: ABSCHUSS!', 'impact'],
  [24.15, 'egg leaves', 'whoosh', { len: 0.7, from: 300, to: 2800 }],
  [25.3, 'JE WEITER = MEHR GLÜCK', 'pop', { pitch: 'D6' }],
  [32, 'splash', 'impact'],
  [32.05, 'splash spray', 'whoosh', { len: 0.5, from: 3000, to: 800 }],
  [32.3, 'WAS SCHLÜPFT?', 'pop', { pitch: 'A5' }],
  [33, 'heartbeat', 'sub', { len: 0.3 }],
  [33, 'crack', 'click'],
  [34, 'heartbeat', 'sub', { len: 0.3 }],
  [34, 'crack', 'click'],
  [35, 'heartbeat', 'sub', { len: 0.3 }],
  [35, 'crack', 'click'],
  [36, 'swell into the burst', 'swell'],
  [36, 'BURST: GÖTTLICH!', 'impact'],
  [36.15, 'confetti', 'coins'],
  [38.35, 'SONNEN-PHÖNIX', 'bell', { pitch: 'D6' }],
  [39.5, 'NEU!', 'pop', { pitch: 'A5' }],
  [44, '81 counter', 'type', { n: 9, len: 0.42 }],
  [45, '81 lands', 'thud'],
  [48, 'world: Eiskönigreich', 'whoosh', { len: 0.3 }],
  [48.1, '6 WELTEN', 'thud'],
  [49, 'hatch', 'pop', { pitch: 'D6' }],
  [50, 'world: Himmelskönigreich', 'whoosh', { len: 0.3 }],
  [51, 'hatch', 'pop', { pitch: 'E6' }],
  [52, 'world: Vulkaninsel', 'whoosh', { len: 0.3 }],
  [53, 'hatch', 'pop', { pitch: 'F6' }],
  [54, 'world: Galaxie-Ozean', 'whoosh', { len: 0.3 }],
  [55, 'hatch', 'pop', { pitch: 'A6' }],
  [55.5, 'portal opens', 'swell'],
  [56, 'SILVESTER: the night sky bursts', 'impact'],
  [56.45, 'EVENT', 'pop', { pitch: 'D6' }],
  [58, 'GLÜCKSSCHWEIN', 'pop', { pitch: 'A5' }],
  [58.5, 'KLEEBLATT-HASE', 'pop', { pitch: 'C#6' }],
  [59, 'MITTERNACHTS-DRACHE', 'pop', { pitch: 'E6' }],
  [60, 'FEUERWERK-EI', 'thud'],
  [60.5, 'NEU!', 'pop', { pitch: 'A5' }],
  [61, 'CODE', 'bell', { pitch: 'D6' }],
  [61.05, 'gems', 'coins'],
  [62.5, 'NUR BIS 4. JANUAR', 'pop', { pitch: 'E6' }],
  [63.6, 'into the end card', 'swell'],
  [64, 'END CARD', 'impact'],
  [64.25, 'WIE WEIT SCHAFFST DU ES?', 'pop', { pitch: 'A5' }],
  [64.6, 'icon', 'bell', { pitch: 'A5' }],
  [66.5, 'JETZT AUF ROBLOX SPIELEN', 'pop', { pitch: 'D6' }],
];
// buoy passes during the flight get a rising blip (added in init once the path is known)

// ---------------------------------------------------------------- 3-D state (built once in init)
const S = {};
let TW = null, CAT = null, X0 = 0, MODELS = null;
const V = (a) => new THREE.Vector3(a[0], a[1], a[2]);
const LAND_Z = 940; // ≈ 590 m: past the 500 m buoy line (z 909); the 1 km line sits at 1085
const APEX = 159; // Catapult.buildPath without params: clamp(flat*0.32,14,190) * clamp(sin(40°)*1.3, 0.4, 1.2)
const LAUNCH = 24.34; // the arm reaches its fire angle 0.16 s after the release
const SPLASH = 32;
let START = null, LANDING = null;
// ---------------------------------------------------------------- Silvester (beats 56-64) and the night end card
// The tropical world at night (the event runs 29.12.2026-4.1.2027), fireworks over the island
const NIGHT = {
  horizon: '#2A2F78', zenith: '#03051A', fog: '#161C4E', fogFar: 2600, sunColor: '#C8D6FF', sunI: 0.8, sunGlow: 0.5,
  sunDir: new THREE.Vector3(0.42, 0.42, -0.8).normalize(), // the moon, up and right behind the island
  hemiSky: '#46559E', hemiGround: '#161A30', hemiI: 0.95, ambient: '#2A3266', ambientI: 0.55,
  shallow: '#1B4A8A', deep: '#071A40', stars: true, oceanGlow: 0.05, bloom: 0.7, bloomThreshold: 0.8,
};
// rockets, on the score's kicks and bell runs: [beat of the burst, dx from the catapult, height, z, kind, scale]
const ROCKETS = [
  [56, -6, 96, -20, 'peony', 1.35], [56.5, -52, 78, 10, 'ring', 1], [57, 44, 88, -30, 'peony', 1], [57.5, -24, 104, -50, 'willow', 1.1],
  [58, 30, 72, 0, 'peony', 1.1], [58.5, -60, 92, -40, 'ring', 1], [59, 8, 110, -60, 'peony', 1.2], [59.5, 58, 84, -10, 'willow', 1],
  [60, 0, 52, -90, 'peony', 1.4], [60.75, -46, 42, -70, 'ring', 1], [61.5, 40, 56, -110, 'peony', 1.1], [62, -20, 46, -60, 'willow', 1.2],
  [62.5, 52, 40, -80, 'peony', 1], [63, -58, 52, -100, 'ring', 1.1], [63.5, 16, 46, -70, 'peony', 1.2],
  [64, 0, 92, -40, 'willow', 1.5], [64.75, -60, 80, -20, 'peony', 1.1], [65.5, 56, 96, -50, 'ring', 1.1], [66.5, -30, 104, -70, 'peony', 1.2],
  [67.5, 34, 84, -30, 'willow', 1.1], [68.5, -56, 92, -60, 'peony', 1], [69.5, 50, 100, -40, 'ring', 1], [70.5, 0, 108, -80, 'peony', 1.3],
];
const PALETTE = [['#FFD23F', '#FF5AB4'], ['#5ADCFF', '#FFFFFF'], ['#FF5050', '#FFD23F'], ['#B478FF', '#5ADCFF'], ['#78FF8C', '#FFD23F'], ['#FF5AB4', '#B478FF']];
// the Feuerwerk-Ei's pool (Eggs.luau egg_evt_silvester) with the real rarity names and colours
const LUCKY = [
  { id: 'evt_gluecksschwein', name: 'GLÜCKSSCHWEIN', rarity: 'LEGENDÄR', color: '#FFB52E' },
  { id: 'evt_kleeblatthase', name: 'KLEEBLATT-HASE', rarity: 'MYTHISCH', color: '#FF4F8B' },
  { id: 'evt_mitternachtsdrache', name: 'MITTERNACHTS-DRACHE', rarity: 'EXKLUSIV', color: '#FF2E63' },
];
// AnimalRig's jump for joy comes when ((t + phase) * 0.9) % 7 < 0.45: the phase that makes it start at tJ
const jumpPhase = (tJ) => 70 / 0.9 - tJ;
const secs = (u) => u * M.GRID.period;

// distance labels of the game's buoys (WorldBuilder.buildBuoys): z -> metres
const MARKS = [[60, 0], [166, 10], [271, 25], [386, 50], [527, 100], [738, 250], [909, 500], [1085, 1000]];
const metresAt = (z) => {
  if (z <= MARKS[0][0]) return 0;
  for (let i = 1; i < MARKS.length; i++) {
    if (z <= MARKS[i][0]) {
      const [z0, m0] = MARKS[i - 1], [z1, m1] = MARKS[i];
      return lerp(m0, m1, (z - z0) / (z1 - z0));
    }
  }
  return 1000;
};
const distanceLuck = (m) => 1 + 0.35 * Math.log10(1 + m / 50); // Formulas.distanceLuck

function pathAt(a) {
  const p = START.clone().lerp(LANDING, a);
  p.y += 4 * APEX * a * (1 - a);
  return p;
}
// the flight parameter (0..1) of the egg at beat u, per shot
function flightA(u) {
  if (u < 8) return 0.12 + 0.03 * u; // the hook: the same throw, in slow motion
  return clamp((u - LAUNCH) / (SPLASH - LAUNCH));
}

// ---------------------------------------------------------------- the egg's trail (Trail: 0.6 s, white, wide -> thin)
function makeTrail() {
  const N = 28;
  const g = new THREE.BufferGeometry();
  g.setAttribute('position', new THREE.BufferAttribute(new Float32Array(N * 2 * 3), 3));
  g.setAttribute('color', new THREE.BufferAttribute(new Float32Array(N * 2 * 4), 4));
  const idx = [];
  for (let i = 0; i < N - 1; i++) { const a = i * 2; idx.push(a, a + 1, a + 2, a + 1, a + 3, a + 2); }
  g.setIndex(idx);
  const mat = new THREE.MeshBasicMaterial({ vertexColors: true, transparent: true, depthWrite: false, side: THREE.DoubleSide, toneMapped: false });
  const mesh = new THREE.Mesh(g, mat);
  mesh.frustumCulled = false;
  mesh.renderOrder = 3;
  return { mesh, N };
}
function poseTrail(tr, cam, at, u0, u1) {
  const pos = tr.mesh.geometry.attributes.position.array, col = tr.mesh.geometry.attributes.color.array;
  const tmp = new THREE.Vector3(), side = new THREE.Vector3(), view = new THREE.Vector3();
  for (let i = 0; i < tr.N; i++) {
    const k = i / (tr.N - 1); // 0 = head
    const uu = lerp(u1, u0, k);
    const p = at(uu), q = at(uu - 0.02);
    tmp.subVectors(p, q).normalize();
    view.subVectors(cam.position, p).normalize();
    side.crossVectors(tmp, view).normalize();
    const w = lerp(0.95, 0.03, k ** 0.7) * 0.5;
    pos.set([p.x + side.x * w, p.y + side.y * w, p.z + side.z * w, p.x - side.x * w, p.y - side.y * w, p.z - side.z * w], i * 6);
    const a = (1 - k) ** 1.8 * 0.42 * M.E.inOutSine(clamp((p.distanceTo(cam.position) - 5) / 14));
    col.set([1.1, 1.1, 1.1, a, 1.1, 1.1, 1.1, a], i * 8);
  }
  tr.mesh.geometry.attributes.position.needsUpdate = true;
  tr.mesh.geometry.attributes.color.needsUpdate = true;
}

// ---------------------------------------------------------------- the splash (Catapult.splash, big)
function makeSplash() {
  const ring = new THREE.Mesh(RB.unit('cylinder', 2), new THREE.MeshBasicMaterial({ color: new THREE.Color('#EBFAFF'), transparent: true, depthWrite: false }));
  const column = new THREE.Mesh(RB.unit('cylinder', 2), new THREE.MeshBasicMaterial({ color: new THREE.Color('#F2FCFF'), transparent: true, depthWrite: false }));
  ring.rotation.z = Math.PI / 2; column.rotation.z = Math.PI / 2;
  const g = new THREE.Group(); g.add(ring, column);
  return { group: g, ring, column };
}
function poseSplash(sp, pos, s) {
  const a = s / 1.1;
  sp.group.visible = a >= 0 && a <= 1;
  if (!sp.group.visible) return;
  const d = 2 + a * 36;
  sp.ring.scale.set(0.3, d, d); sp.ring.position.set(pos.x, pos.y, pos.z);
  sp.ring.material.opacity = 1 - (0.2 + 0.8 * a);
  const hgt = 18 * Math.sin(Math.PI * Math.min(1, a * 1.3));
  sp.column.scale.set(Math.max(0.5, hgt), 3 - a * 1.5, 3 - a * 1.5);
  sp.column.position.set(pos.x, pos.y + hgt / 2, pos.z);
  sp.column.material.opacity = 1 - (0.35 + 0.6 * a);
}

// ---------------------------------------------------------------- type
function glyphS(ctx, ch, x, y, f, size, color, sx = 1, sy = 1, rot = 0, alpha = 1, stroke = C.ink) {
  if (Math.abs(sx) < 0.01 || Math.abs(sy) < 0.01 || alpha <= 0.003) return;
  ctx.save();
  ctx.globalAlpha *= clamp(alpha);
  ctx.translate(x, y); ctx.rotate(rot); ctx.scale(sx, sy);
  ctx.font = f; ctx.textAlign = 'center'; ctx.lineJoin = 'round'; ctx.miterLimit = 2;
  ctx.fillStyle = 'rgba(6,12,32,0.45)'; ctx.fillText(ch, size * 0.015, size * 0.085);
  ctx.lineWidth = size * 0.15; ctx.strokeStyle = stroke; ctx.strokeText(ch, 0, 0);
  ctx.fillStyle = color; ctx.fillText(ch, 0, 0);
  ctx.restore();
}
// A line of type whose glyphs spring in one after the other; o.exit: beat it leaves (glyphs pop out)
function slam(ctx, str, cx, y, size, u, u0, o = {}) {
  const fam = o.family || DISPLAY, wt = o.weight || 400;
  size = Math.min(size, M.fitSize(ctx, str, wt, fam, o.maxWidth || 880, size, o.track ?? -0.01));
  const f = font(size, wt, fam), track = (o.track ?? -0.01) * size;
  const L = layout(ctx, str, f, track);
  const x0 = cx - L.width / 2;
  const stag = o.stagger ?? 0.045;
  L.glyphs.forEach((g, j) => {
    if (g.ch === ' ') return;
    const k = springU(u, u0 + j * stag, o.spring || SPRING.bouncy);
    if (k <= 0) return;
    let s = o.from === 'up' ? 1 : lerp(2.1, 1, k);
    let dy = o.from === 'up' ? (1 - k) * size * 0.9 : 0;
    let a = clamp(k * 3);
    if (o.exit !== undefined) {
      const e = E.inBack(prog(u, o.exit + j * 0.012, o.exit + 0.28 + j * 0.012), 2);
      s *= 1 - e; a *= 1 - e;
    }
    glyphS(ctx, g.ch, x0 + g.cx, y + dy, f, size, o.color || C.white, s, s, (1 - k) * (o.rot ?? 0.25) * (j % 2 ? 1 : -1), a, o.stroke);
  });
  return L;
}
function vignette(ctx, k, color = '0,0,0') {
  if (k <= 0) return;
  const g = ctx.createRadialGradient(W / 2, H * 0.45, H * 0.25, W / 2, H * 0.45, H * 0.75);
  g.addColorStop(0, `rgba(${color},0)`);
  g.addColorStop(1, `rgba(${color},${k})`);
  ctx.fillStyle = g; ctx.fillRect(0, 0, W, H);
}
function scrim(ctx, top, bottom) {
  // a soft dark band behind type at the top or bottom, so white words read over bright sky
  if (top > 0) {
    const g = ctx.createLinearGradient(0, 0, 0, H * 0.42);
    g.addColorStop(0, `rgba(8,20,48,${top})`); g.addColorStop(1, 'rgba(8,20,48,0)');
    ctx.fillStyle = g; ctx.fillRect(0, 0, W, H * 0.42);
  }
  if (bottom > 0) {
    const g = ctx.createLinearGradient(0, H * 0.55, 0, H);
    g.addColorStop(0, 'rgba(8,20,48,0)'); g.addColorStop(1, `rgba(8,20,48,${bottom})`);
    ctx.fillStyle = g; ctx.fillRect(0, H * 0.55, W, H * 0.45);
  }
}
function flash(ctx, u, u0, len = 0.35, color = '255,255,255', peak = 0.78) {
  const k = prog(u, u0, u0 + len);
  if (k <= 0 || k >= 1) return;
  ctx.fillStyle = `rgba(${color},${peak * (1 - k) ** 2})`;
  ctx.fillRect(0, 0, W, H);
}
function rays(ctx, x, y, u, color, alpha) {
  if (alpha <= 0) return;
  ctx.save();
  ctx.globalCompositeOperation = 'lighter';
  ctx.translate(x, y); ctx.rotate(u * 0.09);
  const n = 14, R = H * 0.75;
  const g = ctx.createRadialGradient(0, 0, 0, 0, 0, R);
  g.addColorStop(0, 'rgba(0,0,0,0)'); g.addColorStop(0.3, 'rgba(0,0,0,0)'); g.addColorStop(0.42, color); g.addColorStop(1, 'rgba(0,0,0,0)');
  ctx.fillStyle = g;
  ctx.globalAlpha = alpha;
  for (let i = 0; i < n; i++) {
    const a0 = (i / n) * Math.PI * 2, a1 = a0 + (Math.PI / n) * 0.55;
    ctx.beginPath(); ctx.moveTo(0, 0); ctx.arc(0, 0, R, a0, a1); ctx.closePath(); ctx.fill();
  }
  ctx.restore();
}
function badge(ctx, str, x, y, size, k, rot) {
  if (k <= 0) return;
  ctx.save();
  ctx.translate(x, y); ctx.rotate(rot); ctx.scale(k, k);
  const f = font(size, 800, UI);
  ctx.font = f;
  const w = ctx.measureText(str).width + size * 1.1, h = size * 1.55;
  M.rrect(ctx, -w / 2, -h / 2, w, h, h / 2);
  ctx.fillStyle = C.accent; ctx.fill();
  ctx.lineWidth = size * 0.14; ctx.strokeStyle = C.white; ctx.stroke();
  ctx.fillStyle = C.white; ctx.textAlign = 'center'; ctx.textBaseline = 'middle';
  ctx.fillText(str, 0, size * 0.04);
  ctx.restore();
}
const fmtNum = (x, d) => x.toFixed(d).replace('.', ',');

// screen position of a world point in a set's camera
function project(set, p) {
  const v = p.clone().project(set.camera);
  return [(v.x * 0.5 + 0.5) * W, (-v.y * 0.5 + 0.5) * H, v.z];
}

// ---------------------------------------------------------------- init
async function init() {
  await G.initGL({ scale: 0.8 });
  G.R.toneMapping = THREE.NeutralToneMapping;
  G.R.toneMappingExposure = 1.05;
  const load = (f) => fetch(`assets/models/${f}`).then((r) => r.json());
  const [trop, frozen, sky, volcano, galaxy, models, hStrand, hSchnee, hWolken, hMagma, hSternen] = await Promise.all([
    load('world_tropical.json'), load('world_frozen.json'), load('world_sky.json'), load('world_volcano.json'), load('world_galaxy.json'),
    load('models.json'), load('hatch_egg_strand.json'), load('hatch_egg_schnee.json'), load('hatch_egg_wolken.json'),
    load('hatch_egg_magma.json'), load('hatch_egg_sternen.json'),
  ]);
  MODELS = Object.fromEntries(models.map((m) => [m.id, m]));
  HATCH_DATA.strand = hStrand;
  TW = trop; CAT = trop.catapult; X0 = CAT.root.p[0];

  // --- the tropical world: island, catapult, throw, splash, hatch, the animal line-up
  const T = worldSet(trop);
  S.trop = T;
  START = T.island.slotAt(CAT.fire);
  LANDING = new THREE.Vector3(X0 + 7, 0.3, LAND_Z); // a little right of the 500 m buoy (x X0-11.7)
  T.island.setArm(CAT.rest);
  S.flyEgg = RB.model(MODELS.egg_strand); S.flyEgg.scale.setScalar(0.8);
  S.loadEgg = RB.model(MODELS.egg_strand); S.loadEgg.scale.setScalar(0.75);
  S.trail = makeTrail();
  S.splash = makeSplash();
  S.hatch = RB.hatchTimeline(hStrand);
  S.hatch.group.position.set(LANDING.x, 0, LANDING.z);
  T.scene.add(S.flyEgg, S.loadEgg, S.trail.mesh, S.splash.group, S.hatch.group);
  // the line-up: real animals in egg-shell cups on the water in front of the island, alive with the
  // game's AnimalRig: they breathe, look round, flap, wag, blink, and jump for joy one after another
  const lineIds = ['trop_krabbe', 'ice_robbe', 'ice_eule', 'jun_frosch', 'jun_tiger', 'gal_qualle', 'vol_salamander', 'sky_schaf',
    'ice_pinguin', 'sky_pegasus', 'gal_mondhase', 'gal_nebelfuchs'];
  S.line = new THREE.Group();
  S.lineItems = lineIds.map((id, i) => {
    const g = new THREE.Group();
    const rig = RIG.animal(MODELS[id], { phase: jumpPhase(secs(44.25 + i * 0.27)), seed: 11 + i });
    const floats = rig.style === 'float';
    if (!floats) g.add(RB.cupFrom(hStrand, 4.6));
    rig.group.scale.setScalar(1.6);
    rig.group.position.y = floats ? 1.2 : -0.55;
    rig.group.rotation.y = 0.5;
    g.add(rig.group);
    g.position.set(X0 - 30.8 + i * 5.6, 0.55, 118 + (i % 2) * 2.5);
    S.line.add(g);
    return { g, rig };
  });
  T.scene.add(S.line);

  // --- Silvester: the same island at night, rockets over it, the event's lucky animals and its egg
  const N = worldSet(trop, { look: NIGHT });
  S.night = N;
  N.island.setArm(CAT.rest);
  S.fw = fireworks(ROCKETS.map(([b, dx, y, z, kind, scale], i) => ({
    at: secs(b), pos: new THREE.Vector3(X0 + dx, y, z), kind, scale, colors: PALETTE[i % PALETTE.length], rise: 1.0 + 0.3 * M.hash01(i, 3),
  })));
  N.scene.add(S.fw.group);
  const nightCup = () => RB.cupFrom(hStrand, 4.6, (n) => (n === 'Bowl' ? '#1B1F5E' : '#FFD23F')); // Feuerwerk-Ei colours
  S.lucky = LUCKY.map((L, i) => {
    const rig = RIG.animal(MODELS[L.id], { phase: jumpPhase(secs(58 + i * 0.5)), seed: 40 + i });
    const g = new THREE.Group();
    if (i < 2) { g.add(nightCup()); rig.group.position.y = -0.55; }
    rig.group.scale.setScalar(1.6);
    g.add(rig.group);
    N.scene.add(g);
    return { ...L, g, rig };
  });
  S.fwEgg = RB.model(MODELS.egg_evt_silvester);
  S.fwEgg.scale.setScalar(2.3);
  N.scene.add(S.fwEgg);

  // --- the montage worlds: a hatch on each world's own ocean
  const mk = (w, h) => {
    const set = worldSet(w, { island: false });
    const ht = RB.hatchTimeline(h);
    const P = new THREE.Vector3(w.island.cx, 0, 640);
    ht.group.position.copy(P);
    set.scene.add(ht.group);
    return { set, ht, P };
  };
  S.worlds = [mk(frozen, hSchnee), mk(sky, hWolken), mk(volcano, hMagma), mk(galaxy, hSternen)];

  // buoy blips: when the real throw passes the 100 m / 250 m / 500 m lines
  for (const [z, m, pitch] of [[527, 100, 'A5'], [738, 250, 'C#6'], [909, 500, 'E6']]) {
    let lo = 0, hi = 1;
    for (let i = 0; i < 30; i++) { const mid = (lo + hi) / 2; if (pathAt(mid).z < z) lo = mid; else hi = mid; }
    const u = LAUNCH + lo * (SPLASH - LAUNCH);
    HITS.push([+u.toFixed(3), `passes ${m} m`, 'blip', { pitch }]);
  }
  HITS.sort((a, b) => a[0] - b[0]);
  for (const [b, ...r] of HITS) if (b >= SHIFT) VHITS.push([+(b - SHIFT).toFixed(3), ...r]);
  for (const [z] of [[527], [738], [909]]) {
    let lo = 0, hi = 1;
    for (let i = 0; i < 30; i++) { const mid = (lo + hi) / 2; if (pathAt(mid).z < z) lo = mid; else hi = mid; }
    BUOYS.push(LAUNCH + lo * (SPLASH - LAUNCH));
  }
}

// ---------------------------------------------------------------- staging the tropical set
function tropStage({ fly = false, load = false, trail = false, splash = -1, hatch = -1, line = -1 }) {
  S.flyEgg.visible = fly;
  S.loadEgg.visible = load;
  S.trail.mesh.visible = trail;
  S.splash.group.visible = splash >= 0;
  S.hatch.group.visible = hatch >= 0;
  S.line.visible = line >= 0;
}
function poseFlyEgg(u) {
  const a = flightA(u);
  const p = pathAt(a), q = pathAt(Math.min(1, a + 0.02));
  S.flyEgg.position.copy(p);
  S.flyEgg.lookAt(q);
  S.flyEgg.rotateX(a * 25);
  return p;
}
const eggAtU = (u) => pathAt(flightA(u));

// ---------------------------------------------------------------- shots
// each returns the opts for G.renderSet; the 2-D layer is drawn after
const I = () => TW.island;

function shotHook(u) { // u 0-8: the egg in slow motion over the ocean, then the crane up into the sky
  const egg = poseFlyEgg(u);
  const rel = kf(u, [[0, [2.6, -0.7, 9.5]], [0.75, [3.3, 0.2, 0]], [1.7, [4.8, 1.9, -7.5]], [4, [10, 5.5, -16]]], E.inOutSine);
  let cam, at;
  if (u < 4) {
    cam = egg.clone().add(V(rel));
    at = egg.clone().add(V([0, 0, 2]));
  } else {
    const p = E.inOutSine(prog(u, 4, 7.4));
    cam = egg.clone().add(V([lerp(10, 4, p), lerp(5.5, 15, p), lerp(-16, -31, p)]));
    const look = egg.clone().add(V([0, lerp(0, 2, p), lerp(2, 26, p)]));
    look.y += 42 * E.inCubic(prog(u, 7.3, 8)); // tilt up: the horizon slides down to the frame edge on the cut
    at = look;
  }
  tropStage({ fly: true, trail: true });
  return { set: S.trop, o: { cam: cam.toArray(), at: at.toArray(), fov: 44, roll: u < 4 ? 0.08 * Math.sin(u * 0.9) : 0, shadow: [egg.x, egg.y - 2, egg.z, 12] }, trail: [u - 1.3, u] };
}

function shotIsland(u) { // u 8-12: down out of the sky onto the island
  const I0 = I();
  const p = E.outCubic(prog(u, 8, 12));
  const cam = V([I0.cx + 88, 112, I0.cz + 150]).lerp(V([I0.cx + 40, 36, I0.cz + 80]), p);
  const at = V([I0.cx - 4, 4, I0.cz + 6]);
  at.y -= 75 * (1 - E.outCubic(prog(u, 7.9, 9.1))); // the tilt carries on from the hook: the island drops in from the top
  tropStage({ load: true });
  poseLoaded(CAT.rest);
  return { set: S.trop, o: { cam: cam.toArray(), at: at.toArray(), fov: 46, arm: CAT.rest, shadow: [I0.cx, 0, I0.cz + 12, 70] } };
}

function poseLoaded(angle) {
  const p = S.trop.island.slotAt(angle);
  S.loadEgg.position.copy(p);
  S.loadEgg.rotation.set(0, 0, 0);
  return p;
}

function shotCatapult(u) { // u 12-16: orbit the catapult, egg in the bucket
  const p = E.inOutSine(prog(u, 12, 16));
  const K = V([X0, 8, 44]);
  const th = lerp(0.7, 1.45, p), R = 26 * (19 / 26) ** p, h = lerp(10, 7.5, p);
  const cam = K.clone().add(V([R * Math.sin(th), h, R * Math.cos(th)]));
  tropStage({ load: true });
  poseLoaded(CAT.rest);
  return { set: S.trop, o: { cam: cam.toArray(), at: K.toArray(), fov: 40, arm: CAT.rest, shadow: [X0, 0, 44, 22] } };
}

const chargedAngle = (c) => CAT.rest - (CAT.fire - CAT.rest) * 0.12 * c;
function shotCharge(u) { // u 16-24: behind the catapult, the arm pulls back; at 23 everything holds
  const uf = Math.min(u, 23);
  const p = prog(uf, 16, 23);
  const angle = chargedAngle(E.inOutSine(p));
  const cam = V([X0 + 1.6, 14.2, 29]).lerp(V([X0 + 1.0, 12.6, 32.4]), E.inOutSine(p));
  const sh = 0.03 + 0.18 * E.inQuad(prog(uf, 20, 23));
  cam.x += sh * M.noise1(uf * 40, 5); cam.y += sh * M.noise1(uf * 40, 9);
  tropStage({ load: true });
  poseLoaded(angle);
  return { set: S.trop, o: { cam: cam.toArray(), at: [X0 - 0.6, -10, 140], fov: 42, arm: angle, shadow: [X0, 0, 42, 22] } };
}

function armLaunch(u) { // swingArm: charged -> fire in 0.16 s (easeOut), then back to rest in 0.8 s
  const a0 = chargedAngle(1);
  if (u < 24) return a0;
  if (u < LAUNCH) return lerp(a0, CAT.fire, E.outQuad(prog(u, 24, LAUNCH)));
  return lerp(CAT.fire, CAT.rest, E.inOutSine(prog(u, LAUNCH, LAUNCH + 0.8 / M.GRID.period)));
}

function shotLaunch(u) { // u 24-32: release, follow the egg over the buoys down to the water
  const angle = armLaunch(u);
  const flying = u >= LAUNCH;
  const egg = flying ? poseFlyEgg(u) : poseLoaded(angle);
  if (!flying) S.flyEgg.position.copy(egg);
  const fixed = V([X0 + 1.0, 12.6, 32.4]);
  const kick = 0.6 * Math.exp(-Math.max(0, u - 24) * 4) * (u >= 24 ? 1 : 0);
  fixed.x += kick * M.noise1(u * 50, 2); fixed.y += kick * M.noise1(u * 50, 7);
  const rel = kf(u, [[24.6, [2.5, 4.2, -15]], [28, [3, 3.6, -13]], [30.2, [7, 2.2, -9]], [32, [4, 3, -16]]], E.inOutSine);
  const chase = egg.clone().add(V(rel));
  const w = E.inOutCubic(prog(u, 24.4, 25.35));
  const cam = fixed.clone().lerp(chase, w);
  const at0 = V([X0 - 0.6, -10, 140]).lerp(egg, E.outCubic(prog(u, 24.05, 24.6)));
  const at = at0.lerp(egg.clone().add(V([0, 0.6, 0])), w);
  tropStage({ fly: flying, load: !flying, trail: flying });
  return { set: S.trop, o: { cam: cam.toArray(), at: at.toArray(), fov: 44, arm: angle, shadow: w > 0.5 ? [egg.x, Math.max(0, egg.y - 3), egg.z, 14] : [X0, 0, 42, 22] }, trail: flying ? [Math.max(LAUNCH, u - 1.28), u] : null };
}

// the hatch's own clock (seconds of Hatch.play) for the tropical throw
function hatchClock(u) {
  const per = M.GRID.period, b = S.hatch.burstAt;
  if (u < 36) return Math.max(0, (u - 32) * per * (b / (4 * per)));
  if (u < 40) return b + (u - 36) * per;
  return b + 4 * per + (u - 40) * per * 0.35;
}

function shotHatch(u) { // u 32-36: splash, the shell rises, cracks glow
  const g = hatchClock(u);
  S.hatch.at(g);
  poseSplash(S.splash, LANDING, (u - 31.86) * M.GRID.period); // the water is already rising on the downbeat
  const sinking = u < 32.3;
  if (sinking) { S.flyEgg.position.copy(LANDING); S.flyEgg.position.y -= 1.6 * prog(u, 31.9, 32.3); }
  const p = E.inOutSine(prog(u, 32, 36));
  const cam = LANDING.clone().add(V([4, 3, -16])).lerp(LANDING.clone().add(V([3.2, 2.6, -11.5])), p);
  const at = LANDING.clone().add(V([0, 2.4, 0]));
  tropStage({ splash: 1, hatch: 1, fly: sinking });
  return { set: S.trop, o: { cam: cam.toArray(), at: at.toArray(), fov: 42, shadow: [LANDING.x, 0, LANDING.z, 14] } };
}

function animalTarget(hdata, ht, g, P) {
  const body = RB.partPos(hdata, 'Body', g);
  const p = body ? V(body).add(P) : P.clone().add(V([0, 3, 0]));
  return p;
}

function shotReveal(u) { // u 36-44: burst, orbit the Sonnen-Phönix
  const g = hatchClock(u);
  S.hatch.at(g);
  poseSplash(S.splash, LANDING, -1);
  const p = E.inOutSine(prog(u, 36, 44));
  const th = lerp(-0.6, 0.05, p);
  const R = 26 * (18 / 26) ** E.outCubic(prog(u, 36, 44));
  const h = lerp(3.2, 2.2, p);
  const cam = LANDING.clone().add(V([R * Math.sin(th), h, R * Math.cos(th)]));
  const body = animalTarget(HATCH_DATA.strand, S.hatch, g, V([LANDING.x, 0, LANDING.z]));
  const at = V([LANDING.x, 0, LANDING.z]).add(V([0, 5.6, 0])).lerp(body.clone().add(V([0, 2.2, 0])), 0.35 * prog(u, 36.5, 38));
  tropStage({ hatch: 1 });
  return { set: S.trop, o: { cam: cam.toArray(), at: at.toArray(), fov: 42, shadow: [LANDING.x, 0, LANDING.z, 14] }, focus: body };
}

function shotLineup(u) { // u 44-48: animals in their shells on the water, the island behind
  const p = E.inOutSine(prog(u, 44, 48));
  const cam = V([X0 - 36 + 44 * p, 3.3, 138]);
  const at = V([X0 - 24 + 44 * p, 5.4, 112]);
  S.lineItems.forEach(({ g, rig }, i) => {
    const k = springU(u, 43.55 + i * 0.22, SPRING.bouncy);
    g.scale.setScalar(Math.max(0.001, k));
    g.position.y = 0.55 + 0.12 * Math.sin(u * 1.3 + i);
    g.rotation.y = 0.15 * Math.sin(u * 0.8 + i * 1.7);
    rig.update(secs(u));
  });
  tropStage({ load: true, line: 1 });
  poseLoaded(CAT.rest);
  return { set: S.trop, o: { cam: cam.toArray(), at: at.toArray(), fov: 46, arm: CAT.rest, shadow: [X0, 0, 115, 45] } };
}

const WORLD_CUTS = [48, 50, 52, 54];
const WORLD_NAMES = ['EISKÖNIGREICH', 'HIMMELSKÖNIGREICH', 'VULKANINSEL', 'GALAXIE-OZEAN'];
function worldClock(ht, u, uc) {
  const per = M.GRID.period, b = ht.burstAt;
  if (u < uc + 1) return b - 0.95 + (u - uc) * per * (0.95 / per);
  return b + (u - uc - 1) * per * 1.3;
}
function shotWorld(u, i) { // u 48-56: four worlds, a hatch on each beat pair
  const uc = WORLD_CUTS[i];
  const W0 = S.worlds[i];
  const g = worldClock(W0.ht, u, uc);
  W0.ht.at(g);
  const P = W0.P, p = E.inOutSine(prog(u, uc, uc + 2));
  let cam, at;
  // wide enough for the leap out of the shell (the body rises ~4 studs 0.3 s after the burst)
  if (i === 0) { const th = lerp(Math.PI + 0.42, Math.PI + 0.12, p), R = 27 * (22 / 27) ** p; cam = P.clone().add(V([R * Math.sin(th), 5.2, R * Math.cos(th)])); at = P.clone().add(V([0, 6.2, 0])); }
  else if (i === 1) { cam = P.clone().add(V([lerp(10, 8, p), 2.4, -lerp(23, 19.5, p)])); at = P.clone().add(V([0, lerp(6.2, 7, p), 0])); }
  else if (i === 2) { cam = P.clone().add(V([lerp(23, 17, p), 5.2, -12])); at = P.clone().add(V([0, 6.2, 0])); }
  else { const th = lerp(Math.PI + 1.0, Math.PI + 0.3, p), R = 25 * (20 / 25) ** p; cam = P.clone().add(V([R * Math.sin(th), 5.6, R * Math.cos(th)])); at = P.clone().add(V([0, 6.4, 0])); }
  at.y -= 2.2 * (1 - E.inOutSine(prog(u, uc + 0.85, uc + 1.45))); // tilt up with the leap out of the shell
  return { set: W0.set, o: { cam: cam.toArray(), at: at.toArray(), fov: 42, shadow: [P.x, 0, P.z, 14] } };
}

// the night set: lucky animals, egg, rockets for this beat
function nightStage(u, { lucky = false, egg = false, fov = 44 } = {}) {
  S.lucky.forEach((L) => { L.g.visible = lucky; });
  S.fwEgg.visible = egg;
  return S.fw.update(secs(u), { fov }, G.GLH);
}

function shotSilvester(u) { // u 56-60: night over the island, rockets bursting, the event's lucky animals
  const p = E.inOutSine(prog(u, 55.4, 60));
  const cam = V([X0 + 1.2, 2.3, 142]).lerp(V([X0 + 0.2, 3.5, 137.5]), p);
  const at = V([X0, 21, 60]);
  const tags = [];
  S.lucky.forEach((L, i) => {
    if (i < 2) {
      L.g.position.set(X0 + (i ? 4.6 : -4.6), 0.55 + 0.12 * Math.sin(u * 1.3 + i * 2), 124 + i * 0.6);
      L.g.rotation.y = (i ? -0.35 : 0.35) + 0.12 * Math.sin(u * 0.8 + i);
      L.rig.update(secs(u));
      tags.push([L.name, L.rarity, L.color, L.g.position.clone().add(V([0, 5.6, 0])), 58 + i * 0.5]);
    } else { // the dragon flies across behind them, wings beating (the rig's running cycle)
      const q = prog(u, 55.6, 60.2);
      L.g.position.set(X0 + lerp(15, -13, q), 9.2 + 1.1 * Math.sin(u * 2.1), 116 - 3 * Math.sin(q * Math.PI));
      L.g.rotation.set(0.08 * Math.sin(u * 2.1), Math.PI / 2 - 0.25, -0.12);
      L.rig.update(secs(u), true);
      tags.push([L.name, L.rarity, L.color, L.g.position.clone().add(V([0, 6.4, 0])), 59]);
    }
  });
  const fov = 46;
  nightStage(u, { lucky: true, fov });
  return { set: S.night, o: { cam: cam.toArray(), at: at.toArray(), fov, arm: CAT.rest, shadow: [X0, 0, 122, 20] }, tags };
}

function shotEgg(u) { // u 60-64: the Feuerwerk-Ei turns in front of the rockets; the code
  const p = E.inOutSine(prog(u, 60, 64));
  const P = V([X0, 5.4 + 0.25 * Math.sin(u * 1.6), 124]);
  S.fwEgg.position.copy(P);
  S.fwEgg.rotation.set(0.12 * Math.sin(u * 1.1), 0.9 * u + 0.6 * wobble((u - 60) * M.GRID.period, 2.2, 4), 0.1 * Math.sin(u * 0.9));
  const cam = V([X0 + 4.2, 3.6, 137.5]).lerp(V([X0 + 2.4, 4.4, 134.2]), p);
  const at = V([X0, 9.6, 118]);
  const fov = 44;
  nightStage(u, { egg: true, fov });
  return { set: S.night, o: { cam: cam.toArray(), at: at.toArray(), fov, arm: CAT.rest, shadow: [X0, 0, 124, 14] }, focus: P };
}

function shotEnd(u) { // u 64-72: the island at night, rockets over it, under the title
  const I0 = I();
  const p = E.outCubic(prog(u, 63.5, 72));
  const cam = V([I0.cx + 78, 26, I0.cz + 176]).lerp(V([I0.cx + 60, 20, I0.cz + 150]), p);
  const at = V([I0.cx - 2, 28, I0.cz - 20]);
  const fov = 46;
  nightStage(u, { fov });
  return { set: S.night, o: { cam: cam.toArray(), at: at.toArray(), fov, arm: CAT.rest, shadow: [I0.cx, 0, I0.cz + 12, 70] } };
}

const HATCH_DATA = {};

// ---------------------------------------------------------------- render one shot
function render(ctx, shot, t, u) {
  if (shot.trail) {
    shot.set.update(t, u, shot.o); // place this frame's camera first: the ribbon faces it
    poseTrail(S.trail, shot.set.camera, eggAtU, shot.trail[0], shot.trail[1]);
  }
  G.renderSet(ctx, shot.set, t, u, shot.o);
}

function pickShot(u) {
  if (u < 8) return shotHook(u);
  if (u < 12) return shotIsland(u);
  if (u < 16) return shotCatapult(u);
  if (u < 24) return shotCharge(u);
  if (u < 32) return shotLaunch(u);
  if (u < 36) return shotHatch(u);
  if (u < 44) return shotReveal(u);
  if (u < 48) return shotLineup(u);
  if (u < 56) return shotWorld(u, Math.min(3, Math.floor((u - 48) / 2)));
  if (u < 60) return shotSilvester(u);
  if (u < 64) return shotEgg(u);
  return shotEnd(u);
}

// ================================================================ VIRAL MOTION-GRAPHICS LAYER
// Everything below is timed in trailer beats u (viral beat + SHIFT).
const TAU = Math.PI * 2;
// the game's real rarity ladder (src/shared/Config/Rarities.luau)
const RAR = [['GEWÖHNLICH', '#B8C2CC'], ['UNGEWÖHNLICH', '#5BD15B'], ['SELTEN', '#3FA9FF'], ['EPISCH', '#B45CFF'],
  ['LEGENDÄR', '#FFB52E'], ['MYTHISCH', '#FF4F8B'], ['GÖTTLICH', '#7FFFF4']];
const CONF = ['#7FFFF4', '#FFB52E', '#FF4F8B', '#FFFFFF', '#FF8A3D', '#3FA9FF', '#B45CFF'];

// big outlined type (shadow, ink stroke, fill), scaled and turned about its baseline centre
function big(ctx, str, x, y, size, color, s = 1, a = 1, rot = 0, fam = DISPLAY, wt = 400) {
  if (a <= 0 || s <= 0) return;
  ctx.save();
  ctx.globalAlpha *= a;
  ctx.translate(x, y); ctx.rotate(rot); ctx.scale(s, s);
  ctx.font = font(size, wt, fam); ctx.textAlign = 'center'; ctx.lineJoin = 'round';
  ctx.fillStyle = 'rgba(6,12,32,0.45)'; ctx.fillText(str, size * 0.015, size * 0.085);
  ctx.lineWidth = size * 0.15; ctx.strokeStyle = C.ink; ctx.strokeText(str, 0, 0);
  ctx.fillStyle = color; ctx.fillText(str, 0, 0);
  ctx.restore();
}

// a stamp: drops in from 2.4x, holds, then pushes in a little as it fades
function stamp(ctx, str, x, y, size, u, u0, u1, color, rot = 0) {
  if (u < u0 - 0.15 || u > u1) return;
  const k = E.outCubic(prog(u, u0 - 0.15, u0)); // lands on u0: the downbeat frame is the hit
  const s = lerp(2.4, 1, k) * (1 + 0.12 * prog(u, u1 - 0.35, u1));
  big(ctx, str, x, y, size, color, s, k * (1 - prog(u, u1 - 0.3, u1)), rot);
}

// a shockwave ring from (x, y)
function shock(ctx, x, y, u, u0, len, rMax, color, width = 28) {
  const p = prog(u, u0, u0 + len);
  if (p <= 0 || p >= 1) return;
  ctx.save();
  ctx.globalAlpha = (1 - p) ** 1.4;
  ctx.lineWidth = width * (1 - p) + 2; ctx.strokeStyle = color;
  ctx.beginPath(); ctx.arc(x, y, rMax * E.outCubic(p), 0, TAU); ctx.stroke();
  ctx.restore();
}

// radial speed lines streaming out of (x, y); each line seeded, position a pure function of u
function speedLines(ctx, x, y, u, a, n = 54) {
  if (a <= 0) return;
  ctx.save(); ctx.lineCap = 'round'; ctx.strokeStyle = '#FFFFFF';
  for (let i = 0; i < n; i++) {
    const ang = M.hash01(i, 7) * TAU, sp = 0.8 + M.hash01(i, 11);
    const ph = (u * sp * 1.4 + M.hash01(i, 13)) % 1;
    const r0 = 280 + ph * 1250, len = 90 + 300 * ph;
    ctx.globalAlpha = a * Math.sin(Math.PI * ph) * 0.5;
    ctx.lineWidth = 3 + 7 * M.hash01(i, 17);
    ctx.beginPath();
    ctx.moveTo(x + Math.cos(ang) * r0, y + Math.sin(ang) * r0);
    ctx.lineTo(x + Math.cos(ang) * (r0 + len), y + Math.sin(ang) * (r0 + len));
    ctx.stroke();
  }
  ctx.restore();
}

// confetti blown out of (x, y) on beat u0: drag, gravity, flutter; seeded per piece
function confetti(ctx, x, y, u, u0, n = 110) {
  const T = (u - u0) * M.GRID.period;
  if (T <= 0 || T > 3.4) return;
  const k = (1 - Math.exp(-2.4 * T)) / 2.4;
  for (let i = 0; i < n; i++) {
    const ang = -Math.PI / 2 + (M.hash01(i, 21) - 0.5) * Math.PI * 1.8;
    const v = 900 + 1700 * M.hash01(i, 23);
    const px = x + Math.cos(ang) * v * k + 40 * Math.sin(T * 3 + i);
    const py = y + Math.sin(ang) * v * k + 300 * T * T;
    const s = 16 + 18 * M.hash01(i, 31);
    ctx.save();
    ctx.globalAlpha = 1 - prog(T, 2.6, 3.4);
    ctx.translate(px, py); ctx.rotate(T * (3 + 7 * M.hash01(i, 29)) + i);
    ctx.scale(1, Math.cos(T * 8 + i * 1.7));
    ctx.fillStyle = CONF[i % CONF.length];
    ctx.fillRect(-s / 2, -s * 0.3, s, s * 0.6);
    ctx.restore();
  }
}

// a pill with a dark glass fill and a coloured rim
function pill(ctx, x, y, w, h, rim, fillA = 0.66) {
  M.rrect(ctx, x - w / 2, y - h / 2, w, h, h / 2);
  ctx.fillStyle = `rgba(8,16,40,${fillA})`; ctx.fill();
  ctx.lineWidth = 7; ctx.strokeStyle = rim; ctx.stroke();
}

// the throw's power meter: fills over the charge, shakes as it tops out, MAX! on the last half beat
function powerMeter(ctx, u) {
  const a = prog(u, 16.5, 17) * (1 - prog(u, 24.0, 24.25));
  if (a <= 0) return;
  const p = E.inQuad(prog(u, 17, 23.5));
  const w = 780, h = 66, y = 1370;
  const sh = 9 * p * p * M.noise1(u * 14, 5);
  ctx.save(); ctx.globalAlpha = a; ctx.translate(W / 2 + sh, y);
  ctx.font = font(46, 800, UI); ctx.lineJoin = 'round'; ctx.lineWidth = 11; ctx.strokeStyle = C.ink; ctx.fillStyle = C.white;
  ctx.textAlign = 'left'; ctx.strokeText('KRAFT', -w / 2 + 6, -h / 2 - 20); ctx.fillText('KRAFT', -w / 2 + 6, -h / 2 - 20);
  const pct = `${Math.round(p * 100)} %`;
  ctx.textAlign = 'right'; ctx.strokeText(pct, w / 2 - 6, -h / 2 - 20); ctx.fillText(pct, w / 2 - 6, -h / 2 - 20);
  pill(ctx, 0, 0, w, h, C.white, 0.6);
  if (p > 0.01) {
    ctx.save();
    M.rrect(ctx, -w / 2 + 9, -h / 2 + 9, w - 18, h - 18, (h - 18) / 2); ctx.clip();
    const g = ctx.createLinearGradient(-w / 2, 0, w / 2, 0);
    g.addColorStop(0, '#FFD23F'); g.addColorStop(0.55, '#FF8A3D'); g.addColorStop(1, '#FF3B3B');
    const fw = (w - 18) * p;
    ctx.fillStyle = g; ctx.fillRect(-w / 2 + 9, -h / 2 + 9, fw, h - 18);
    ctx.fillStyle = 'rgba(255,255,255,0.22)'; // stripes running along the fill
    for (let x = -w / 2 - 60 + ((u * 120) % 60); x < -w / 2 + 9 + fw; x += 60) {
      ctx.beginPath(); ctx.moveTo(x, h / 2); ctx.lineTo(x + 26, h / 2); ctx.lineTo(x + 56, -h / 2); ctx.lineTo(x + 30, -h / 2); ctx.fill();
    }
    ctx.restore();
  }
  badge(ctx, 'MAX!', w / 2 - 40, -h / 2 - 80, 56, springU(u, 23.5, SPRING.bouncy), 0.14);
  ctx.restore();
}

// the rarity slot reel: spins through the real ladder three times and lands on GÖTTLICH on 36
function rarityRoll(ctx, u) {
  const a = prog(u, 32.5, 32.8) * (1 - prog(u, 36.12, 36.32));
  if (a <= 0) return;
  const total = 6 + 7 * 3;
  const pos = total * (1 - (1 - prog(u, 32.6, 36)) ** 3);
  const landed = u >= 36;
  const rim = landed ? C.divine : RAR[Math.round(pos) % 7][1];
  const w = 720, h = 132, y = 650;
  const kb = landed ? 1 + 0.12 * M.ring((u - 36) * M.GRID.period, 2.4, 6) : 1;
  ctx.save(); ctx.globalAlpha = a; ctx.translate(W / 2, y); ctx.scale(kb, kb);
  ctx.font = font(36, 800, UI); ctx.textAlign = 'center'; ctx.lineJoin = 'round';
  ctx.lineWidth = 9; ctx.strokeStyle = C.ink; ctx.fillStyle = C.white;
  ctx.strokeText('SELTENHEIT', 0, -h / 2 - 22); ctx.fillText('SELTENHEIT', 0, -h / 2 - 22);
  if (landed) { ctx.shadowColor = C.divine; ctx.shadowBlur = 40 * (1 - prog(u, 36, 38)); }
  pill(ctx, 0, 0, w, h, rim, 0.72);
  ctx.shadowColor = 'transparent';
  ctx.save();
  M.rrect(ctx, -w / 2 + 8, -h / 2 + 8, w - 16, h - 16, (h - 16) / 2); ctx.clip();
  const i0 = Math.floor(pos);
  for (let i = i0 - 1; i <= i0 + 1; i++) {
    const dy = (i - pos) * h * 0.9;
    const [name, col] = RAR[((i % 7) + 7) % 7];
    ctx.font = font(66, 800, UI); ctx.textBaseline = 'middle';
    ctx.lineWidth = 10; ctx.strokeStyle = C.ink; ctx.strokeText(name, 0, dy + 4);
    ctx.fillStyle = col; ctx.fillText(name, 0, dy + 4);
  }
  ctx.restore();
  ctx.restore();
}

// distance counter with a bump on each buoy line it passes
function distance(ctx, u) {
  const show = prog(u, 25.25, 25.6) * (1 - prog(u, 31.7, 32));
  if (show <= 0) return;
  const m = u < LAUNCH ? 0 : metresAt(pathAt(flightA(u)).z);
  let bump = 0;
  for (const b of BUOYS) if (u >= b) bump += M.ring((u - b) * M.GRID.period, 2.2, 7) * 0.22;
  const k = springU(u, 25.25, SPRING.snappy);
  big(ctx, `${Math.round(m)} m`, W / 2, 500, 230, C.white, lerp(0.6, 1, k) * (1 + bump), show);
  ctx.save(); ctx.globalAlpha = show;
  const w = 460, h = 96, y = 640;
  pill(ctx, W / 2, y, w, h, C.accent, 0.7);
  ctx.font = font(60, 800, UI); ctx.textAlign = 'center'; ctx.textBaseline = 'middle'; ctx.fillStyle = C.accent;
  ctx.fillText(`×${fmtNum(distanceLuck(m), 2)} GLÜCK`, W / 2, y + 3);
  ctx.restore();
}

function overlay(ctx, u, shot, IMG) {
  const cx = W / 2;
  // 16-24 hook over the charge: question, power meter, 3-2-1
  if (u < 24.1) {
    vignette(ctx, 0.3 + 0.45 * E.inQuad(prog(u, 22.6, 23.4)));
    scrim(ctx, 0.35, 0);
    slam(ctx, 'WIE WEIT', cx, 430, 200, u, 15.72, { exit: 20.3, stagger: 0.02 });
    slam(ctx, 'FLIEGT DIESES', cx, 590, 132, u, 16.2, { exit: 20.35, stagger: 0.025 });
    slam(ctx, 'EI?', cx, 905, 310, u, 16.55, { exit: 20.4, color: C.accent });
    for (const [b, s, col] of [[21, '3', C.white], [22, '2', C.white], [23, '1', C.accent]]) {
      shock(ctx, cx, 640, u, b, 0.7, 520, col, 24);
      stamp(ctx, s, cx, 800, 430, u, b, b + 0.95, col);
    }
    powerMeter(ctx, u);
  }
  // 24-32 the launch and the flight
  if (u >= 24 && u < 32) {
    speedLines(ctx, cx, H * 0.46, u, prog(u, 24.05, 24.4) * (1 - prog(u, 31.2, 31.8)));
    shock(ctx, cx, H * 0.5, u, 24, 0.55, 1300, C.white, 40);
    scrim(ctx, 0.3, 0);
    stamp(ctx, 'ABSCHUSS!', cx, 560, 158, u, 24.0, 25.3, C.accent, -0.06);
    distance(ctx, u);
    const kp = springU(u, 25.3, SPRING.bouncy) * (1 - E.inBack(prog(u, 31.5, 31.85)));
    if (kp > 0) {
      ctx.save(); ctx.translate(cx, 1390); ctx.scale(kp, kp);
      pill(ctx, 0, 0, 860, 120, C.white, 0.7);
      ctx.font = font(58, 800, UI); ctx.textAlign = 'center'; ctx.textBaseline = 'middle';
      ctx.fillStyle = C.white; ctx.fillText('JE WEITER = MEHR GLÜCK', 0, 3);
      ctx.restore();
    }
  }
  // 32-36 the hatch: heartbeat, the question, the reel
  if (u >= 32 && u < 36) {
    let beat = 0;
    for (const b of [33, 34, 35]) if (u >= b) beat += Math.exp(-(u - b) * 5);
    vignette(ctx, 0.35 + 0.25 * prog(u, 32, 36) + 0.3 * Math.min(1, beat), '60,0,20');
    slam(ctx, 'WAS SCHLÜPFT?', cx, 470, 150, u, 32.3, { exit: 35.85, stagger: 0.03 });
  }
  if (u >= 32.4 && u < 36.4) rarityRoll(ctx, u);
  // 36-44 the burst and the reveal
  if (u >= 36 && u < 44.1) {
    const f = shot.focus ? project(shot.set, shot.focus) : [cx, H * 0.55];
    rays(ctx, f[0], f[1], u, 'rgba(127,255,244,0.5)', 0.32 * prog(u, 36.2, 37.5) * (1 - prog(u, 43.6, 44)));
    shock(ctx, f[0], f[1], u, 36, 0.6, 1200, C.white, 44);
    shock(ctx, f[0], f[1], u, 36.12, 0.75, 1400, C.divine, 30);
    confetti(ctx, f[0], f[1], u, 36.05);
    scrim(ctx, 0.38, 0);
    stamp(ctx, 'GÖTTLICH!', cx, 560, 162, u, 36.0, 38.25, C.divine, -0.05);
    slam(ctx, 'SONNEN-PHÖNIX', cx, 455, 124, u, 38.35, { exit: 43.7, stagger: 0.03 });
    const kb = springU(u, 39.5, SPRING.bouncy) * (1 - E.inBack(prog(u, 43.6, 43.9)));
    badge(ctx, 'NEU!', cx + 300, 300, 60, kb, -0.14);
  }
  // 44-48 the lineup: count up to 81 (Animals.luau: 66 world animals + 15 event animals)
  if (u >= 44 && u < 48) {
    scrim(ctx, 0.4, 0);
    const n = Math.round(81 * E.outCubic(prog(u, 44.05, 45)));
    const s = springU(u, 44, SPRING.snappy) * (1 + 0.14 * M.ring((u - 45) * M.GRID.period, 2.2, 6) * (u >= 45));
    big(ctx, String(n), cx, 520, 330, C.accent, s, 1 - prog(u, 47.6, 47.9));
    slam(ctx, 'TIERE ZU ENTDECKEN', cx, 660, 84, u, 44.7, { exit: 47.75, family: UI, weight: 800, track: 0.04, from: 'up', stagger: 0.02 });
  }
  // 48-56 the worlds
  if (u >= 48 && u < 56) {
    const i = Math.min(3, Math.floor((u - 48) / 2)), uc = WORLD_CUTS[i];
    scrim(ctx, 0.42, 0);
    slam(ctx, '6 WELTEN', cx, 420, 180, u, 48.05, { exit: 55.4, stagger: 0.03 });
    const col = [C.white, C.cream, C.accent, C.divine][i];
    const k = springU(u, uc + 0.05, SPRING.bouncy) * (1 - E.inBack(prog(u, uc + 1.7, uc + 1.95)));
    if (k > 0) {
      ctx.save(); ctx.translate(cx, 548); ctx.rotate((i % 2 ? 1 : -1) * 0.045); ctx.scale(k, k);
      ctx.font = font(80, 800, UI);
      const w = Math.min(940, ctx.measureText(WORLD_NAMES[i]).width + 90);
      pill(ctx, 0, 0, w, 118, col, 0.72);
      ctx.restore();
    }
    slam(ctx, WORLD_NAMES[i], cx, 576, 80, u, uc + 0.05, { exit: uc + 1.75, family: UI, weight: 800, track: 0.04, from: 'up', stagger: 0.015, color: col, maxWidth: 840 });
  }
  if (u >= 56 && u < 64) silvester(ctx, u, shot);
}

// a name tag over an animal: rarity above, name in a pill with the rarity's rim
function tag(ctx, name, rarity, col, [x, y, z], u, u0, u1) {
  const k = springU(u, u0, SPRING.bouncy) * (1 - E.inBack(prog(u, u1, u1 + 0.3)));
  if (k <= 0 || z > 1) return;
  ctx.save();
  ctx.translate(x, y); ctx.scale(k, k);
  ctx.font = font(40, 800, UI);
  const w = ctx.measureText(name).width + 64, h = 74;
  pill(ctx, 0, 0, w, h, col, 0.8);
  ctx.textAlign = 'center'; ctx.textBaseline = 'middle'; ctx.fillStyle = C.white;
  ctx.fillText(name, 0, 3);
  ctx.font = font(32, 800, UI); ctx.lineJoin = 'round'; ctx.lineWidth = 9; ctx.strokeStyle = C.ink; ctx.fillStyle = col;
  ctx.strokeText(rarity, 0, -h / 2 - 24); ctx.fillText(rarity, 0, -h / 2 - 24);
  ctx.restore();
}

const GOLDTXT = '#FFD23F';
// 56-64 the Silvester event: title and tags over the animals, then the egg and the code
function silvester(ctx, u, shot) {
  const cx = W / 2;
  scrim(ctx, 0.42, u >= 60 ? 0.55 : 0.2);
  if (u < 60) {
    slam(ctx, 'SILVESTER', cx, 330, 186, u, 56.02, { exit: 59.7, stagger: 0.03, color: GOLDTXT });
    const k = springU(u, 56.45, SPRING.bouncy) * (1 - E.inBack(prog(u, 59.55, 59.85)));
    if (k > 0) {
      ctx.save(); ctx.translate(cx, 448); ctx.rotate(-0.04); ctx.scale(k, k);
      pill(ctx, 0, 0, 380, 100, GOLDTXT, 0.78);
      ctx.font = font(62, 800, UI); ctx.textAlign = 'center'; ctx.textBaseline = 'middle'; ctx.fillStyle = GOLDTXT;
      ctx.fillText('EVENT', 0, 3);
      ctx.restore();
    }
    for (const [name, rar, col, P, u0] of shot.tags || []) tag(ctx, name, rar, col, project(shot.set, P), u, u0, 59.65);
    return;
  }
  slam(ctx, 'FEUERWERK-EI', cx, 318, 150, u, 60.02, { exit: 63.7, stagger: 0.025, color: GOLDTXT });
  badge(ctx, 'NEU!', cx + 318, 196, 54, springU(u, 60.5, SPRING.bouncy) * (1 - E.inBack(prog(u, 63.55, 63.85))), -0.14);
  const kc = springU(u, 61, SPRING.bouncy) * (1 - E.inBack(prog(u, 63.6, 63.9)));
  if (kc > 0) {
    ctx.save(); ctx.translate(cx, 1188); ctx.scale(kc, kc);
    ctx.font = font(46, 800, UI); ctx.textAlign = 'center'; ctx.lineJoin = 'round';
    ctx.lineWidth = 11; ctx.strokeStyle = C.ink; ctx.fillStyle = C.white;
    ctx.strokeText('CODE', 0, -104); ctx.fillText('CODE', 0, -104);
    ctx.shadowColor = GOLDTXT; ctx.shadowBlur = 36 * (1 - prog(u, 61, 62.5));
    pill(ctx, 0, 0, 900, 150, GOLDTXT, 0.82);
    ctx.shadowColor = 'transparent';
    ctx.font = font(94, 800, UI); ctx.textBaseline = 'middle'; ctx.fillStyle = GOLDTXT;
    ctx.fillText('SILVESTER2026', 0, 5);
    ctx.restore();
  }
  slam(ctx, '200 GEMS GRATIS', cx, 1372, 84, u, 61.5, { exit: 63.7, family: UI, weight: 800, track: 0.02, from: 'up', stagger: 0.015, color: C.white });
  badge(ctx, 'NUR BIS 4. JANUAR', cx, 1478, 44, springU(u, 62.5, SPRING.bouncy) * (1 - E.inBack(prog(u, 63.55, 63.85))), 0.04);
}

// the end card: the challenge, icon, title, a pulsing call to action
function endCard(ctx, u, IMG) {
  scrim(ctx, 0.55, 0.6);
  ctx.fillStyle = 'rgba(8,20,48,0.18)'; ctx.fillRect(0, 0, W, H);
  const cx = W / 2;
  slam(ctx, 'WIE WEIT', cx, 345, 112, u, 64.15, { stagger: 0.025, color: C.cream });
  slam(ctx, 'SCHAFFST DU ES?', cx, 445, 84, u, 64.35, { stagger: 0.02, color: C.cream });
  const k = springU(u, 64.55, SPRING.bouncy);
  if (k > 0 && IMG.icon) {
    const s = 270 * k, y = 640;
    ctx.save();
    ctx.translate(cx, y); ctx.rotate((1 - k) * 0.4 + 0.03 * Math.sin(u * 1.2));
    ctx.shadowColor = 'rgba(0,0,0,0.45)'; ctx.shadowBlur = 40; ctx.shadowOffsetY = 14;
    M.rrect(ctx, -s / 2 - 10, -s / 2 - 10, s + 20, s + 20, s * 0.22 + 8);
    ctx.fillStyle = C.white; ctx.fill();
    ctx.shadowColor = 'transparent';
    M.rrect(ctx, -s / 2, -s / 2, s, s, s * 0.22); ctx.clip();
    ctx.drawImage(IMG.icon, -s / 2, -s / 2, s, s);
    ctx.restore();
  }
  slam(ctx, 'WIRF EIN EI', cx, 950, 140, u, 64.8, { stagger: 0.035 });
  slam(ctx, 'ÜBER DEN OZEAN', cx, 1085, 118, u, 65.2, { stagger: 0.035 });
  slam(ctx, 'FÜR TIERE!', cx, 1240, 150, u, 65.6, { stagger: 0.035, color: C.accent });
  const kc = springU(u, 66.5, SPRING.bouncy);
  if (kc > 0) {
    const pulse = u > 67 ? 1 + 0.05 * Math.exp(-((u - 67) % 1) * 5) : 1; // punches on every beat
    ctx.save();
    ctx.translate(cx, 1392); ctx.scale(kc * pulse, kc * pulse);
    ctx.font = font(52, 800, UI);
    const str = 'JETZT AUF ROBLOX SPIELEN';
    const w = ctx.measureText(str).width + 110, h = 118;
    ctx.shadowColor = 'rgba(0,0,0,0.4)'; ctx.shadowBlur = 24; ctx.shadowOffsetY = 8;
    M.rrect(ctx, -w / 2, -h / 2, w, h, h / 2); ctx.fillStyle = C.accent; ctx.fill();
    ctx.shadowColor = 'transparent';
    ctx.save(); ctx.clip(); // a shine sweeps across every two beats
    const sp = ((u - 67) % 2) / 0.7;
    if (u > 67 && sp < 1) {
      const x = lerp(-w / 2 - 120, w / 2 + 120, sp);
      const g = ctx.createLinearGradient(x - 90, 0, x + 90, 0);
      g.addColorStop(0, 'rgba(255,255,255,0)'); g.addColorStop(0.5, 'rgba(255,255,255,0.55)'); g.addColorStop(1, 'rgba(255,255,255,0)');
      ctx.fillStyle = g; ctx.fillRect(-w / 2, -h / 2, w, h);
    }
    ctx.restore();
    ctx.lineWidth = 7; ctx.strokeStyle = C.white; ctx.stroke();
    ctx.fillStyle = C.white; ctx.textAlign = 'center'; ctx.textBaseline = 'middle';
    ctx.fillText(str, 0, 3);
    ctx.restore();
  }
}

// ---------------------------------------------------------------- draw (viral clock -> trailer clock)
function draw(ctx, uv, tv, IMG) {
  const u = uv + SHIFT, t = tv + SHIFT * M.GRID.period;
  ctx.fillStyle = '#000'; ctx.fillRect(0, 0, W, H);
  const shot = pickShot(u);
  ctx.save();
  M.zoomAbout(ctx, 1.035, W / 2, H / 2); // 3.5 % of headroom so the shakes never show an edge
  for (const [b, amp] of [[24, 26], [32, 14], [36, 24], [56, 16], [60, 8], [64, 12]]) M.shake(ctx, u, b, amp, 3 + b, 0.18);
  render(ctx, shot, t, u);
  if (u >= 55.45 && u < 56) { // the galaxy portal opens onto the Silvester night (iris)
    const W0 = S.worlds[3];
    const [px, py] = project(W0.set, W0.P.clone().add(V([0, 2.5, 0])));
    const r = lerp(20, 2300, E.inCubic(prog(u, 55.45, 56)));
    const next = shotSilvester(u);
    ctx.save();
    ctx.beginPath(); ctx.arc(px, py, r, 0, TAU); ctx.clip();
    G.renderSet(ctx, next.set, t, u, next.o);
    ctx.restore();
    ctx.save(); ctx.strokeStyle = 'rgba(255,210,63,0.9)'; ctx.lineWidth = 18; ctx.beginPath(); ctx.arc(px, py, r, 0, TAU); ctx.stroke(); ctx.restore();
  }
  ctx.restore();
  overlay(ctx, u, shot, IMG);
  if (u >= 64) endCard(ctx, u, IMG);
  flash(ctx, u, 36, 0.4, '255,255,255', 0.6);
  flash(ctx, u, 64, 0.3, '255,255,255', 0.55);
}

// ---------------------------------------------------------------- post: punches, RGB split, glitch, grain
const PUNCH = [[21, 0.03], [22, 0.035], [23, 0.045], [24, 0.09], [32, 0.04], [33, 0.03], [34, 0.035], [35, 0.04], [36, 0.08], [44, 0.03], [48, 0.045], [50, 0.045], [52, 0.045], [54, 0.045],
  [56, 0.07], [58, 0.03], [60, 0.05], [61, 0.03], [62, 0.03], [64, 0.05]];
const SPLIT = [[24, 16, 0.55], [32, 8, 0.3], [36, 18, 0.6], [48, 10, 0.3], [50, 10, 0.3], [52, 10, 0.3], [54, 10, 0.3], [56, 14, 0.45], [60, 8, 0.3], [64, 10, 0.35]];
const GLITCH = [50, 52, 54];
let GRAIN = null;
function grainTile() {
  if (GRAIN) return GRAIN;
  const c = document.createElement('canvas'); c.width = c.height = 256;
  const g = c.getContext('2d'), im = g.createImageData(256, 256), rnd = M.mulberry32(77);
  for (let i = 0; i < im.data.length; i += 4) { const v = 128 + (rnd() - 0.5) * 120; im.data[i] = im.data[i + 1] = im.data[i + 2] = v; im.data[i + 3] = 255; }
  g.putImageData(im, 0, 0);
  return (GRAIN = c);
}
function post(ctx, uv, tv) {
  const u = uv + SHIFT;
  let s = 1;
  for (const [b, amp] of PUNCH) if (u >= b) s += amp * Math.exp(-(u - b) * 7);
  if (s > 1.002) ctx.drawImage(ctx.canvas, 0, 0, W, H, W / 2 - (W * s) / 2, H / 2 - (H * s) / 2, W * s, H * s);
  let d = 0;
  for (const [b, amp, len] of SPLIT) if (u >= b && u < b + len) d += amp * (1 - (u - b) / len) ** 2;
  const gl = GLITCH.find((b) => u >= b && u < b + 0.22);
  if (d >= 1 || gl !== undefined) {
    const img = ctx.getImageData(0, 0, W, H), src = new Uint8ClampedArray(img.data), dst = img.data;
    const dx = Math.round(d), seed = Math.floor(u * 24);
    for (let y = 0; y < H; y++) {
      let off = 0;
      if (gl !== undefined) {
        const band = Math.floor(y / 72), r = M.hash01(band, seed);
        if (r > 0.72) off = Math.round((r - 0.72) * 520 * (M.hash01(band, seed + 5) > 0.5 ? 1 : -1));
      }
      const row = y * W * 4;
      for (let x = 0; x < W; x++) {
        const i = row + x * 4, xs = x - off;
        dst[i] = src[row + Math.min(W - 1, Math.max(0, xs + dx)) * 4];
        dst[i + 1] = src[row + Math.min(W - 1, Math.max(0, xs)) * 4 + 1];
        dst[i + 2] = src[row + Math.min(W - 1, Math.max(0, xs - dx)) * 4 + 2];
      }
    }
    ctx.putImageData(img, 0, 0);
  }
  ctx.save();
  const f = Math.floor(tv * 60);
  ctx.translate(-Math.floor(M.hash01(f, 3) * 256), -Math.floor(M.hash01(f, 4) * 256));
  ctx.globalCompositeOperation = 'overlay'; ctx.globalAlpha = 0.07;
  ctx.fillStyle = ctx.createPattern(grainTile(), 'repeat'); ctx.fillRect(0, 0, W + 256, H + 256);
  ctx.restore();
  vignette(ctx, 0.22);
}

M.film({
  fonts: ['400 100px Display', '800 40px UI'],
  images: { icon: 'assets/icon.png' },
  hits: VHITS,
  samples: (t) => 5,
  init: async () => { await init(); },
  draw,
  post,
});
