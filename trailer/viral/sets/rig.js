// rig.js: the game's AnimalRig (src/shared/Visual/AnimalRig.luau) in three.js.
// An exported animal (models.json: named parts in model space) becomes a group whose wings flap,
// tails wag, ears twitch, tentacles sway and eyes blink, while the body breathes, jumps for joy,
// hops, waddles, trots or floats in the style of its kind. Same groups, hinges and formulas as the
// game; a pure function of time (the blinks come from a seeded schedule instead of Random).
import { THREE } from '../lib/gl.js';
import * as RB from './roblox.js';
import * as M from '../lib/motion.js';

const GROUP = {
  Wing: 'wing', Tail: 'tail', TailTip: 'tail', TailFin: 'tail', Fluke: 'tail', Feather: 'tail',
  Ear: 'ear', EarIn: 'ear', Tentacle: 'tentacle', TentacleTip: 'tentacle', SideFin: 'fin',
};
const STYLE = {
  quadruped: 'trot', dragon: 'trot', biped: 'waddle', bird: 'hop', fish: 'swim', jelly: 'float', spirit: 'float',
  octopus: 'float', snake: 'slither', crab: 'scuttle', turtle: 'trot', seal: 'waddle', frog: 'hop',
};

const ID9 = [1, 0, 0, 0, 1, 0, 0, 0, 1];
const _e = new THREE.Euler(0, 0, 0, 'XYZ');
// CFrame.Angles(rx, ry, rz) = Rx * Ry * Rz, as three's 'XYZ' Euler order
const angles = (rx, ry, rz, out = new THREE.Matrix4()) => out.makeRotationFromEuler(_e.set(rx, ry, rz, 'XYZ'));
const translate = (x, y, z, out = new THREE.Matrix4()) => out.makeTranslation(x, y, z);

// CFrame.new(h) * rot * CFrame.new(-h) * off
function around(h, rot, off, out) {
  const a = translate(h.x, h.y, h.z), b = translate(-h.x, -h.y, -h.z);
  return out.copy(a).multiply(rot).multiply(b).multiply(off);
}

// Body motion relative to the base (AnimalRig.body)
function body(style, S, p, moving, out) {
  const T = new THREE.Matrix4(), R = new THREE.Matrix4();
  const sin = Math.sin, abs = Math.abs;
  if (moving) {
    if (style === 'hop') return out.copy(translate(0, abs(sin(p * 9)) * 0.7 * S, 0, T)).multiply(angles(-0.12, 0, 0, R));
    if (style === 'waddle') return out.copy(translate(0, abs(sin(p * 8)) * 0.25 * S, 0, T)).multiply(angles(0, 0, sin(p * 8) * 0.14, R));
    if (style === 'swim' || style === 'float') {
      return out.copy(translate(0, 0.6 * S + sin(p * 3) * 0.25 * S, 0, T)).multiply(angles(-0.1, sin(p * 3) * 0.12, sin(p * 3) * 0.1, R));
    }
    if (style === 'slither') return out.copy(angles(0, sin(p * 7) * 0.3, 0, R));
    if (style === 'scuttle') return out.copy(translate(sin(p * 14) * 0.08 * S, abs(sin(p * 14)) * 0.12 * S, 0, T));
    return out.copy(translate(0, abs(sin(p * 10)) * 0.38 * S, 0, T)).multiply(angles(sin(p * 10) * 0.07, 0, 0, R));
  }
  if (style === 'swim' || style === 'float') {
    return out.copy(translate(0, 0.35 * S + sin(p * 1.7) * 0.28 * S, 0, T))
      .multiply(angles(sin(p * 1.1) * 0.06, sin(p * 0.6) * 0.35, sin(p * 1.7) * 0.06, R));
  }
  // standing: breathe, now and then a jump for joy, look around
  const cycle = (((p * 0.9) % 7) + 7) % 7;
  const jump = cycle < 0.45 ? sin((cycle / 0.45) * Math.PI) * 0.55 * S : 0;
  const breathe = sin(p * 2.4) * 0.03 * S;
  const look = sin(p * 0.55) * 0.35;
  if (style === 'slither') return out.copy(angles(0, look + sin(p * 2) * 0.08, 0, R));
  return out.copy(translate(0, breathe + jump, 0, T)).multiply(angles(0, look, 0, R));
}

// A part's geometry at its own origin (size baked in), so its pose can be set per frame
function partMesh(p) {
  return RB.merged([{ ...p, p: [0, 0, 0], r: ID9 }], { shadows: true });
}

// entry: a models.json animal. o.phase: where in its cycles it starts (the game derives it from the
// pivot's world position); o.seed: the blink schedule
export function animal(entry, { phase = 0, seed = 1, hover = entry.hover } = {}) {
  const S = entry.scale || 1;
  let style = STYLE[entry.type] || 'trot';
  if (hover && style !== 'swim') style = 'float';
  const inv = RB.cframe(entry.pivot).invert();
  const group = new THREE.Group();
  const root = new THREE.Group(); // static parts ride on the body
  root.matrixAutoUpdate = false;
  group.add(root);
  const staticParts = [];
  const live = []; // { mesh, off, g, hinge, side, phase, eye, shine }
  let tailMinZ = Infinity, tailY = 0, tailN = 0, tentTop = -Infinity;
  for (const p of entry.parts) {
    const off = inv.clone().multiply(RB.cframe({ p: p.p, r: p.r }));
    const pos = new THREE.Vector3().setFromMatrixPosition(off);
    const g = GROUP[p.n] || 'static';
    const eye = p.n === 'Eye' && p.s === 'ellipsoid';
    const shine = p.n === 'Shine';
    if (g === 'static' && !eye && !shine) { staticParts.push(p); continue; }
    const mesh = partMesh(p);
    mesh.matrixAutoUpdate = false;
    group.add(mesh);
    live.push({ mesh, off, pos, g, eye, shine, side: pos.x >= 0 ? 1 : -1, phase: Math.atan2(pos.z, pos.x), size: p.z });
    if (g === 'tail') { tailMinZ = Math.min(tailMinZ, pos.z); tailY += pos.y; tailN++; }
    else if (g === 'tentacle') tentTop = Math.max(tentTop, pos.y);
  }
  root.add(RB.merged(staticParts, { base: inv }));
  const tailHinge = new THREE.Vector3(0, tailN > 0 ? tailY / tailN : 0, tailMinZ - 0.35 * S);
  const tentHinge = new THREE.Vector3(0, tentTop + 0.5 * S, 0);
  for (const L of live) {
    if (L.g === 'wing' || L.g === 'fin') L.hinge = new THREE.Vector3(L.side * 0.35 * S, L.pos.y, L.pos.z);
    else if (L.g === 'tail') L.hinge = tailHinge;
    else if (L.g === 'ear') L.hinge = L.pos.clone().sub(new THREE.Vector3(0, 0.18 * S, 0));
    else if (L.g === 'tentacle') L.hinge = tentHinge;
    else L.hinge = L.pos;
  }
  // seeded blinks: the first within 0-2 s, then every 2.2-5.7 s, each 0.13 s long (AnimalRig)
  const blinks = [];
  const rnd = M.mulberry32(seed * 7919 + 13);
  for (let t = rnd() * 2; t < 120; t += 0.13 + 2.2 + rnd() * 3.5) blinks.push(t);
  const blinking = (t) => blinks.some((b) => t >= b && t < b + 0.13);

  const bodyM = new THREE.Matrix4(), rootM = new THREE.Matrix4(); // the group itself carries the placement
  const rot = new THREE.Matrix4(), loc = new THREE.Matrix4(), squash = new THREE.Matrix4();
  const axis = new THREE.Vector3();
  // t: seconds; moving: the running cycle; o.details: false = body motion only
  function update(t, moving = false, { details = true } = {}) {
    const p = t + phase;
    body(style, S, p, moving, bodyM);
    rootM.copy(bodyM);
    root.matrix.copy(rootM);
    root.matrixWorldNeedsUpdate = true;
    const flapSpeed = moving ? 16 : 3;
    const flapAmp = moving ? 0.55 : style === 'hop' ? 0.12 : 0.2;
    const wag = Math.sin(p * (moving ? 9 : 3)) * (style === 'swim' ? 0.35 : 0.3);
    const twitch = Math.max(0, Math.sin(p * 0.8) - 0.92) * 6;
    const shut = details && blinking(t);
    for (const L of live) {
      let local = L.off;
      if (details && L.g !== 'static') {
        if (L.g === 'wing') local = around(L.hinge, angles(0, 0, L.side * Math.sin(p * flapSpeed) * flapAmp, rot), L.off, loc);
        else if (L.g === 'fin') local = around(L.hinge, angles(0, 0, L.side * Math.sin(p * 6) * 0.25, rot), L.off, loc);
        else if (L.g === 'tail') local = around(L.hinge, angles(0, wag, 0, rot), L.off, loc);
        else if (L.g === 'ear') local = around(L.hinge, angles(0, 0, -L.side * twitch * 0.3, rot), L.off, loc);
        else if (L.g === 'tentacle') {
          const a = L.phase, sway = Math.sin(p * 2.2 + a * 2) * 0.14;
          axis.set(-Math.sin(a), 0, Math.cos(a)).normalize();
          local = around(L.hinge, rot.makeRotationAxis(axis, sway), L.off, loc);
        }
      }
      L.mesh.matrix.copy(rootM).multiply(local);
      if (L.eye && shut) L.mesh.matrix.multiply(squash.makeScale(1, 0.12, 1));
      if (L.shine) L.mesh.visible = !shut;
      L.mesh.matrixWorldNeedsUpdate = true;
    }
  }
  update(0);
  return { group, update, style, scale: S, entry };
}
