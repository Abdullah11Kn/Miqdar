// Film 2's 3D: a white room with the Miqdar scale, the banana and the biscuits, their calorie columns, a plate built
// food by food, a phone that links from far away, and the day told by the arm's shadow. Drawn from t alone.
import * as THREE from 'three';
import { RoomEnvironment } from 'three/examples/jsm/environments/RoomEnvironment.js';
import { buildScale, buildLogo, SCALE } from '../models.js';
import { createScreen } from '../screen.js';
import { STAGE_W, STAGE_H, lerp, seg, prog, env, ease, reading, track } from '../anim.js';
import { K2, BANANA, BISCUIT, PER100, PLATE, hourAt } from './anim2.js';
import { loadScan, loadStudio } from '../assets.js';
import { createCinema, domeSamples, discSamples, lensShift } from '../cinema.js';
import { buildBiscuits, buildCoins, buildPhone, contactShadow, canvasTex } from './models2.js';
import { createPhoneScreen } from './phone2.js';

const V = (x, y, z) => new THREE.Vector3(x, y, z);
const q = new URLSearchParams(location.search);
const L = Object.fromEntries(Object.entries({ sun: 2.4, env: 0.55, hemi: 0.3, sky: 1.2, exp: 1.0, glow: 0.16, paper: '#adb0b2' })
  .map(([k, v]) => [k, q.has(k) ? (typeof v === 'string' ? `#${q.get(k)}` : Number(q.get(k))) : v]));

export const X0 = 6.6;      // where the calorie columns stand, to the right of the scale
const INK = '#111312';
const GREEN = '#22A862';

export async function createWorld2(canvas) {
  const renderer = new THREE.WebGLRenderer({ canvas, antialias: true, powerPreference: 'high-performance' });
  renderer.setClearColor(0xf2f1ee, 1);
  renderer.toneMappingExposure = L.exp;
  renderer.outputColorSpace = THREE.SRGBColorSpace;
  renderer.toneMapping = THREE.NeutralToneMapping;
  renderer.shadowMap.enabled = true;
  renderer.shadowMap.type = THREE.PCFShadowMap;

  const scene = new THREE.Scene();
  // Lit and reflected by a real photo studio, captured as light (Poly Haven, CC0).
  scene.environment = await loadStudio(renderer, 'studio');
  const cam = new THREE.PerspectiveCamera(30, STAGE_W / STAGE_H, 0.05, 160);
  scene.add(cam);

  // ---------------- the white studio: a floor that curves up into the wall, as in a photo studio (a cyclorama)
  const cyc = (() => {
    const pts = [];
    const back = -9;
    const r = 6;
    pts.push(new THREE.Vector2(60, 0));
    pts.push(new THREE.Vector2(back + r, 0));
    for (let i = 1; i < 24; i++) { const a = (i / 24) * Math.PI / 2; pts.push(new THREE.Vector2(back + r - Math.sin(a) * r, r - Math.cos(a) * r)); }
    pts.push(new THREE.Vector2(back, r));
    pts.push(new THREE.Vector2(back, 60));
    // sweep the profile (z, y) across x
    const shape = new THREE.Shape(pts.map((p) => new THREE.Vector2(p.x, p.y)));
    const curve = pts;
    const g = new THREE.BufferGeometry();
    const pos = [];
    const idx = [];
    const xs = [-70, 70];
    curve.forEach((p) => xs.forEach((x) => pos.push(x, p.y, p.x)));
    for (let i = 0; i < curve.length - 1; i++) {
      const a = i * 2;
      idx.push(a, a + 2, a + 1, a + 1, a + 2, a + 3);
    }
    g.setAttribute('position', new THREE.Float32BufferAttribute(pos, 3));
    g.setIndex(idx);
    g.computeVertexNormals();
    void shape;
    // A warm light-grey paper sweep, as white products are shot on: light enough to stay bright and calm, dark
    // enough that the ivory scale keeps its edges. Partly self-lit, as a lit backdrop is; it still takes the shadows.
    const m = new THREE.Mesh(g, new THREE.MeshStandardMaterial({
      color: L.paper, roughness: 0.95, metalness: 0, side: THREE.DoubleSide, emissive: L.paper, emissiveIntensity: L.glow,
    }));
    m.receiveShadow = true;
    return m;
  })();
  scene.add(cyc);
  const floor = cyc;
  // The key: a big softbox. In film-quality renders it moves across its size for soft shadows.
  const sun = new THREE.DirectionalLight('#ffffff', L.sun);
  sun.castShadow = true;
  sun.shadow.mapSize.set(2048, 2048);
  sun.shadow.bias = -0.0003;
  sun.shadow.normalBias = 0.025;
  sun.shadow.radius = 4;
  sun.shadow.blurSamples = 12;
  const sc0 = sun.shadow.camera;
  sc0.near = 0.5; sc0.far = 80;
  scene.add(sun, sun.target);
  const hemi = new THREE.HemisphereLight('#ffffff', '#e9e4dc', L.hemi);
  scene.add(hemi);
  // The sky: light from the whole studio, from a different direction for each sample, so corners and the ground
  // under things darken as they do in a room (used only in film-quality renders).
  const sky = new THREE.DirectionalLight('#ffffff', 0);
  sky.castShadow = true;
  sky.shadow.mapSize.set(1536, 1536);
  sky.shadow.bias = -0.0004;
  sky.shadow.normalBias = 0.03;
  sky.shadow.radius = 3;
  Object.assign(sky.shadow.camera, { near: 0.5, far: 80, left: -8, right: 8, top: 8, bottom: -8 });
  scene.add(sky, sky.target);
  const flashLight = new THREE.PointLight('#ffffff', 0, 6, 1.5);
  flashLight.position.copy(SCALE.camera).add(V(0, -0.1, 0));
  scene.add(flashLight);

  // ---------------- the scale
  const screenTex = createScreen(renderer);
  const sc = buildScale(screenTex.texture);
  scene.add(sc.root);
  // Film 1's x-ray parts stay hidden here.
  [sc.bodyGhost, sc.plateGhost, sc.armGhost, sc.edges, sc.inside.group].forEach((o) => { o.visible = false; });
  const scaleShadow = contactShadow(1.7, 1.75, 0.22);
  scaleShadow.position.set(0, 0.002, 0);
  sc.root.add(scaleShadow);
  const plateY = SCALE.plateTop;
  const PZ = SCALE.plateZ;

  // ---------------- banana and biscuits
  const banana = await (async () => {
    // One banana from a photo-scanned bunch (Poly Haven "Bananas", CC0), lying on its side, its lowest point at 0.
    const scan = (await loadScan('bananas')).getObjectByName('bananas_a').clone();
    scan.position.set(0, 0, 0);
    scan.scale.setScalar(10);
    const inner = new THREE.Group();
    inner.add(scan);
    inner.rotation.y = Math.PI / 2;
    const group = new THREE.Group();
    group.add(inner);
    group.updateMatrixWorld(true);
    const bb = new THREE.Box3().setFromObject(group);
    const c = bb.getCenter(new THREE.Vector3());
    inner.position.set(-c.x, -bb.min.y, -c.z);
    return { group, size: bb.getSize(new THREE.Vector3()) };
  })();
  const biscuits = buildBiscuits();
  scene.add(banana.group, biscuits.group);
  const bananaShadow = contactShadow(1.0, 0.35, 0.18);
  const biscuitShadow = contactShadow(0.36, 0.36, 0.2);
  scene.add(bananaShadow, biscuitShadow);

  // ---------------- the calorie columns: one coin for each 10 kcal in 100 g
  const nB = Math.round(PER100.banana / 10);
  const nC = Math.round(PER100.biscuit / 10);
  const coinsB = buildCoins(nB, '#f2c94c');
  const coinsC = buildCoins(nC, '#e9783d');
  scene.add(coinsB, coinsC);
  const COL = { b: V(X0 - 1.0, 0, -0.5), c: V(X0 + 1.0, 0, -0.5), step: 0.1 };
  const colShadowB = contactShadow(0.55, 0.55, 0.35);
  colShadowB.position.copy(COL.b).setY(0.002);
  const colShadowC = colShadowB.clone();
  colShadowC.material = colShadowB.material.clone();
  colShadowC.position.copy(COL.c).setY(0.002);
  scene.add(colShadowB, colShadowC);

  // ---------------- the plate's meal
  const meal = new THREE.Group();
  meal.position.set(0, plateY, PZ);
  scene.add(meal);
  // A fruit plate, built one food at a time from photo scans (Poly Haven, CC0): an apple, a kiwi, then four lychees.
  const scanPiece = async (name, k = 10) => {
    const s0 = (await loadScan(name)).clone();
    s0.scale.setScalar(k);
    const g = new THREE.Group();
    g.add(s0);
    return g;
  };
  const apple = await scanPiece('apple', 8.6);
  apple.userData.home = V(-0.3, 0, 0.02);
  apple.userData.rot = new THREE.Euler(0, 0.6, 0);
  const kiwi = await scanPiece('kiwi', 8.6);
  // lying on its side
  kiwi.children[0].rotation.z = Math.PI / 2;
  kiwi.children[0].position.set(0.39, 0.29, 0);
  kiwi.userData.home = V(0.3, 0, -0.28);
  kiwi.userData.rot = new THREE.Euler(0, -1.1, 0);
  const lychees = [];
  [[0.2, 0.34, 0.2], [0.45, 0.2, 1.7], [0.08, 0.55, 3.1], [0.38, 0.48, 4.4]].forEach(([x, z, r]) => lychees.push({ x, z, r }));
  const lycheeMeshes = [];
  for (let i = 0; i < 4; i++) {
    const l = await scanPiece('lychee', 9);
    l.userData.home = V(lychees[i].x, 0, lychees[i].z);
    l.userData.rot = new THREE.Euler(0.15 * (i % 2 ? 1 : -1), lychees[i].r, 0.1);
    l.userData.delay = i * 0.13;
    lycheeMeshes.push(l);
  }
  meal.add(apple, kiwi, ...lycheeMeshes);
  // The ring that fills while the plate rests: a flat arc around the plate, drawn by angle.
  const ringMat = new THREE.ShaderMaterial({
    transparent: true, depthWrite: false,
    uniforms: { uP: { value: 0 }, uO: { value: 0 }, uC: { value: new THREE.Color(GREEN) } },
    vertexShader: 'varying vec2 vP; void main(){ vP = position.xy; gl_Position = projectionMatrix * modelViewMatrix * vec4(position,1.); }',
    fragmentShader: `varying vec2 vP; uniform float uP; uniform float uO; uniform vec3 uC;
      void main(){ float a = atan(vP.x, vP.y) / 6.2831853 + 0.5; float on = step(a, uP);
        vec3 track = vec3(0.86); gl_FragColor = vec4(mix(track, uC, on), uO * mix(0.55, 1.0, on)); }`,
  });
  const ring = new THREE.Mesh(new THREE.RingGeometry(0.8, 0.85, 160, 1), ringMat);
  ring.rotation.x = -Math.PI / 2;
  ring.position.set(0, SCALE.plateBase - 0.035, PZ);
  ring.renderOrder = 2;
  scene.add(ring);

  // ---------------- phone, and the line that links it from far away
  const phoneScreen = createPhoneScreen(renderer);
  const phone = buildPhone(phoneScreen.texture);
  scene.add(phone.group);
  const glowTex = canvasTex(128, 128, (g) => {
    const gr = g.createRadialGradient(64, 64, 0, 64, 64, 64);
    gr.addColorStop(0, 'rgba(255,255,255,1)');
    gr.addColorStop(0.3, 'rgba(255,255,255,.5)');
    gr.addColorStop(1, 'rgba(255,255,255,0)');
    g.fillStyle = gr; g.fillRect(0, 0, 128, 128);
  }, false);
  const P_START = V(0.62, 1.45, 2.45);          // held in front of the touchscreen
  const P_END = V(-1.15, 4.75, 0.8);           // far above, as if anywhere
  const linkCurve = new THREE.CubicBezierCurve3(V(0, 0.64, 1.28), V(0.9, 1.3, 3.5), V(0.4, 5.5, 2.4), P_END);
  const tubeGeo = new THREE.TubeGeometry(linkCurve, 200, 0.014, 8);
  const tube = new THREE.Mesh(tubeGeo, new THREE.MeshBasicMaterial({ color: GREEN, toneMapped: false, transparent: true }));
  scene.add(tube);
  const pulses = Array.from({ length: 5 }, () => {
    const s = new THREE.Sprite(new THREE.SpriteMaterial({ map: glowTex, color: GREEN, depthWrite: false, transparent: true }));
    s.scale.setScalar(0.22);
    scene.add(s);
    return s;
  });

  // ---------------- the day: an hour dial on the floor
  const dialTex = canvasTex(2048, 2048, (g, w) => {
    const c = w / 2;
    const R = w * 0.4;
    g.strokeStyle = INK;
    g.fillStyle = INK;
    g.lineCap = 'round';
    g.lineWidth = 5;
    g.beginPath(); g.arc(c, c, R, 0, Math.PI * 2); g.stroke();
    for (let h = 0; h < 24; h++) {
      const a = ((h - 12) / 24) * Math.PI * 2;
      const major = h % 6 === 0;
      const r0 = R + 18;
      const r1 = R + (major ? 90 : 46);
      g.lineWidth = major ? 9 : 4;
      g.beginPath();
      g.moveTo(c + Math.sin(a) * r0, c - Math.cos(a) * r0);
      g.lineTo(c + Math.sin(a) * r1, c - Math.cos(a) * r1);
      g.stroke();
    }
  });
  const dial = new THREE.Mesh(new THREE.PlaneGeometry(7.6, 7.6), new THREE.MeshBasicMaterial({ map: dialTex, transparent: true, depthWrite: false, opacity: 0 }));
  dial.rotation.x = -Math.PI / 2;
  dial.position.set(0, 0.004, 0);
  scene.add(dial);
  const DIAL_R = 7.6 * 0.4;
  const hourDir = (h) => { const a = ((h - 12) / 24) * Math.PI * 2; return V(Math.sin(a), 0, -Math.cos(a)); };

  // ---------------- logo, for the end: black bowl, green star
  const logo = buildLogo();
  logo.bowlMat.color.set(INK);
  logo.bowlMat.clearcoat = 1;
  logo.starMat.color.set(GREEN);
  logo.starMat.emissive.set(GREEN);
  logo.starMat.emissiveIntensity = 0.15;
  cam.add(logo.root);
  const logoLight = new THREE.DirectionalLight('#ffffff', 0);
  logoLight.position.set(-3, 4, 6);
  logoLight.target.position.set(0, 0, -10);
  cam.add(logoLight, logoLight.target);

  // ---------------------------------------------------------------- helpers
  const info = {};
  const project = (v) => {
    const p = v.clone().project(cam);
    return { x: (p.x + 1) / 2 * STAGE_W, y: (1 - p.y) / 2 * STAGE_H };
  };
  const setOpacity = (obj, o) => {
    obj.visible = o > 0.003;
    obj.traverse((m) => {
      if (!m.material || m.material.isShaderMaterial || m.material.isShadowMaterial) return;
      const mats = Array.isArray(m.material) ? m.material : [m.material];
      mats.forEach((mt) => {
        if (mt.userData.base === undefined) mt.userData.base = mt.opacity;
        mt.transparent = o < 1 || mt.userData.base < 1;
        mt.opacity = o * mt.userData.base;
        mt.depthWrite = o > 0.5;
      });
    });
  };
  const bez = (a, b, c, k) => a.clone().multiplyScalar((1 - k) * (1 - k)).addScaledVector(b, 2 * (1 - k) * k).addScaledVector(c, k * k);
  const popIn = (t, a, d = 0.6) => ease.outQuart(seg(t, a, a + d));

  // ---------------------------------------------------------------- camera
  const shots = [
    { t: 0, pos: [0, 7.15, 9.0], target: [0, 7.1, 1.2], fov: 30 },
    { t: 8.2, pos: [0, 7.15, 8.3], target: [0, 7.1, 1.2], fov: 30, ease: ease.linear },
    // crane down with the banana
    { t: 10.8, pos: [2.3, 6.0, 9.4], target: [0, 0.75, 0.3], fov: 30 },
    { t: 22.4, pos: [1.8, 5.8, 9.8], target: [0, 0.75, 0.3], fov: 30, ease: ease.linear },
    // across to the columns
    { t: 24.8, pos: [X0 + 0.5, 3.2, 16.4], target: [X0, 2.95, 0], fov: 30, ease: ease.travel },
    { t: 30.6, pos: [X0 + 0.1, 3.2, 15.8], target: [X0, 2.95, 0], fov: 30, ease: ease.linear },
    // over the plate
    { t: 32.6, pos: [2.2, 7.0, 4.3], target: [0, 1.05, 0.05], fov: 30, ease: ease.travel },
    { t: 49.6, pos: [1.6, 6.9, 4.6], target: [0, 1.05, 0.05], fov: 30, ease: ease.linear },
    // to the touchscreen, the phone in front of it
    { t: 51.8, pos: [1.5, 2.8, 7.6], target: [0.2, 0.8, 0.9], fov: 30 },
    { t: 55.2, pos: [1.3, 2.75, 7.3], target: [0.2, 0.8, 0.9], fov: 30, ease: ease.linear },
    // back, to see how far the phone can be
    { t: 58.6, pos: [2.1, 3.5, 13.0], target: [-0.3, 2.5, 0.3], fov: 30 },
    { t: 64.0, pos: [1.6, 3.5, 13.4], target: [-0.3, 2.5, 0.3], fov: 30, ease: ease.linear },
    // up, over the dial
    { t: 66.6, pos: [0, 24.5, 9.4], target: [0, 0, -0.25], fov: 30 },
    { t: 79.4, pos: [0, 24.5, 9.4], target: [0, 0, -0.25], fov: 30, ease: ease.linear },
    // the end: the whole scale, turning, under the logo
    { t: 82.0, pos: [-3.4, 2.9, 13.6], target: [0, 0.95, -0.2], fov: 32 },
    { t: 92, pos: [-1.2, 3.2, 14.4], target: [0, 0.95, -0.2], fov: 32, ease: ease.linear },
  ];
  const focus = V();
  function placeCamera(t) {
    const s = track(shots, t);
    const p = V(...s.pos);
    focus.set(...s.target);
    // Over the dial the camera turns slowly round the scale.
    if (t > 64 && t < 82) {
      const a = lerp(-0.22, 0.22, seg(t, 64.5, 80)) * env(t, 64, 66.6, 79.4, 82);
      p.sub(focus).applyAxisAngle(V(0, 1, 0), a).add(focus);
    }
    cam.position.copy(p);
    cam.fov = s.fov;
    // ?side: a side view of the arm, to compare with the photos (checks only)
    if (q.has('side')) { p.set(7.5, 2.3, -1.0); focus.set(0, 2.2, -0.95); cam.position.copy(p); }
    cam.updateProjectionMatrix();
    cam.lookAt(focus);
    cam.updateMatrixWorld(true);
  }

  // ---------------------------------------------------------------- per frame
  const tmpM = new THREE.Matrix4();
  const tmpQ = new THREE.Quaternion();
  const tmpS = new THREE.Vector3();
  const qFlat = new THREE.Quaternion();

  function update(t) {
    placeCamera(t);

    // ---- the sun: fixed, warm-white, except over the dial where it goes round with the hours
    const day = t >= 64 && t < 80.5;
    const h = hourAt(t);
    const ground = V(focus.x, 0, focus.z);
    if (day) {
      const d = hourDir(h);
      const elev = 0.62;
      const sunDir = d.clone().negate().multiplyScalar(Math.cos(elev)).setY(Math.sin(elev));
      sun.position.copy(sunDir.multiplyScalar(20));
      sun.target.position.set(0, 0, 0);
      const warm = Math.max(prog(1 - (h - 6) / 3, 0, 1), prog((h - 17) / 3, 0, 1));
      const night = prog((h - 20) / 3, 0, 1);
      sun.color.setRGB(1, lerp(1, 0.8, warm), lerp(1, 0.6, warm));
      sun.intensity = L.sun * (1 - 0.65 * night) * env(t, 64, 65.5, 79, 80.5) + L.sun * 0.0;
      sc0.left = sc0.bottom = -7; sc0.right = sc0.top = 7;
    } else {
      sun.position.copy(ground).add(V(-5, 11, 7));
      sun.target.position.copy(ground);
      sun.color.set('#ffffff');
      sun.intensity = L.sun;
      sc0.left = sc0.bottom = -5.5; sc0.right = sc0.top = 5.5;
    }
    sc0.updateProjectionMatrix();
    // Over the dial the cable would read as a clock hand: the arm's shadow is the hand.
    sc.cable.visible = !(t > 64.2 && t < 80.5);
    scene.environmentIntensity = day ? L.env * lerp(1, 0.8, prog((h - 19) / 4, 0, 1)) : L.env;


    // ---- flashes of the scale's camera
    const flashes = [K2.bananaFlash, K2.biscuitFlash, K2.ring1[1], K2.ring2[1], K2.ring3[1]];
    let fl = 0;
    flashes.forEach((f) => { if (t > f && t < f + 0.6) fl = Math.max(fl, Math.exp(-(t - f) * 8)); });
    flashLight.intensity = 5 * fl;

    // ---- the scale turns at the end
    sc.root.rotation.y = t >= 80 ? lerp(-0.5, 0.35, seg(t, 80, 92)) : 0;

    // ---- banana
    const bananaHover = V(-0.05, 7.8, 1.2);
    const bananaPlate = V(0, plateY - 0.005, PZ + 0.02);
    const bananaRest = V(COL.b.x, 0, COL.b.z + 1.0);
    const bob = (ph) => Math.sin(t * 1.1 + ph) * 0.04;
    const bananaQ = new THREE.Euler();
    const bananaInQuestion = new THREE.Euler(0.95, -0.25 + t * 0.12, -0.55);
    let bp;
    if (t < K2.bananaFly[0]) {
      bp = bananaHover.clone().add(V(0, bob(0), 0));
      bananaQ.copy(bananaInQuestion);
    } else if (t < K2.bananaFly[1]) {
      const k = ease.inOut(seg(t, ...K2.bananaFly));
      bp = bez(bananaHover, V(0.2, 4.4, 1.9), bananaPlate, k);
      bananaQ.set(lerp(0.95 + 0.0, 0, k), lerp(-0.25 + K2.bananaFly[0] * 0.12, 0.25, k), lerp(-0.55, 0, k));
    } else if (t < K2.bananaOff[0]) {
      bp = bananaPlate.clone();
      bananaQ.set(0, 0.25, 0);
    } else {
      const k = ease.inOut(seg(t, ...K2.bananaOff));
      bp = bez(bananaPlate, V(3.2, 4.4, 1.2), bananaRest, k);
      bananaQ.set(0, lerp(0.25, 1.15, k), 0);
    }
    // the plate dips as food lands
    banana.group.position.copy(bp);
    banana.group.rotation.copy(bananaQ);
    const bananaOn = t < K2.compareOut[1];
    banana.group.visible = bananaOn;
    const bOut = 1 - prog(t, ...K2.compareOut, ease.in);
    banana.group.scale.setScalar(bOut);
    bananaShadow.position.set(bananaRest.x, 0.003, bananaRest.z);
    bananaShadow.rotation.z = -1.15;
    setOpacity(bananaShadow, prog(t, K2.bananaOff[1] - 0.3, K2.bananaOff[1]) * bOut);

    // ---- biscuits
    const bisHover = V(0.02, 6.55, 1.2);
    const bisWait = V(0.9, 9.2, 1.4);
    const bisPlate = V(0, plateY, PZ);
    const bisRest = V(COL.c.x, 0, COL.c.z + 1.0);
    let cp;
    const cq = new THREE.Euler(0.35, t * 0.25, 0.1);
    if (t < K2.bananaFly[0]) cp = bisHover.clone().add(V(0, bob(2), 0));
    else if (t < K2.biscuitFly[0]) cp = bez(bisHover, V(0.6, 7.0, 1.3), bisWait, ease.inOut(seg(t, K2.bananaFly[0], K2.bananaFly[0] + 1.8)));
    else if (t < K2.biscuitFly[1]) {
      const k = ease.inOut(seg(t, ...K2.biscuitFly));
      cp = bez(bisWait, V(0.3, 3.6, 1.4), bisPlate, k);
      cq.set(lerp(0.35, 0, k), t * 0.25 * (1 - k) + 0.6 * k, lerp(0.1, 0, k));
    } else if (t < K2.biscuitOff[0]) { cp = bisPlate.clone(); cq.set(0, 0.6, 0); } else {
      const k = ease.inOut(seg(t, ...K2.biscuitOff));
      cp = bez(bisPlate, V(4.2, 4.0, 1.0), bisRest, k);
      cq.set(0, 0.6 + k, 0);
    }
    biscuits.group.position.copy(cp);
    biscuits.group.rotation.copy(cq);
    biscuits.group.visible = t < K2.compareOut[1];
    biscuits.group.scale.setScalar(bOut);
    biscuitShadow.position.set(bisRest.x, 0.003, bisRest.z);
    setOpacity(biscuitShadow, prog(t, K2.biscuitOff[1] - 0.3, K2.biscuitOff[1]) * bOut);

    // plate dip when anything lands
    const lands = [K2.bananaFly[1], K2.biscuitFly[1], K2.rice[1], K2.chicken[1]];
    let dip = 0;
    lands.forEach((l) => { const d = t - l; if (d > 0 && d < 0.6) dip = d < 0.1 ? -0.02 * ease.out(d / 0.1) : -0.02 * (1 - ease.inOut((d - 0.1) / 0.5)); });
    sc.plateGroup.position.y = SCALE.plateBase + dip;
    meal.position.y = plateY + dip;

    // ---- the coins drop, one for each 10 kcal in 100 g
    const coinsOn = t >= K2.coins[0] - 0.5 && t < K2.compareOut[1];
    coinsB.visible = coinsC.visible = coinsOn;
    const colOut = 1 - prog(t, ...K2.compareOut, ease.in);
    const drop = (mesh, n, base, i0) => {
      for (let j = 0; j < n; j++) {
        const land = K2.coins[0] + j * 0.052 + (i0 ? 0.0 : 0.0);
        const k = seg(t, land - 0.3, land);
        const y = (j + 0.5) * COL.step - 0.009 + (1 - ease.in(k)) * 2.2;
        const s = k > 0 ? 1 : 0;
        tmpQ.setFromEuler(new THREE.Euler(0, j * 0.7, 0));
        tmpS.set(s * colOut, s * colOut, s * colOut);
        tmpM.compose(V(base.x, y * colOut, base.z), tmpQ, tmpS);
        mesh.setMatrixAt(j, tmpM);
      }
      mesh.instanceMatrix.needsUpdate = true;
    };
    if (coinsOn) {
      drop(coinsB, nB, COL.b, 0);
      drop(coinsC, nC, COL.c, 1);
    }
    const cShadow = prog(t, K2.coins[0], K2.coins[0] + 0.4) * colOut;
    setOpacity(colShadowB, cShadow);
    setOpacity(colShadowC, cShadow);

    // ---- the plate, food by food
    const mealOn = t >= K2.rice[0] - 0.2 && t < K2.dayIn[0] + 0.6;
    meal.visible = mealOn;
    const mealOut = 1 - prog(t, K2.dayIn[0] - 0.2, K2.dayIn[0] + 0.5, ease.in);
    meal.scale.setScalar(mealOut);
    const dropIn = (m, a0, a1, h = 2.4) => {
      const k = ease.in(seg(t, a0, a1));
      m.visible = t >= a0;
      m.position.copy(m.userData.home).add(V(0, (1 - k) * h, 0));
      m.rotation.copy(m.userData.rot);
      m.rotation.y += (1 - k) * 1.2;
    };
    if (mealOn) {
      dropIn(apple, ...K2.rice);
      dropIn(kiwi, ...K2.chicken);
      lycheeMeshes.forEach((l) => dropIn(l, K2.salad[0] + l.userData.delay, K2.salad[0] + l.userData.delay + 0.42, 2.0));
    }
    // what the scale reads: each food's own grams, settling like a real reading
    const appleG = t > K2.rice[1] ? reading(t, K2.rice[1], PLATE[0].grams) : 0;
    const kiwiG = t > K2.chicken[1] ? reading(t, K2.chicken[1], PLATE[1].grams) : 0;
    const lycheeG = lycheeMeshes.reduce((sum, l) => sum + (t > K2.salad[0] + l.userData.delay + 0.42 ? PLATE[2].grams / 4 : 0), 0);
    info.plateGrams = appleG + kiwiG + lycheeG;
    info.added = [appleG, kiwiG, lycheeG];

    // ---- the scale's touchscreen, through every act
    let st;
    const bl = K2.bananaFly[1];
    const cl = K2.biscuitFly[1];
    if (t < bl) st = { screen: 'weigh', weight: 0, stable: false };
    else if (t < K2.bananaFlash) st = { screen: 'weigh', weight: reading(t, bl, BANANA.grams), stable: t > bl + 1.4 };
    else if (t < K2.bananaResult) st = { screen: 'analyzing', weight: BANANA.grams, frame: Math.floor(t * 3) % 3 };
    else if (t < K2.bananaOff[0] + 0.5) st = { screen: 'result', r: BANANA, status: 'Sent to app' };
    else if (t < cl) st = { screen: 'weigh', weight: 0, stable: false };
    else if (t < K2.biscuitFlash) st = { screen: 'weigh', weight: reading(t, cl, BISCUIT.grams), stable: t > cl + 1.4 };
    else if (t < K2.biscuitResult) st = { screen: 'analyzing', weight: BISCUIT.grams, frame: Math.floor(t * 3) % 3 };
    else if (t < K2.biscuitOff[0] + 0.5) st = { screen: 'result', r: BISCUIT, status: 'Sent to app' };
    else if (t < 49.6) st = { screen: 'weigh', weight: info.plateGrams ?? 0, stable: false, status: 'Scale ready' };
    else if (t < 64) st = { screen: 'link', linked: t >= K2.linked };
    else if (t < 80) st = { screen: 'weigh', weight: 0, stable: true };
    else st = { screen: 'result', r: BISCUIT, status: 'Sent to app' };
    screenTex.draw(st);

    // the resting ring
    let rp = 0;
    let ro = 0;
    [K2.ring1, K2.ring2, K2.ring3].forEach(([a, b]) => {
      if (t > a - 0.3 && t < b + 0.6) {
        rp = seg(t, a, b);
        ro = env(t, a - 0.3, a, b + 0.1, b + 0.6);
      }
    });
    ringMat.uniforms.uP.value = rp;
    ringMat.uniforms.uO.value = ro;
    ring.visible = ro > 0.003;

    // ---- the phone
    const phoneOn = t >= K2.phoneIn[0] && t < K2.linkOut[1] + 0.2;
    phone.group.visible = phoneOn;
    tube.visible = false;
    pulses.forEach((p) => { p.visible = false; });
    if (phoneOn) {
      const facing = (p) => { phone.group.lookAt(cam.position.clone().lerp(p, 0)); };
      if (t < K2.away[0]) {
        const k = ease.out(seg(t, ...K2.phoneIn));
        const p = P_START.clone().add(V((1 - k) * 2.4, (1 - k) * -0.6, (1 - k) * 0.6));
        p.y += Math.sin(t * 1.3) * 0.01;
        phone.group.position.copy(p);
        facing(p);
        phone.group.rotateY(-0.18);
        phone.group.rotateZ(lerp(-0.25, -0.08, k));
      } else {
        // up along the line, which draws itself behind
        const k = ease.inOut(seg(t, ...K2.away));
        const kk = 0.12 + 0.88 * k;
        const p = linkCurve.getPointAt(kk);
        if (k < 0.12) p.lerp(P_START, 1 - k / 0.12);
        p.y += Math.sin(t * 1.1) * 0.03 * k;
        phone.group.position.copy(p);
        facing(p);
        phone.group.rotateY(lerp(-0.18, 0.22, k));
        phone.group.rotateZ(lerp(-0.08, 0.05, k));
        phone.group.scale.setScalar(1 + k * 0.3);
        tube.visible = true;
        tubeGeo.setDrawRange(0, Math.floor(kk * 200) * 8 * 6);
        tube.material.opacity = 1 - prog(t, ...K2.linkOut);
        // the weight travelling up to the phone, again and again
        if (k >= 1) {
          pulses.forEach((s, i) => {
            const u = ((t - K2.away[1]) * 0.42 + i / pulses.length) % 1;
            s.visible = true;
            s.position.copy(linkCurve.getPointAt(u));
            s.material.opacity = Math.sin(Math.PI * u) * (1 - prog(t, ...K2.linkOut));
          });
        }
      }
      if (t >= K2.away[1]) phone.group.scale.setScalar(1.3);
      const pOut = 1 - prog(t, ...K2.linkOut, ease.in);
      if (pOut < 1) phone.group.scale.multiplyScalar(pOut);
      phone.group.visible = pOut > 0.003;
      let ps;
      if (t < K2.scan[0]) ps = { screen: 'scan', k: 0 };
      else if (t < K2.linked) ps = { screen: 'scan', k: seg(t, ...K2.scan) };
      else ps = { screen: 'linked', weight: info.plateGrams, fresh: t < K2.linked + 0.8 ? Math.floor((t - K2.linked) * 10) : 9 };
      phoneScreen.draw(ps);
      info.phone = project(phone.group.position);
      info.phoneTop = project(phone.group.position.clone().add(V(0, phone.H * 0.5 * phone.group.scale.y, 0)));
    }
    // the plate stays on through the phone, then is cleared for the day

    // ---- the day
    const dialO = env(t, K2.dayIn[0], K2.dayIn[1] + 1, K2.dayOut[0], K2.dayOut[1]);
    dial.material.opacity = dialO * 0.8;
    dial.visible = dialO > 0.003;
    if (dialO > 0) {
      const at = (hh, r = DIAL_R) => project(hourDir(hh).multiplyScalar(r));
      info.dial = {
        hours: [0, 6, 12, 18].map((hh) => ({ h: hh, ...at(hh, DIAL_R + 0.62) })),
        meals: [8, 14, 20].map((hh) => at(hh, DIAL_R)),
        lunch: at(14, DIAL_R),
        tip: at(h, DIAL_R),
        h,
      };
    }

    // ---- the logo
    const logoOn = t >= K2.outroIn[0];
    logo.root.visible = logoOn;
    logoLight.intensity = 0;
    if (logoOn) {
      const k = prog(t, 80.4, 82.4);
      logoLight.intensity = 1.2 * k;
      logo.root.position.set(0, 1.9, -8);
      logo.root.scale.setScalar(0.34 * lerp(0.92, 1, ease.out(k)));
      logo.spin.rotation.set(0.12, Math.sin((t - 80) * 0.5) * 0.35, 0);
      logo.star.position.y = (1 - ease.out(seg(t, 81.0, 82.2))) * 1.2;
      logo.star.rotation.z = 0;
      logo.bowl.position.y = 0;
      logo.starPivot.position.y = logo.starRestY;
      setOpacity(logo.root, k);
    }

    // ---- what the text needs
    if (t < 9) {
      info.qBanana = project(banana.group.position.clone().add(V(0.15, 0.62, 0)));
      info.qBiscuit = project(biscuits.group.position.clone().add(V(0, -0.12, 0)));
    }
    if (t < 31.5) {
      const top = (o, hgt) => project(o.position.clone().add(V(0, hgt, 0)));
      info.banana = project(banana.group.position.clone().add(V(0, 0.2, 0)));
      info.bananaLow = project(bananaRest.clone().add(V(0, 0, 0.45)));
      info.biscuitLow = project(bisRest.clone().add(V(0, 0, 0.45)));
      info.colB = top({ position: COL.b }, nB * COL.step);
      info.colC = top({ position: COL.c }, nC * COL.step);
    }
    info.lens = project(SCALE.camera);
  }

  function setSize(cssW, cssH, ratio) {
    renderer.setPixelRatio(ratio);
    renderer.setSize(cssW, cssH, false);
  }
  function render(t) {
    hemi.intensity = L.hemi;
    sky.intensity = 0;
    update(t);
    renderer.render(scene, cam);
  }

  // ---------------- film quality: many samples per frame (see cinema.js)
  const cinema = createCinema(renderer);
  const blobs = [scaleShadow, bananaShadow, biscuitShadow, colShadowB, colShadowC];
  function renderFilm(t, n = 32, fps = 30) {
    const dome = domeSamples(n);
    const lens = discSamples(n, 2.1);
    const area = discSamples(n, 4.4);
    const order = Array.from({ length: n }, (_, i) => (i * 7) % n);   // decorrelate the patterns
    const shutter = 0.5 / fps;                                        // a 180° shutter
    cinema.render(scene, cam, n, (i) => {
      const ts = t + ((i + 0.5) / n - 0.5) * shutter;
      update(ts);
      // the softbox: about 1.8 units across at its distance
      const right = V(1, 0, 0).cross(sun.position.clone().sub(sun.target.position)).normalize();
      const up2 = sun.position.clone().sub(sun.target.position).normalize().cross(right).normalize();
      const a = area[order[i]];
      sun.position.addScaledVector(right, a[0] * 1.8).addScaledVector(up2, a[1] * 1.8);
      sun.shadow.radius = 1.5;
      // the room's own light, from all round, with its shadows
      const d = dome[i];
      sky.target.position.copy(focus).setY(0);
      sky.position.copy(sky.target.position).addScaledVector(d, 30);
      sky.intensity = L.sky * (t >= 64 && t < 80.5 ? 0.85 : 1);
      hemi.intensity = 0.06;
      blobs.forEach((b) => { b.material.opacity = 0; });
      // a real lens: wider for close shots, so the far wall softens
      // focus on the phone while it is in the shot, otherwise on what the camera looks at
      const fp = phone.group.visible && t >= K2.phoneIn[0] ? phone.group.position.clone() : focus.clone();
      const dist = cam.position.distanceTo(fp);
      lensShift(cam, fp, Math.min(0.16, dist * 0.0075), lens[order[(i + 3) % n]]);
    });
    sun.shadow.radius = 4;
    sky.intensity = 0;
    hemi.intensity = L.hemi;
  }
  if (q.has('debug')) window.__w2 = { scene, cam, sc, banana, biscuits, apple, kiwi, phone };
  return { render, renderFilm, setSize, screen: info, renderer };
}
