// LOOKDEV (temporary): stills of the real game models, to check the 3-D look before the shot list.
import * as M from './lib/motion.js';
import * as G from './lib/gl.js';
import { THREE } from './lib/gl.js';
import * as RB from './sets/roblox.js';
import { worldSet } from './sets/world.js';

const IDS = ['tropical', 'frozen', 'jungle', 'volcano', 'sky', 'galaxy'];
const S = {};
let MODELS = null, HATCH = null;

M.film({
  fonts: ['80px Display', '800 40px UI'],
  async init() {
    await G.initGL();
    G.R.toneMapping = THREE.NeutralToneMapping;
    const worlds = await Promise.all(IDS.map((id) => fetch(`assets/models/world_${id}.json`).then((r) => r.json())));
    MODELS = await fetch('assets/models/models.json').then((r) => r.json());
    const h = await fetch('assets/models/hatch_egg_strand.json').then((r) => r.json());
    worlds.forEach((w) => { S[w.id] = worldSet(w); });
    HATCH = RB.hatchTimeline(h);
    const W0 = S.tropical.world;
    HATCH.group.position.set(W0.catapult.root.p[0], 0, 420);
    S.tropical.scene.add(HATCH.group);
    const eggEntry = MODELS.find((m) => m.id === 'egg_strand');
    S.egg = RB.model(eggEntry);
    S.egg.scale.setScalar(0.8);
    S.tropical.scene.add(S.egg);
  },
  draw(ctx, u, t) {
    const k = Math.floor(t + 0.001);
    const id = k <= 3 ? 'tropical' : IDS[Math.min(5, k - 3)];
    const set = S[id];
    const w = set.world, c = w.catapult.root.p, I = w.island;
    let o;
    if (k === 0) o = { cam: [I.cx + 70, 55, I.cz + 95], at: [I.cx, 4, I.cz + 8], shadow: [I.cx, 0, I.cz + 10, 70], arm: w.catapult.rest };
    else if (k === 1) { const a = w.catapult.rest - (w.catapult.fire - w.catapult.rest) * 0.12; const sp = set.island.slotAt(a); S.egg.position.copy(sp); o = { cam: [c[0] + 13, c[1] + 6, c[2] + 6], at: [c[0], c[1] + 4, c[2] - 3], shadow: [c[0], 0, c[2], 25], arm: a }; }
    else if (k === 2) o = { cam: [c[0] - 14, 60, 260], at: [c[0], 30, 520], shadow: [c[0], 0, 400, 60] };
    else if (k === 3) { HATCH.at(HATCH.burstAt + 0.4); o = { cam: [c[0] + 16, 9, 420 - 22], at: [c[0], 4, 420], shadow: [c[0], 0, 420, 15] }; }
    else o = { cam: [I.cx + 60, 40, I.cz + 110], at: [I.cx, 4, I.cz + 20], shadow: [I.cx, 0, I.cz + 10, 75], arm: w.catapult.rest };
    G.renderSet(ctx, set, t, u, o);
    ctx.fillStyle = '#fff'; ctx.font = '80px Display'; ctx.fillText(`${id} ${k}`, 80, 200);
  },
});
