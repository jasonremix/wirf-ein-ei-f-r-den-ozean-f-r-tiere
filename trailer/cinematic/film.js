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

const { W, H, E, prog, lerp, clamp, springU, SPRING, wobble, font, layout, kf } = M;

// ---------------------------------------------------------------- brand
const C = { white: '#FFFFFF', ink: '#13203F', accent: '#FF8A3D', divine: '#7FFFF4', cream: '#FFF4D6' };
const DISPLAY = 'Display', UI = 'UI';

// ---------------------------------------------------------------- hits: [beat, label, sfx, opts]
const HITS = [
  [0, 'hook: WIRF EIN EI', 'impact'],
  [0.7, 'egg flies past', 'whoosh', { len: 0.55, from: 500, to: 2600 }],
  [4, 'ÜBER DEN OZEAN', 'thud'],
  [7.75, 'tilt into the sky', 'whoosh', { len: 0.45, from: 2400, to: 500 }],
  [8, 'island', 'thud', { pitch: 60, to: 38 }],
  [8.5, 'BAU DEINE INSEL', 'pop', { pitch: 'A5' }],
  [12, 'catapult', 'thud'],
  [12.5, 'WÄHLE DEIN EI', 'pop', { pitch: 'D6' }],
  [16, 'ZIELEN', 'click'],
  [17, 'creak', 'tok', { pitch: 'D3' }],
  [18, 'creak', 'tok', { pitch: 'E3' }],
  [19, 'creak', 'tok', { pitch: 'F3' }],
  [20, 'SPANNEN', 'click'],
  [21, 'creak', 'tok', { pitch: 'G3' }],
  [22, 'creak', 'tok', { pitch: 'A3' }],
  [24, 'LAUNCH', 'impact'],
  [24.15, 'egg leaves', 'whoosh', { len: 0.7, from: 300, to: 2800 }],
  [28, 'JE WEITER, DESTO MEHR GLÜCK', 'pop', { pitch: 'A5' }],
  [32, 'splash', 'impact'],
  [32.05, 'splash spray', 'whoosh', { len: 0.5, from: 3000, to: 800 }],
  [33, 'crack', 'click'],
  [34, 'crack', 'click'],
  [35, 'crack', 'click'],
  [36, 'BURST', 'impact'],
  [36.3, 'FÜR TIERE!', 'pop', { pitch: 'D6' }],
  [40, 'SONNEN-PHÖNIX', 'bell', { pitch: 'D6' }],
  [41, 'NEU!', 'pop', { pitch: 'A5' }],
  [44.4, '78 TIERE', 'thud'],
  [48, 'world: Eiskönigreich', 'whoosh', { len: 0.3 }],
  [49, 'hatch', 'pop', { pitch: 'D6' }],
  [50, 'world: Himmelskönigreich', 'whoosh', { len: 0.3 }],
  [51, 'hatch', 'pop', { pitch: 'E6' }],
  [52, 'world: Vulkaninsel', 'whoosh', { len: 0.3 }],
  [53, 'hatch', 'pop', { pitch: 'F6' }],
  [54, 'world: Galaxie-Ozean', 'whoosh', { len: 0.3 }],
  [55, 'hatch', 'pop', { pitch: 'A6' }],
  [55.5, 'portal opens', 'swell'],
  [56, 'END CARD', 'impact'],
  [56.4, 'icon', 'bell', { pitch: 'A5' }],
  [58.5, 'JETZT AUF ROBLOX SPIELEN', 'pop', { pitch: 'D6' }],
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
  // the line-up: real animals standing in egg-shell cups on the water in front of the island
  const lineIds = ['trop_krabbe', 'ice_robbe', 'ice_eule', 'jun_tiger', 'vol_salamander', 'sky_schaf', 'sky_pegasus', 'gal_mondhase', 'gal_nebelfuchs'];
  S.line = new THREE.Group();
  S.lineItems = lineIds.map((id, i) => {
    const g = new THREE.Group();
    const cup = RB.cupFrom(hStrand, 4.6);
    const animal = RB.model(MODELS[id]);
    animal.scale.setScalar(1.6);
    animal.position.y = -0.55;
    animal.rotation.y = 0.5;
    g.add(cup, animal);
    g.position.set(X0 - 30 + i * 7.5, 0.55, 118 + (i % 2) * 2.5);
    S.line.add(g);
    return g;
  });
  T.scene.add(S.line);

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
  S.lineItems.forEach((g, i) => {
    const k = springU(u, 43.55 + i * 0.3, SPRING.bouncy);
    g.scale.setScalar(Math.max(0.001, k));
    g.position.y = 0.55 + 0.12 * Math.sin(u * 1.3 + i);
    g.rotation.y = 0.15 * Math.sin(u * 0.8 + i * 1.7);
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

function shotEnd(u) { // u 56-64: the island, quiet, under the title
  const I0 = I();
  const p = E.outCubic(prog(u, 55.5, 64));
  const cam = V([I0.cx + 112, 44, I0.cz + 176]).lerp(V([I0.cx + 90, 34, I0.cz + 146]), p);
  const at = V([I0.cx - 2, 2, I0.cz + 6]);
  tropStage({ load: true });
  poseLoaded(CAT.rest);
  return { set: S.trop, o: { cam: cam.toArray(), at: at.toArray(), fov: 44, arm: CAT.rest, shadow: [I0.cx, 0, I0.cz + 12, 70] } };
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
  return shotEnd(u);
}

// ---------------------------------------------------------------- 2-D layer per shot
function overlay(ctx, u, shot, IMG) {
  const cx = W / 2;
  // hook titles
  if (u < 8.2) {
    scrim(ctx, 0.35 * (1 - prog(u, 7.4, 8)), 0);
    slam(ctx, 'WIRF', cx, 470, 230, u, -0.12, { exit: 3.7 });
    slam(ctx, 'EIN EI', cx, 690, 230, u, 0.28, { exit: 3.75, color: C.accent });
    slam(ctx, 'ÜBER DEN', cx, 470, 170, u, 4.05, { exit: 7.45 });
    slam(ctx, 'OZEAN', cx, 690, 250, u, 4.3, { exit: 7.5, color: C.accent });
  }
  if (u >= 8 && u < 12.1) {
    scrim(ctx, 0.3, 0);
    slam(ctx, 'BAU DEINE', cx, 450, 150, u, 8.45, { exit: 11.7, from: 'up' });
    slam(ctx, 'INSEL', cx, 650, 230, u, 8.65, { exit: 11.75, color: C.accent });
  }
  if (u >= 12 && u < 16.1) {
    scrim(ctx, 0.3, 0);
    slam(ctx, 'WÄHLE DEIN', cx, 450, 140, u, 12.45, { exit: 15.7, from: 'up' });
    slam(ctx, 'EI', cx, 680, 280, u, 12.7, { exit: 15.75, color: C.accent });
  }
  if (u >= 16 && u < 24) {
    const dark = 0.25 + 0.5 * E.inQuad(prog(u, 22.6, 23.2));
    vignette(ctx, dark);
    scrim(ctx, 0.3, 0);
    slam(ctx, 'ZIELEN …', cx, 520, 170, u, 16.05, { exit: 19.75 });
    slam(ctx, 'SPANNEN …', cx, 520, 170, u, 20.05, { exit: 23.0, color: C.accent });
  }
  if (u >= 24 && u < 32) {
    const a = flightA(u);
    const m = u < LAUNCH ? 0 : metresAt(pathAt(a).z);
    const show = prog(u, 24.4, 24.9) * (1 - prog(u, 31.7, 32));
    if (show > 0) {
      scrim(ctx, 0.35 * show, 0);
      ctx.save(); ctx.globalAlpha = show;
      const k = springU(u, 24.4, SPRING.snappy);
      glyphCounter(ctx, `${Math.round(m)} m`, cx, 520, 250 * lerp(0.6, 1, k));
      const luck = distanceLuck(m);
      slam(ctx, `×${fmtNum(luck, 2)} GLÜCK`, cx, 660, 108, u, 24.6, { family: UI, weight: 800, track: 0.02, color: C.accent, stagger: 0 });
      ctx.restore();
      slam(ctx, 'JE WEITER,', cx, 1330, 96, u, 28, { exit: 31.6, from: 'up', stagger: 0.03 });
      slam(ctx, 'DESTO MEHR GLÜCK', cx, 1450, 96, u, 28.3, { exit: 31.65, from: 'up', stagger: 0.03, color: C.accent });
    }
  }
  if (u >= 32 && u < 36) {
    vignette(ctx, 0.35 + 0.25 * prog(u, 32, 36));
  }
  if (u >= 36 && u < 44.1) {
    const f = shot.focus ? project(shot.set, shot.focus) : [cx, H * 0.55];
    rays(ctx, f[0], f[1], u, 'rgba(127,255,244,0.5)', 0.32 * prog(u, 36.2, 37.5) * (1 - prog(u, 43.6, 44)));
    scrim(ctx, 0.38, 0);
    slam(ctx, 'FÜR', cx, 400, 170, u, 36.3, { exit: 39.45 });
    slam(ctx, 'TIERE!', cx, 620, 250, u, 36.5, { exit: 39.5, color: C.accent });
    slam(ctx, 'SONNEN-PHÖNIX', cx, 420, 124, u, 39.8, { exit: 43.7, stagger: 0.03 });
    slam(ctx, 'GÖTTLICH', cx, 550, 92, u, 40.5, { exit: 43.75, family: UI, weight: 800, track: 0.18, color: C.divine, from: 'up', stagger: 0.02 });
    const kb = springU(u, 41, SPRING.bouncy) * (1 - E.inBack(prog(u, 43.6, 43.9)));
    badge(ctx, 'NEU!', cx + 290, 300, 60, kb, -0.14);
  }
  if (u >= 44 && u < 48) {
    scrim(ctx, 0.4, 0);
    slam(ctx, '78', cx, 500, 330, u, 44.35, { exit: 47.7, color: C.accent });
    slam(ctx, 'TIERE ZU ENTDECKEN', cx, 640, 84, u, 44.7, { exit: 47.75, family: UI, weight: 800, track: 0.04, from: 'up', stagger: 0.02 });
  }
  if (u >= 48 && u < 56) {
    const i = Math.min(3, Math.floor((u - 48) / 2)), uc = WORLD_CUTS[i];
    scrim(ctx, 0.42, 0);
    slam(ctx, '6 WELTEN', cx, 420, 180, u, 48.05, { exit: 55.4, stagger: 0.03 });
    slam(ctx, WORLD_NAMES[i], cx, 560, 100, u, uc + 0.05, { exit: uc + 1.75, family: UI, weight: 800, track: 0.06, from: 'up', stagger: 0.015, color: [C.white, C.cream, C.accent, C.divine][i] });
  }
}

function glyphCounter(ctx, str, x, y, size) {
  const f = font(size, 400, DISPLAY);
  ctx.save();
  ctx.font = f; ctx.textAlign = 'center'; ctx.lineJoin = 'round';
  ctx.fillStyle = 'rgba(6,12,32,0.45)'; ctx.fillText(str, x + size * 0.015, y + size * 0.085);
  ctx.lineWidth = size * 0.15; ctx.strokeStyle = C.ink; ctx.strokeText(str, x, y);
  ctx.fillStyle = C.white; ctx.fillText(str, x, y);
  ctx.restore();
}

// the end card: icon, title, call to action
function endCard(ctx, u, IMG) {
  scrim(ctx, 0.55, 0.6);
  ctx.fillStyle = 'rgba(8,20,48,0.18)'; ctx.fillRect(0, 0, W, H);
  const cx = W / 2;
  const k = springU(u, 56.25, SPRING.bouncy);
  if (k > 0 && IMG.icon) {
    const s = 330 * k, y = 575;
    ctx.save();
    ctx.translate(cx, y); ctx.rotate((1 - k) * 0.4);
    ctx.shadowColor = 'rgba(0,0,0,0.45)'; ctx.shadowBlur = 40; ctx.shadowOffsetY = 14;
    M.rrect(ctx, -s / 2 - 10, -s / 2 - 10, s + 20, s + 20, s * 0.22 + 8);
    ctx.fillStyle = C.white; ctx.fill();
    ctx.shadowColor = 'transparent';
    M.rrect(ctx, -s / 2, -s / 2, s, s, s * 0.22); ctx.clip();
    ctx.drawImage(IMG.icon, -s / 2, -s / 2, s, s);
    ctx.restore();
  }
  slam(ctx, 'WIRF EIN EI', cx, 945, 150, u, 56.6, { stagger: 0.035 });
  slam(ctx, 'ÜBER DEN OZEAN', cx, 1090, 128, u, 57.0, { stagger: 0.035 });
  slam(ctx, 'FÜR TIERE!', cx, 1250, 160, u, 57.5, { stagger: 0.035, color: C.accent });
  // call to action
  const kc = springU(u, 58.5, SPRING.bouncy);
  if (kc > 0) {
    ctx.save();
    ctx.translate(cx, 1400); ctx.scale(kc, kc);
    const f = font(52, 800, UI); ctx.font = f;
    const str = 'JETZT AUF ROBLOX SPIELEN';
    const w = ctx.measureText(str).width + 110, h = 118;
    ctx.shadowColor = 'rgba(0,0,0,0.4)'; ctx.shadowBlur = 24; ctx.shadowOffsetY = 8;
    M.rrect(ctx, -w / 2, -h / 2, w, h, h / 2); ctx.fillStyle = C.accent; ctx.fill();
    ctx.shadowColor = 'transparent';
    ctx.lineWidth = 7; ctx.strokeStyle = C.white; ctx.stroke();
    ctx.fillStyle = C.white; ctx.textAlign = 'center'; ctx.textBaseline = 'middle';
    ctx.fillText(str, 0, 3);
    ctx.restore();
  }
}

// ---------------------------------------------------------------- draw
function draw(ctx, u, t, IMG) {
  ctx.fillStyle = '#000'; ctx.fillRect(0, 0, W, H);
  const shot = pickShot(u);
  render(ctx, shot, t, u);
  // the galaxy portal opens onto the end card (iris), then the end card holds
  if (u >= 55.45 && u < 56) {
    const W0 = S.worlds[3];
    const [px, py] = project(W0.set, W0.P.clone().add(V([0, 2.5, 0])));
    const r = lerp(20, 2300, E.inCubic(prog(u, 55.45, 56)));
    const end = shotEnd(u);
    ctx.save();
    ctx.beginPath(); ctx.arc(px, py, r, 0, Math.PI * 2); ctx.clip();
    G.renderSet(ctx, end.set, t, u, end.o);
    ctx.restore();
    ctx.save(); ctx.strokeStyle = 'rgba(255,79,139,0.9)'; ctx.lineWidth = 18; ctx.beginPath(); ctx.arc(px, py, r, 0, Math.PI * 2); ctx.stroke(); ctx.restore();
  }
  overlay(ctx, u, shot, IMG);
  if (u >= 55.45) endCard(ctx, u, IMG);
  // the two flashes: the burst and the end card
  flash(ctx, u, 36, 0.4, '255,255,255', 0.6);
  flash(ctx, u, 56, 0.3, '255,255,255', 0.55);
}

// grain + a hair of vignette after the motion-blur average (seeded per frame)
function post(ctx, u, t) {
  vignette(ctx, 0.22);
}

M.film({
  fonts: ['400 100px Display', '800 40px UI'],
  images: { icon: 'assets/icon.png' },
  hits: HITS,
  samples: (t) => 5,
  init: async () => { await init(); },
  draw,
  post,
});
