// fireworks.js: rockets that rise out of the sea and burst over it, as a pure function of time.
// The same three kinds as the game's Fireworks controller (src/client/Controllers/Fireworks.luau):
// a two-colour peony, a tilted ring and a golden willow, with a rising gold spark trail and a light
// flash. Each burst is seeded; every spark's position is closed-form (drag + gravity) in its age.
import { THREE } from '../lib/gl.js';
import * as M from '../lib/motion.js';

export const COLORS = ['#FFD23F', '#FF5AB4', '#5ADCFF', '#78FF8C', '#B478FF', '#FF5050', '#FFFFFF'];
const GOLD = new THREE.Color('#FFC850');
const KINDS = {
  peony: { n: 110, speed: [40, 62], life: [1.3, 2.1], g: -12, drag: 2.2, size: 3.2 },
  ring: { n: 80, speed: [48, 52], life: [1.4, 1.9], g: -8, drag: 2.2, size: 3.0 },
  willow: { n: 90, speed: [28, 40], life: [2.4, 3.2], g: -22, drag: 2.2, size: 2.8 },
};
const TRAIL = [0, 0.035, 0.07, 0.11]; // a short streak behind every spark

const vert = `
  attribute float aSize; attribute vec3 aColor; varying vec3 vColor; uniform float uScale;
  void main(){ vColor = aColor; vec4 mv = modelViewMatrix * vec4(position, 1.0);
    gl_PointSize = aSize * uScale / max(1.0, -mv.z); gl_Position = projectionMatrix * mv; }`;
const frag = `
  varying vec3 vColor;
  void main(){ vec2 c = gl_PointCoord - 0.5; float d = length(c) * 2.0; if (d > 1.0) discard;
    float a = pow(1.0 - d, 1.6); gl_FragColor = vec4(vColor * a, 1.0); }`;

// bursts: [{ at: seconds of the burst, pos: Vector3, kind, colors: [hex, hex], rise: seconds, tilt }]
export function fireworks(bursts, { lights = 2 } = {}) {
  const max = bursts.reduce((s, b) => s + (KINDS[b.kind || 'peony'].n + 1) * TRAIL.length, 0) + bursts.length * 6;
  const pos = new Float32Array(max * 3), col = new Float32Array(max * 3), size = new Float32Array(max);
  const geo = new THREE.BufferGeometry();
  geo.setAttribute('position', new THREE.BufferAttribute(pos, 3));
  geo.setAttribute('aColor', new THREE.BufferAttribute(col, 3));
  geo.setAttribute('aSize', new THREE.BufferAttribute(size, 1));
  const mat = new THREE.ShaderMaterial({
    vertexShader: vert, fragmentShader: frag, uniforms: { uScale: { value: 300 } },
    transparent: true, depthWrite: false, blending: THREE.AdditiveBlending, toneMapped: false, fog: false,
  });
  const points = new THREE.Points(geo, mat);
  points.frustumCulled = false;
  const group = new THREE.Group();
  group.add(points);
  const flashes = [];
  for (let i = 0; i < lights; i++) {
    const L = new THREE.PointLight(0xffffff, 0, 520, 1.2);
    group.add(L);
    flashes.push(L);
  }
  // seeded spark directions and speeds per burst
  const plan = bursts.map((b, bi) => {
    const K = KINDS[b.kind || 'peony'];
    const rnd = M.mulberry32(9001 + bi * 131);
    const tilt = new THREE.Matrix4().makeRotationFromEuler(new THREE.Euler(b.tilt ?? (rnd() - 0.5) * 1.2, rnd() * 6.28, (rnd() - 0.5) * 0.6));
    const sparks = [];
    for (let i = 0; i < K.n; i++) {
      let d;
      if (b.kind === 'ring') {
        const a = (i / K.n) * Math.PI * 2;
        d = new THREE.Vector3(Math.cos(a), (rnd() - 0.5) * 0.06, Math.sin(a)).applyMatrix4(tilt).normalize();
      } else {
        const z = rnd() * 2 - 1, a = rnd() * Math.PI * 2, r = Math.sqrt(1 - z * z);
        d = new THREE.Vector3(r * Math.cos(a), z, r * Math.sin(a));
      }
      const sp = M.lerp(K.speed[0], K.speed[1], rnd()) * (b.scale || 1);
      sparks.push({ d, sp, life: M.lerp(K.life[0], K.life[1], rnd()), mix: rnd(), tw: rnd() * 6.28 });
    }
    const colors = (b.colors || [COLORS[bi % COLORS.length], COLORS[(bi * 3 + 1) % COLORS.length]]).map((h) => new THREE.Color(h));
    if (b.kind === 'willow') colors.splice(0, 2, GOLD.clone(), new THREE.Color('#FF9628'));
    return { b, K, sparks, colors };
  });
  const c = new THREE.Color();
  // t: seconds; glh: the GL canvas height in pixels (point sizes are world units)
  function update(t, camera, glh = 1536) {
    if (camera) mat.uniforms.uScale.value = glh / (2 * Math.tan((camera.fov * Math.PI) / 360));
    let n = 0;
    const put = (x, y, z, color, s, a) => {
      pos[n * 3] = x; pos[n * 3 + 1] = y; pos[n * 3 + 2] = z;
      col[n * 3] = color.r * a; col[n * 3 + 1] = color.g * a; col[n * 3 + 2] = color.b * a;
      size[n] = s; n++;
    };
    const lit = [];
    for (const P of plan) {
      const { b, K, sparks, colors } = P;
      const T = t - b.at;
      const rise = b.rise ?? 1.1;
      if (T < -rise || T > 3.4) continue;
      if (T < 0) { // the rocket: gold head with a falling spark trail
        const k = 1 + T / rise;
        for (let j = 0; j < 6; j++) {
          const kj = Math.max(0, k - j * 0.035), ej = 1 - (1 - kj) ** 2;
          put(b.pos.x + Math.sin(kj * 9 + b.at) * 0.6, b.pos.y * ej, b.pos.z, GOLD, j === 0 ? 2.6 : 2.0 - j * 0.25, j === 0 ? 1.2 : 0.8 - j * 0.12);
        }
        continue;
      }
      lit.push({ b, T, color: colors[0] });
      const fall = (s, life, tt) => {
        const k = (1 - Math.exp(-K.drag * tt)) / K.drag;
        return [s * k, 0.5 * K.g * tt * tt];
      };
      for (const s of sparks) {
        if (T > s.life) continue;
        c.copy(colors[0]).lerp(colors[1], s.mix);
        for (let j = 0; j < TRAIL.length; j++) {
          const tt = T - TRAIL[j];
          if (tt < 0) break;
          const [r, dy] = fall(s.sp, s.life, tt);
          const age = tt / s.life;
          const a = (j === 0 ? 1 : 0.55 - j * 0.12) * (1 - age ** 2) * (0.75 + 0.25 * Math.sin(tt * 30 + s.tw));
          put(b.pos.x + s.d.x * r, b.pos.y + s.d.y * r + dy, b.pos.z + s.d.z * r, c, K.size * (1 - 0.5 * age) * (j ? 0.8 : 1), Math.max(0, a));
        }
      }
      if (T < 0.12) put(b.pos.x, b.pos.y, b.pos.z, new THREE.Color('#FFFFFF'), 14 * (1 - T / 0.12), 1.4); // the flash core
    }
    for (let i = n; i < max; i++) size[i] = 0;
    geo.setDrawRange(0, n);
    geo.attributes.position.needsUpdate = true;
    geo.attributes.aColor.needsUpdate = true;
    geo.attributes.aSize.needsUpdate = true;
    // the newest bursts light the scene for a moment
    const recent = lit.filter((l) => l.T < 1.0).sort((x, y) => x.T - y.T);
    flashes.forEach((L, i) => {
      const l = recent[i];
      if (!l) { L.intensity = 0; return; }
      L.position.copy(l.b.pos);
      L.color.copy(l.color);
      L.intensity = 2500 * Math.exp(-l.T * 4.5);
    });
    return lit;
  }
  return { group, update };
}
