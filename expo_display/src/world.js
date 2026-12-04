// The 3D half of the display: the logo, the scale, the dishes, the particles and the ring of Gulf dishes.
// Everything is placed from t alone (see anim.js), so the same t always draws the same frame.
import * as THREE from 'three';
import { SVGLoader } from 'three/examples/jsm/loaders/SVGLoader.js';
import { RoomEnvironment } from 'three/examples/jsm/environments/RoomEnvironment.js';
import { LOGO } from './logo_paths.js';
import { PHOTOS, RING } from './photos.js';
import { K, SALEEG, PLATE, STAGE_W, STAGE_H, clamp, lerp, seg, prog, env, ease } from './anim.js';

const GREEN = new THREE.Color('#3ECB7F'); // logoGreen, dark theme
const FOV = 30;
const ASPECT = STAGE_W / STAGE_H;
const UP = new THREE.Vector3(0, 1, 0);

// ---------------------------------------------------------------- helpers

function radialTexture(inner = 'rgba(255,255,255,1)', outer = 'rgba(255,255,255,0)') {
  const c = document.createElement('canvas');
  c.width = c.height = 256;
  const g = c.getContext('2d');
  const grad = g.createRadialGradient(128, 128, 0, 128, 128, 128);
  grad.addColorStop(0, inner);
  grad.addColorStop(1, outer);
  g.fillStyle = grad;
  g.fillRect(0, 0, 256, 256);
  const tex = new THREE.CanvasTexture(c);
  tex.colorSpace = THREE.SRGBColorSpace;
  return tex;
}

async function loadTexture(url, renderer) {
  const tex = await new THREE.TextureLoader().loadAsync(url);
  tex.colorSpace = THREE.SRGBColorSpace;
  tex.anisotropy = renderer.capabilities.getMaxAnisotropy();
  return tex;
}

function photoDisc(tex, radius) {
  const mat = new THREE.MeshBasicMaterial({ map: tex, toneMapped: false, transparent: true });
  return new THREE.Mesh(new THREE.CircleGeometry(radius, 128), mat);
}

/** Sets the opacity of every material under an object. */
function fade(obj, o) {
  obj.visible = o > 0.002;
  obj.traverse((m) => {
    if (m.material) {
      m.material.transparent = true;
      m.material.opacity = o * (m.userData.baseOpacity ?? 1);
    }
  });
}

/** A dip like a plate taking weight: down quickly, back slowly, no bounce. */
function dip(t, at, depth) {
  const d = t - at;
  if (d < 0 || d > 0.6) return 0;
  if (d < 0.12) return -depth * ease.out(d / 0.12);
  return -depth * (1 - ease.inOut((d - 0.12) / 0.48));
}

function extrudeLogoPart(d, depth, cx, cy, S) {
  const data = new SVGLoader().parse(`<svg xmlns="http://www.w3.org/2000/svg"><path d="${d}"/></svg>`);
  const shapes = data.paths.flatMap((p) => p.toShapes(true));
  const g = new THREE.ExtrudeGeometry(shapes, {
    depth,
    curveSegments: 14,
    bevelEnabled: true,
    bevelThickness: 7,
    bevelSize: 3.5,
    bevelOffset: -3.5,
    bevelSegments: 5,
  });
  g.translate(-cx, -cy, -depth / 2);
  // SVG y points down. Mirroring y and z together keeps the faces' winding, so lighting stays right.
  g.scale(S, -S, -S);
  return g;
}

// ---------------------------------------------------------------- the world

export async function createWorld(canvas) {
  const renderer = new THREE.WebGLRenderer({ canvas, antialias: true, powerPreference: 'high-performance' });
  renderer.setClearColor(0x000000, 1);
  renderer.outputColorSpace = THREE.SRGBColorSpace;
  renderer.toneMapping = THREE.NeutralToneMapping;
  renderer.autoClear = false;

  const pmrem = new THREE.PMREMGenerator(renderer);
  const envTex = pmrem.fromScene(new RoomEnvironment(), 0.04).texture;

  const tex = {};
  await Promise.all(Object.entries(PHOTOS).map(async ([k, url]) => (tex[k] = await loadTexture(url, renderer))));
  const glowTex = radialTexture();
  const shadowTex = radialTexture('rgba(0,0,0,0.75)', 'rgba(0,0,0,0)');

  // ---------------- logo scene: drawn last, over everything, with its own camera
  const logoScene = new THREE.Scene();
  logoScene.environment = envTex;
  const logoCam = new THREE.PerspectiveCamera(FOV, ASPECT, 0.1, 100);
  logoCam.position.set(0, 0, 10);
  logoCam.lookAt(0, 0, 0);
  const pxPerUnit = STAGE_H / (2 * 10 * Math.tan(THREE.MathUtils.degToRad(FOV / 2)));
  const stageY = (px) => (STAGE_H / 2 - px) / pxPerUnit;

  const S = 2.1 / LOGO.markWidth; // logo 2.1 units wide at full size, about 750 px
  const cx = LOGO.markWidth / 2;
  const cy = LOGO.markHeight / 2;
  const bowlMat = new THREE.MeshPhysicalMaterial({
    color: 0xffffff, roughness: 0.3, metalness: 0, clearcoat: 1, clearcoatRoughness: 0.06,
  });
  const starMat = new THREE.MeshPhysicalMaterial({
    color: GREEN, emissive: GREEN, emissiveIntensity: 0.35, roughness: 0.22, clearcoat: 1, clearcoatRoughness: 0.05,
  });
  const bowl = new THREE.Mesh(extrudeLogoPart(LOGO.bowl, 70, cx, cy, S), bowlMat);
  const starGeo = extrudeLogoPart(LOGO.star, 90, LOGO.starCenterX, LOGO.starCenterY, S);
  const star = new THREE.Mesh(starGeo, starMat);
  const starPivot = new THREE.Group();
  starPivot.position.set((LOGO.starCenterX - cx) * S, -(LOGO.starCenterY - cy) * S, 0.02);
  starPivot.add(star);
  const glow = new THREE.Sprite(new THREE.SpriteMaterial({
    map: glowTex, color: GREEN, blending: THREE.AdditiveBlending, depthWrite: false, transparent: true,
  }));
  starPivot.add(glow);
  const logoSpin = new THREE.Group();
  logoSpin.add(bowl, starPivot);
  const logoRoot = new THREE.Group();
  logoRoot.add(logoSpin);
  logoScene.add(logoRoot);

  const logoKey = new THREE.DirectionalLight(0xffffff, 2);
  logoKey.position.set(-3, 4, 6);
  const sweep = new THREE.PointLight(0xffffff, 0, 12, 1.4);
  logoScene.add(logoKey, sweep);

  // ---------------- main scene
  const scene = new THREE.Scene();
  scene.environment = envTex;
  const cam = new THREE.PerspectiveCamera(FOV, ASPECT, 0.1, 100);
  const key = new THREE.DirectionalLight(0xffffff, 1.6);
  key.position.set(3, 7, 4);
  const rim = new THREE.DirectionalLight(0xffffff, 0.9);
  rim.position.set(-4, 3, -4);
  scene.add(key, rim);

  // The scale: a dark round base with a white plate on it.
  const scaleGroup = new THREE.Group();
  const base = new THREE.Mesh(
    new THREE.CylinderGeometry(1.28, 1.34, 0.2, 128),
    new THREE.MeshPhysicalMaterial({ color: 0x151515, roughness: 0.42, metalness: 0.25, clearcoat: 0.6, clearcoatRoughness: 0.3 }),
  );
  base.position.y = -0.1;
  const plateProfile = [
    [0, 0.045], [0.92, 0.045], [0.97, 0.062], [1.03, 0.11], [1.07, 0.124], [1.085, 0.116],
    [1.05, 0.1], [0.94, 0.05], [0.8, 0.012], [0.74, 0.0], [0.0, 0.004],
  ].map(([r, y]) => new THREE.Vector2(r, y));
  const plate = new THREE.Mesh(
    new THREE.LatheGeometry(plateProfile, 160),
    new THREE.MeshPhysicalMaterial({ color: 0xf6f6f4, roughness: 0.28, clearcoat: 1, clearcoatRoughness: 0.08, side: THREE.DoubleSide }),
  );
  plate.position.y = 0.002;
  const scaleTop = new THREE.Group(); // dips when food lands
  scaleTop.add(plate);
  scaleGroup.add(base, scaleTop);
  scene.add(scaleGroup);

  const shadowMat = () => new THREE.MeshBasicMaterial({ map: shadowTex, transparent: true, depthWrite: false, toneMapped: false });
  const makeShadow = () => {
    const m = new THREE.Mesh(new THREE.PlaneGeometry(1, 1), shadowMat());
    m.rotation.x = -Math.PI / 2;
    return m;
  };

  // The hero dish: saleeg. Problem → weighed → understood.
  const DISH_R = 0.72;
  const dish = photoDisc(tex.saleeg, DISH_R);
  const dishShadow = makeShadow();
  scene.add(dish, dishShadow);

  // The mixed plate: kabsa, then hummus.
  const food1 = photoDisc(tex.kabsa, 0.47);
  const food2 = photoDisc(tex.hummus, 0.38);
  const food1Shadow = makeShadow();
  const food2Shadow = makeShadow();
  const F1 = new THREE.Vector3(-0.33, 0.05, -0.19);
  const F2 = new THREE.Vector3(0.41, 0.05, 0.3);
  scene.add(food1, food2, food1Shadow, food2Shadow);

  // Progress rings around each food while it rests ("keep still: recording").
  const arcMat = () => new THREE.ShaderMaterial({
    transparent: true,
    depthWrite: false,
    uniforms: { uProgress: { value: 0 }, uColor: { value: GREEN.clone() }, uOpacity: { value: 1 } },
    vertexShader: 'varying vec2 vP; void main(){ vP = position.xy; gl_Position = projectionMatrix*modelViewMatrix*vec4(position,1.); }',
    fragmentShader: `varying vec2 vP; uniform float uProgress; uniform vec3 uColor; uniform float uOpacity;
      void main(){ float a = atan(vP.x, vP.y); a = a < 0. ? a + 6.28318 : a; if (a/6.28318 > uProgress) discard;
      gl_FragColor = vec4(uColor, uOpacity); }`,
  });
  const arc1 = new THREE.Mesh(new THREE.RingGeometry(0.5, 0.53, 128), arcMat());
  const arc2 = new THREE.Mesh(new THREE.RingGeometry(0.41, 0.44, 128), arcMat());
  arc1.rotation.x = arc2.rotation.x = -Math.PI / 2;
  scene.add(arc1, arc2);

  // ---------------- particles: the saleeg photo coming apart while it is read, then back together
  const N = 150;
  const img = tex.saleeg.image;
  const pc = document.createElement('canvas');
  pc.width = pc.height = N;
  const pg = pc.getContext('2d');
  pg.drawImage(img, 0, 0, N, N);
  const px = pg.getImageData(0, 0, N, N).data;
  const disc = [];
  const col = [];
  const rnd = [];
  let seed = 7;
  const rand = () => ((seed = (seed * 16807) % 2147483647) / 2147483647);
  for (let j = 0; j < N; j++) {
    for (let i = 0; i < N; i++) {
      const u = (i + 0.5) / N * 2 - 1;
      const v = 1 - (j + 0.5) / N * 2;
      if (u * u + v * v > 1) continue;
      disc.push(u * DISH_R, v * DISH_R);
      const o = (j * N + i) * 4;
      col.push(px[o] / 255, px[o + 1] / 255, px[o + 2] / 255);
      rnd.push(rand(), rand(), rand(), rand());
    }
  }
  const count = disc.length / 2;
  const pgeo = new THREE.BufferGeometry();
  pgeo.setAttribute('position', new THREE.Float32BufferAttribute(new Float32Array(count * 3), 3));
  pgeo.setAttribute('aDisc', new THREE.Float32BufferAttribute(disc, 2));
  pgeo.setAttribute('aColor', new THREE.Float32BufferAttribute(col, 3));
  pgeo.setAttribute('aRand', new THREE.Float32BufferAttribute(rnd, 4));
  const pmat = new THREE.ShaderMaterial({
    transparent: true,
    depthWrite: false,
    uniforms: {
      uFrom: { value: new THREE.Matrix4() },
      uTo: { value: new THREE.Matrix4() },
      uMid: { value: new THREE.Vector3() },
      uMix: { value: 0 },
      uScatter: { value: 0 },
      uTime: { value: 0 },
      uSize: { value: 0.02 },
      uScale: { value: 1000 },
      uOpacity: { value: 1 },
      uGreen: { value: GREEN.clone() },
    },
    vertexShader: `
      attribute vec2 aDisc; attribute vec3 aColor; attribute vec4 aRand;
      uniform mat4 uFrom; uniform mat4 uTo; uniform vec3 uMid;
      uniform float uMix; uniform float uScatter; uniform float uTime; uniform float uSize; uniform float uScale;
      uniform vec3 uGreen;
      varying vec3 vColor;
      void main(){
        vec4 l = vec4(aDisc, 0., 1.);
        float d = clamp((uMix - aRand.x * 0.3) / 0.7, 0., 1.);
        d = d * d * (3. - 2. * d);
        vec3 p = mix((uFrom * l).xyz, (uTo * l).xyz, d);
        float ang = uTime * (0.5 + aRand.z * 0.5) + aRand.y * 6.28318;
        float rad = 0.35 + aRand.z * 1.15;
        vec3 swirl = vec3(cos(ang) * rad, (aRand.w - 0.5) * 0.8 + sin(uTime * 1.3 + aRand.x * 9.) * 0.1, sin(ang) * rad * 0.6);
        float s = uScatter * (0.55 + 0.45 * aRand.w);
        p = mix(p, uMid + swirl, s);
        vec4 mv = modelViewMatrix * vec4(p, 1.);
        gl_Position = projectionMatrix * mv;
        gl_PointSize = uSize * uScale * (1. + uScatter * aRand.w * 0.8) / -mv.z;
        float g = uScatter * step(0.86, aRand.y);
        vColor = mix(aColor, uGreen, g);
      }`,
    fragmentShader: `
      uniform float uOpacity; varying vec3 vColor;
      void main(){ vec2 c = gl_PointCoord - .5; if (dot(c, c) > .25) discard; gl_FragColor = vec4(vColor, uOpacity); }`,
  });
  const particles = new THREE.Points(pgeo, pmat);
  particles.frustumCulled = false;
  scene.add(particles);

  // ---------------- the ring of Gulf dishes
  const ringGroup = new THREE.Group();
  const RING_R = 2.1;
  const ringDiscs = RING.map((r, i) => {
    const m = photoDisc(tex[r.photo], 0.68);
    m.material.side = THREE.DoubleSide; // the far side of the ring shows the backs, dimmed
    const th = (i / RING.length) * Math.PI * 2;
    m.position.set(Math.sin(th) * RING_R, 0, Math.cos(th) * RING_R);
    m.rotation.y = th;
    m.userData.theta = th;
    ringGroup.add(m);
    return m;
  });
  scene.add(ringGroup);

  // ---------------------------------------------------------------- per-frame placement

  const tmpV = new THREE.Vector3();
  const tmpQ = new THREE.Quaternion();
  const flatQ = new THREE.Quaternion().setFromAxisAngle(new THREE.Vector3(1, 0, 0), -Math.PI / 2);

  /** The main camera at time t. A: looking down at the scale. B: the ring. */
  function placeCamera(t) {
    const target = new THREE.Vector3(0, 0.12, 0);
    const sway = 0.16 * Math.sin((t - K.land) * 0.33) * env(t, 19.4, 21.5, 26.5, 28.6)
      + 0.14 * Math.sin((t - 40) * 0.33) * env(t, 40.2, 42, 47.5, 49.5);
    const elev = THREE.MathUtils.degToRad(46);
    const dist = 11.4;
    const a = new THREE.Vector3(
      Math.sin(sway) * Math.cos(elev) * dist, Math.sin(elev) * dist, Math.cos(sway) * Math.cos(elev) * dist,
    ).add(target);
    const bPos = new THREE.Vector3(0, 4.4, 15.2);
    const bTarget = new THREE.Vector3(0, -0.1, 0);
    let k = prog(t, 49.0, 50.4, ease.inOut);
    if (t < 10) k = 1; // nothing is shown before t=10; the camera just stays where the loop left it
    cam.position.lerpVectors(a, bPos, k);
    cam.lookAt(tmpV.lerpVectors(target, bTarget, k));
    cam.updateMatrixWorld();
  }

  /** A pose facing the camera, centred on a stage point, a disc of radius r appearing radiusPx wide. */
  function frontalPose(xPx, yPx, radiusPx, r) {
    const d = r * (STAGE_H / 2) / (radiusPx * Math.tan(THREE.MathUtils.degToRad(FOV / 2)));
    const ndc = new THREE.Vector3((xPx / STAGE_W) * 2 - 1, 1 - (yPx / STAGE_H) * 2, 0.5);
    const dir = ndc.unproject(cam).sub(cam.position).normalize();
    const fwd = new THREE.Vector3(0, 0, -1).applyQuaternion(cam.quaternion);
    const pos = cam.position.clone().addScaledVector(dir, d / dir.dot(fwd));
    return { pos, quat: cam.quaternion.clone() };
  }

  const scaleY = (t) => {
    // Rises for the single dish, sinks, rises again for the mixed plate, sinks.
    const up1 = prog(t, ...K.scaleUp, ease.out);
    const down1 = prog(t, K.weighOut[0], K.weighOut[1], ease.in);
    const up2 = prog(t, ...K.plateUp, ease.out);
    const down2 = prog(t, ...K.plateOut, ease.in);
    if (t < K.plateUp[0] - 0.5) return lerp(-3.2, 0, up1) + lerp(0, -3.2, down1);
    return lerp(-3.2, 0, up2) + lerp(0, -3.2, down2);
  };

  /** Where the hero dish is, at t. */
  function dishPose(t) {
    const front = frontalPose(540, 1010, 300, DISH_R);
    scaleTop.updateMatrixWorld(true);
    const onPlate = new THREE.Vector3(0, 0.05, 0).add(scaleGroup.position).add(scaleTop.position);
    const hover = onPlate.clone().add(new THREE.Vector3(0, 1.0, 0));
    if (t < K.dishTilt[0]) {
      const k = prog(t, ...K.dishIn, ease.out);
      const p = front.pos.clone().addScaledVector(new THREE.Vector3(0, 0, -1).applyQuaternion(front.quat), (1 - k) * 0.8);
      return { pos: p, quat: front.quat, opacity: k };
    }
    if (t < K.dishTilt[1]) {
      const k = prog(t, ...K.dishTilt, ease.travel);
      // An arc, so the dish passes over the plate's rim instead of through it.
      const pos = front.pos.clone().lerp(hover, k).add(new THREE.Vector3(0, Math.sin(Math.PI * k) * 0.3, 0));
      return { pos, quat: front.quat.clone().slerp(flatQ, k), opacity: 1 };
    }
    if (t < K.land) {
      const k = ease.in(seg(t, K.dishTilt[1], K.land));
      return { pos: hover.clone().lerp(onPlate, k), quat: flatQ, opacity: 1 };
    }
    // On the plate. As the scale sinks the dish lifts free of it, ready to come apart.
    const lift = prog(t, K.weighOut[0], K.particles[0], ease.inOut);
    const free = new THREE.Vector3(0, 0.05 + 0.5 * lift, 0);
    const p = onPlate.clone().lerp(free, lift);
    return { pos: p, quat: flatQ, opacity: 1 };
  }

  const screen = {}; // stage positions the text layer needs

  function project(v) {
    const p = v.clone().project(cam);
    return { x: (p.x + 1) / 2 * STAGE_W, y: (1 - p.y) / 2 * STAGE_H };
  }

  // ---------------- logo
  function logoPose(t) {
    // Intro: large, centre. Between: small at the top. Outro: large again.
    const big = { y: stageY(790), s: 1 };
    const small = { y: stageY(150), s: 0.24 };
    const outroBig = { y: stageY(700), s: 0.92 };
    let pose;
    if (t < K.introOut[1]) {
      const k = prog(t, ...K.introOut, ease.travel);
      pose = { y: lerp(big.y, small.y, k), s: lerp(big.s, small.s, k) };
    } else {
      const k = prog(t, ...K.outroIn, ease.travel);
      pose = { y: lerp(small.y, outroBig.y, k), s: lerp(small.s, outroBig.s, k) };
    }
    // Turn: in from the side during the intro, a slow sway while small, a slow turn in the outro.
    const introTurn = lerp(-0.95, 0, prog(t, 0.2, 6.5, ease.out));
    const swayAmt = env(t, 9.0, 11, 69, 71.2);
    const sway = Math.sin((t - 10) * 0.55) * 0.42 * swayAmt;
    const outroTurn = lerp(-0.5, 0.25, prog(t, K.outroIn[0], 80, ease.out)) * prog(t, K.outroIn[0], 71.6);
    pose.rotY = t < 10 ? introTurn * (1 - swayAmt) + sway : sway + outroTurn;
    pose.rotX = 0.1 * env(t, 0.2, 3, 7, 9) + 0.06 * swayAmt;
    // Light: rises from dark at the start, goes down at the end of the loop.
    pose.light = prog(t, 0.2, 2.4, ease.inOut) * (1 - prog(t, ...K.fade, ease.inOut));
    return pose;
  }

  function placeLogo(t) {
    const p = logoPose(t);
    logoRoot.position.set(0, p.y, 0);
    logoRoot.scale.setScalar(p.s);
    logoSpin.rotation.set(p.rotX, p.rotY, 0);

    // Star falls into the bowl, turning, then the bowl takes its weight.
    const LAND = 2.6;
    const fall = ease.in(seg(t, 1.3, LAND));
    starPivot.children[0].position.y = (1 - fall) * 1.7;
    starPivot.children[0].rotation.z = (1 - ease.out(seg(t, 1.3, LAND + 0.4))) * Math.PI * 1.5;
    const starVisible = t > 1.3 ? prog(t, 1.3, 1.6) : 0;
    bowl.position.y = dip(t, LAND, 0.05);
    starPivot.position.y = -(LOGO.starCenterY - cy) * S + bowl.position.y;

    // scene.environment is scaled by the scene's own intensity, not the materials'.
    logoScene.environmentIntensity = p.light;
    starMat.emissiveIntensity = 0.35 * p.light * starVisible;
    starMat.opacity = starVisible;
    starMat.transparent = starVisible < 1;
    bowl.visible = p.light > 0.002;
    star.visible = starVisible > 0;
    logoKey.intensity = 2.2 * p.light;

    // A light passes over the bowl once it has landed, and again in the outro.
    const s1 = seg(t, 2.9, 5.6);
    const s2 = seg(t, 72.0, 75.0);
    const s = t < 30 ? s1 : s2;
    sweep.position.set(lerp(-4.5, 4.5, ease.inOut(s)), p.y + 1.2, 3.2);
    sweep.intensity = 60 * Math.sin(Math.PI * s) * p.light;

    // Green glow: a pulse when the star lands, then a quiet one.
    const pulse = Math.exp(-Math.max(0, t - LAND) * 2.2) * (t > LAND ? 1 : 0);
    const g = (0.25 + 0.75 * pulse) * starVisible * p.light;
    glow.material.opacity = g * 0.55;
    glow.scale.setScalar(0.9 + pulse * 1.4);
    glow.position.y = starPivot.children[0].position.y;
  }

  // ---------------- frame
  function update(t) {
    placeCamera(t);
    placeLogo(t);

    // Scale
    scaleGroup.position.y = scaleY(t);
    scaleTop.position.y = dip(t, K.land, 0.03) + dip(t, K.food1Land, 0.03) + dip(t, K.food2Land, 0.025);
    const scaleVis = t > K.scaleUp[0] && t < K.plateOut[1] && !(t > K.particles[0] + 0.2 && t < K.plateUp[0]);
    scaleGroup.visible = scaleVis;
    // It fades as it sinks, so it never crosses what comes next.
    const sinking = t < K.plateUp[0] - 0.5 ? prog(t, ...K.weighOut) : prog(t, ...K.plateOut);
    scaleGroup.traverse((m) => {
      if (m.material) { m.material.transparent = sinking > 0; m.material.opacity = 1 - sinking; }
    });
    scaleGroup.updateMatrixWorld(true);

    // Hero dish
    const showDish = t >= K.dishIn[0] && t < K.understandOut[1];
    let dp = null;
    if (showDish) {
      if (t < K.particles[0]) {
        dp = dishPose(t);
      } else {
        // Back together, facing the visitor, after the particles.
        const front = frontalPose(540, 830, 240, DISH_R);
        const out = prog(t, ...K.understandOut, ease.in);
        front.pos.y += out * 0.4;
        dp = { pos: front.pos, quat: front.quat, opacity: prog(t, K.particles[1] - 0.6, K.particles[1]) * (1 - out) };
      }
      dish.position.copy(dp.pos);
      dish.quaternion.copy(dp.quat);
      fade(dish, dp.opacity);
    } else {
      fade(dish, 0);
    }
    // Shadow under the dish while it is over the plate.
    if (showDish && t > K.dishTilt[0] && t < K.particles[0]) {
      const plateTop = scaleGroup.position.y + scaleTop.position.y + 0.048;
      const h = Math.max(0, dp.pos.y - plateTop);
      dishShadow.position.set(dp.pos.x, plateTop, dp.pos.z);
      dishShadow.scale.setScalar(DISH_R * 2.3 * (1 + h * 0.5));
      fade(dishShadow, clamp(1 - h * 0.6) * prog(t, K.dishTilt[0] + 1.2, K.dishTilt[1]) * (1 - prog(t, ...K.weighOut)));
    } else fade(dishShadow, 0);

    if (dp && t < K.particles[0]) {
      const c = project(dp.pos);
      const r1 = project(dp.pos.clone().add(new THREE.Vector3(DISH_R, 0, 0)));
      const r2 = project(dp.pos.clone().add(new THREE.Vector3(0, 0, DISH_R)));
      screen.dish = { x: c.x, y: c.y, rx: Math.abs(r1.x - c.x), ry: Math.abs(r2.y - c.y) };
    }

    // Particles
    const pOn = t >= K.particles[0] && t < K.particles[1];
    particles.visible = pOn;
    if (pOn) {
      const from = dishPose(K.particles[0]);
      const to = frontalPose(540, 830, 240, DISH_R);
      pmat.uniforms.uFrom.value.compose(from.pos, from.quat, new THREE.Vector3(1, 1, 1));
      pmat.uniforms.uTo.value.compose(to.pos, to.quat, new THREE.Vector3(1, 1, 1));
      // The cloud turns below the headline, between where the dish was and where it will be.
      pmat.uniforms.uMid.value.lerpVectors(from.pos, to.pos, 0.35).add(new THREE.Vector3(0, -0.35, 0));
      pmat.uniforms.uMix.value = prog(t, K.particles[0] + 0.6, K.particles[1] - 0.6, ease.inOut);
      pmat.uniforms.uScatter.value = env(t, K.particles[0], K.particles[0] + 1.4, K.particles[1] - 2.0, K.particles[1] - 0.6);
      pmat.uniforms.uTime.value = t - K.particles[0];
      pmat.uniforms.uOpacity.value = 1 - prog(t, K.particles[1] - 0.6, K.particles[1]);
    }

    // Mixed plate
    const plateOn = t > K.plateUp[0] && t < K.plateOut[1];
    const plateTop = scaleGroup.position.y + scaleTop.position.y + 0.05;
    const placeFood = (m, sh, at, land, r) => {
      if (!plateOn || t < land - 0.9) { fade(m, 0); fade(sh, 0); return; }
      const k = ease.in(seg(t, land - 0.8, land));
      const y = lerp(plateTop + 1.1, plateTop + (m === food2 ? 0.004 : 0), k);
      m.position.set(at.x, y, at.z);
      m.quaternion.copy(flatQ);
      const out = prog(t, ...K.plateOut);
      fade(m, prog(t, land - 0.9, land - 0.5) * (1 - out));
      sh.position.set(at.x, plateTop - 0.002, at.z);
      sh.scale.setScalar(r * 2.3 * (1 + (y - plateTop) * 0.5));
      fade(sh, clamp(1 - (y - plateTop) * 0.7) * 0.9 * (1 - out));
    };
    placeFood(food1, food1Shadow, F1, K.food1Land, 0.47);
    placeFood(food2, food2Shadow, F2, K.food2Land, 0.38);
    const placeArc = (a, at, win) => {
      a.position.set(at.x, plateTop + 0.01, at.z);
      a.material.uniforms.uProgress.value = prog(t, win[0], win[1], ease.linear);
      a.material.uniforms.uOpacity.value = env(t, win[0] - 0.1, win[0], win[1] + 0.3, win[1] + 0.8);
      a.visible = plateOn && t > win[0] - 0.1 && t < win[1] + 0.8;
    };
    placeArc(arc1, F1, K.arc1);
    placeArc(arc2, F2, K.arc2);
    if (plateOn) {
      const w1 = project(new THREE.Vector3(F1.x, plateTop, F1.z));
      const w2 = project(new THREE.Vector3(F2.x, plateTop, F2.z));
      screen.food1 = w1;
      screen.food2 = w2;
    }

    // Ring
    const ringOn = t > K.ringIn[0] && t < K.ringOut[1];
    ringGroup.visible = ringOn;
    if (ringOn) {
      const kin = prog(t, ...K.ringIn, ease.out);
      const kout = prog(t, ...K.ringOut, ease.in);
      ringGroup.position.y = lerp(-2.8, 0, kin) + kout * 0.6;
      ringGroup.scale.setScalar(lerp(0.8, 1, kin) * lerp(1, 0.85, kout));
      // Spins in fast, then turns at a steady pace.
      const turn = (t - K.ringIn[0]) * 0.52 + (1 - kin) * -2.2;
      ringGroup.rotation.y = -turn;
      ringGroup.rotation.x = 0.05;
      screen.ring = [];
      ringDiscs.forEach((m, i) => {
        // How far round from the front this disc is, -π..π.
        let a = (m.userData.theta - turn) % (Math.PI * 2);
        if (a > Math.PI) a -= Math.PI * 2;
        if (a < -Math.PI) a += Math.PI * 2;
        const front = Math.cos(a);
        const shade = lerp(0.28, 1, (front + 1) / 2);
        m.material.color.setScalar(shade);
        fade(m, kin * (1 - kout));
        screen.ring[i] = a;
      });
    }
  }

  // ---------------------------------------------------------------- render

  function setSize(cssW, cssH, ratio) {
    renderer.setPixelRatio(ratio);
    renderer.setSize(cssW, cssH, false);
    pmat.uniforms.uScale.value = (cssH * ratio) / (2 * Math.tan(THREE.MathUtils.degToRad(FOV / 2)));
    pmat.uniforms.uSize.value = (DISH_R * 2) / N * 1.45;
  }

  function render(t) {
    update(t);
    renderer.clear();
    renderer.render(scene, cam);
    renderer.clearDepth();
    renderer.render(logoScene, logoCam);
  }

  return { render, setSize, screen, renderer, info: () => renderer.info };
}
