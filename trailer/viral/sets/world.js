// world.js: one of the game's six worlds as a three.js set. Sky, ocean and light come from the
// world's own config (Worlds.luau: ocean colours, atmosphere, clock time); the island, catapult,
// buoys, islets and props are the exported game parts (roblox.js).
import { THREE } from '../lib/gl.js';
import * as G from '../lib/gl.js';
import * as RB from './roblox.js';

const lin = (hex) => new THREE.Color(hex);

// ---------------------------------------------------------------- sky dome
function skyDome(look) {
  const mat = new THREE.ShaderMaterial({
    side: THREE.BackSide, depthWrite: false, fog: false,
    uniforms: {
      uHorizon: { value: lin(look.horizon) }, uZenith: { value: lin(look.zenith) }, uSunDir: { value: look.sunDir.clone() },
      uSunColor: { value: lin(look.sunColor) }, uStars: { value: look.stars ? 1 : 0 }, uGlow: { value: look.sunGlow ?? 1 },
    },
    vertexShader: `varying vec3 vDir; void main(){ vDir = normalize(position); vec4 p = modelViewMatrix*vec4(position,1.0); gl_Position = projectionMatrix*p; gl_Position.z = gl_Position.w; }`,
    fragmentShader: `
      uniform vec3 uHorizon, uZenith, uSunDir, uSunColor; uniform float uStars, uGlow; varying vec3 vDir;
      float hash(vec3 p){ p = fract(p*0.3183099+0.1); p *= 17.0; return fract(p.x*p.y*p.z*(p.x+p.y+p.z)); }
      void main(){
        vec3 d = normalize(vDir);
        float h = clamp(d.y, 0.0, 1.0);
        vec3 col = mix(uHorizon, uZenith, pow(h, 0.55));
        float s = max(dot(d, normalize(uSunDir)), 0.0);
        col += uSunColor * (pow(s, 900.0) * 6.0 + pow(s, 12.0) * 0.35 * uGlow);
        if (uStars > 0.5) {
          vec3 q = floor(d * 420.0);
          float st = step(0.9975, hash(q)) * smoothstep(0.0, 0.25, d.y);
          col += vec3(st) * (0.6 + 0.4 * hash(q + 3.1));
        }
        if (d.y < 0.0) col = uHorizon;
        gl_FragColor = vec4(col, 1.0);
        #include <tonemapping_fragment>
        #include <colorspace_fragment>
      }`,
  });
  const m = new THREE.Mesh(new THREE.SphereGeometry(6000, 32, 16), mat);
  m.frustumCulled = false;
  m.renderOrder = -10;
  return m;
}

// ---------------------------------------------------------------- ocean
function ocean(look) {
  const mat = new THREE.ShaderMaterial({
    uniforms: {
      uTime: { value: 0 }, uShallow: { value: lin(look.shallow) }, uDeep: { value: lin(look.deep) },
      uHorizon: { value: lin(look.horizon) }, uZenith: { value: lin(look.zenith) }, uSunDir: { value: look.sunDir.clone() },
      uSunColor: { value: lin(look.sunColor) }, uFog: { value: lin(look.fog) }, uFogFar: { value: look.fogFar },
      uGlow: { value: look.oceanGlow ?? 0 },
    },
    vertexShader: `varying vec3 vW; void main(){ vec4 w = modelMatrix*vec4(position,1.0); vW = w.xyz; gl_Position = projectionMatrix*viewMatrix*w; }`,
    fragmentShader: `
      uniform float uTime, uFogFar, uGlow; uniform vec3 uShallow, uDeep, uHorizon, uZenith, uSunDir, uSunColor, uFog; varying vec3 vW;
      // a handful of travelling waves: analytic slope, no textures
      vec2 slope(vec2 p, float t){
        vec2 g = vec2(0.0);
        const int N = 6;
        for (int i = 0; i < N; i++) {
          float fi = float(i);
          float a = fi * 2.399 + 0.7;
          vec2 dir = vec2(cos(a), sin(a));
          float k = 0.06 * pow(1.55, fi);
          float amp = 0.55 / pow(1.6, fi);
          float ph = dot(dir, p) * k + t * sqrt(9.8 * k) * 0.9;
          g += dir * k * amp * cos(ph);
        }
        return g;
      }
      float hash(vec2 p){ return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
      void main(){
        float dist = length(cameraPosition - vW);
        vec2 g = slope(vW.xz, uTime) * mix(1.0, 0.25, smoothstep(80.0, 900.0, dist));
        vec3 n = normalize(vec3(-g.x, 1.0, -g.y));
        vec3 V = normalize(cameraPosition - vW);
        float ndv = max(dot(n, V), 0.0);
        float fres = 0.03 + 0.97 * pow(1.0 - ndv, 5.0);
        vec3 R = reflect(-V, n);
        vec3 sky = mix(uHorizon, uZenith, pow(clamp(R.y, 0.0, 1.0), 0.6));
        vec3 body = mix(uShallow, uDeep, clamp(0.25 + 0.75 * (1.0 - ndv) + 0.4 * smoothstep(150.0, 1500.0, dist), 0.0, 1.0));
        vec3 col = mix(body, sky, fres * 0.75);
        // the sun on the water: a soft path plus pin-point sparkles (broad highlights read as foam)
        float sd = max(dot(R, normalize(uSunDir)), 0.0);
        col += uSunColor * (pow(sd, 60.0) * 0.16 + pow(sd, 2400.0) * 1.6);
        // glints: tiny sun sparkles on wave crests near the camera
        vec2 cell = floor(vW.xz * 2.4);
        float gl = step(0.993, hash(cell + floor(uTime * 6.0))) * pow(max(dot(R, normalize(uSunDir)), 0.0), 24.0);
        col += uSunColor * gl * 0.8 * (1.0 - smoothstep(20.0, 140.0, dist));
        col += uShallow * uGlow * (0.6 + 0.4 * sin(vW.x * 0.05 + uTime) * sin(vW.z * 0.04 - uTime * 0.7));
        col = mix(col, uFog, smoothstep(uFogFar * 0.25, uFogFar, dist));
        gl_FragColor = vec4(col, 1.0);
        #include <tonemapping_fragment>
        #include <colorspace_fragment>
      }`,
  });
  const m = new THREE.Mesh(new THREE.PlaneGeometry(20000, 20000).rotateX(-Math.PI / 2), mat);
  m.position.y = 0;
  m.receiveShadow = false;
  return m;
}

// ---------------------------------------------------------------- per-world look (from Worlds.luau)
export function lookOf(w) {
  const a = w.atmosphere;
  // sun direction from the world's clock time (6 = sunrise in the east, 18 = sunset in the west)
  const ct = a.clockTime;
  const day = ct > 6 && ct < 18.6;
  const elev = day ? Math.max(0.12, Math.sin(((ct - 6) / 12.6) * Math.PI)) * 1.0 : 0.55;
  const az = day ? ((ct - 12) / 6) * 1.2 : 0.4;
  const sunDir = new THREE.Vector3(Math.sin(az) * Math.cos(Math.asin(Math.min(elev, 0.98))) - 0.25, Math.min(elev, 0.98), -0.75).normalize();
  const base = {
    horizon: a.color, zenith: a.decay, fog: a.fog, fogFar: Math.min(a.fogEnd, 3600), sunDir,
    sunColor: a.tint, sunI: a.brightness * 0.95, hemiSky: a.outdoor, hemiGround: w.ground[0], ambient: a.ambient,
    shallow: w.ocean[0], deep: w.ocean[1], stars: false,
  };
  // the skies get a little more depth than Roblox's flat atmosphere colour
  const tweak = {
    tropical: { zenith: '#2F8FE0', horizon: '#C7F1FF', sunColor: '#FFF3DC', sunDir: new THREE.Vector3(-0.3, 0.42, 0.85).normalize() },
    frozen: { zenith: '#5E86C9', horizon: '#E2EEFF' },
    jungle: { zenith: '#3C7A5A', horizon: '#CDEBB8', sunColor: '#FFE7B0' },
    volcano: { zenith: '#2A0A06', horizon: '#FF8A5C', sunColor: '#FFB070', oceanGlow: 0.55 },
    sky: { zenith: '#B58BD9', horizon: '#FFE3F1', sunColor: '#FFE8C8' },
    galaxy: { zenith: '#05020F', horizon: '#3A1C8C', sunColor: '#B9A8FF', stars: true, oceanGlow: 0.25 },
  }[w.id] || {};
  return { ...base, ...tweak };
}

// ---------------------------------------------------------------- the set
// look: overrides for lookOf (e.g. the tropical world at night for the Silvester shots)
export function worldSet(w, { zone = true, island = true, fov = 42, look: over = null } = {}) {
  const look = { ...lookOf(w), ...(over || {}) };
  const scene = new THREE.Scene();
  const cam = G.camera(fov, 0.3, 9000);
  const dome = skyDome(look);
  scene.add(dome);
  const sea = ocean(look);
  scene.add(sea);
  scene.fog = new THREE.Fog(new THREE.Color(look.fog), look.fogFar * 0.3, look.fogFar * 1.2);

  const sun = new THREE.DirectionalLight(new THREE.Color(look.sunColor), look.sunI);
  sun.castShadow = true;
  sun.shadow.mapSize.set(2048, 2048);
  sun.shadow.bias = -0.0004;
  sun.shadow.normalBias = 0.04;
  scene.add(sun, sun.target);
  const hemi = new THREE.HemisphereLight(new THREE.Color(look.hemiSky), new THREE.Color(look.hemiGround), look.hemiI ?? 1.15);
  scene.add(hemi);
  scene.add(new THREE.AmbientLight(new THREE.Color(look.ambient), look.ambientI ?? 0.35));

  let isl = null;
  if (island) { isl = RB.island(w); scene.add(isl.group); }
  if (zone) scene.add(RB.merged(w.zone, { shadows: false, detail: 0.7 }));

  // place the sun's shadow camera around what the shot looks at
  const focus = new THREE.Vector3();
  function aimShadow(center, size) {
    focus.copy(center);
    sun.position.copy(center).addScaledVector(look.sunDir, 400);
    sun.target.position.copy(center);
    const c = sun.shadow.camera;
    c.left = -size; c.right = size; c.top = size; c.bottom = -size; c.near = 1; c.far = 900;
    c.updateProjectionMatrix();
  }
  aimShadow(new THREE.Vector3(w.island.cx, 0, w.island.cz), 80);

  return {
    scene, camera: cam, look, world: w, island: isl, sea, aimShadow,
    bloom: look.bloom ?? (w.id === 'galaxy' || w.id === 'volcano' ? 0.45 : 0.25), bloomThreshold: look.bloomThreshold ?? 0.92, bloomRadius: 0.4,
    // o: { cam:[x,y,z], at:[x,y,z], roll, fov, arm, shadow:[x,y,z,size], extra(t,u) }
    update(t, u, o = {}) {
      sea.material.uniforms.uTime.value = t;
      if (o.cam) G.lookFrom(cam, o.cam, o.at || [0, 0, 0], o.roll || 0);
      // sky and sea follow the camera (zones sit thousands of studs apart); the sea shader uses world xz
      dome.position.copy(cam.position);
      sea.position.set(cam.position.x, 0, cam.position.z);
      if (o.fov) { cam.fov = o.fov; cam.updateProjectionMatrix(); }
      if (isl && o.arm !== undefined) isl.setArm(o.arm);
      if (o.shadow) aimShadow(new THREE.Vector3(o.shadow[0], o.shadow[1], o.shadow[2]), o.shadow[3]);
      if (o.extra) o.extra(t, u);
    },
  };
}
