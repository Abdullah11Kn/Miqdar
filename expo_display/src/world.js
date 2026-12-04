// The 3D film: a studio with the Miqdar scale, the pomegranate and the logo, lit and shot from t alone.
import * as THREE from 'three';
import { RoomEnvironment } from 'three/examples/jsm/environments/RoomEnvironment.js';
import { buildScale, buildPomegranate, buildLogo, SCALE, FRUIT, GREEN } from './models.js';
import { createScreen } from './screen.js';
import { loadScan, loadStudio } from './assets.js';
import { createCinema, discSamples, lensShift } from './cinema.js';
import { K, READING, STAGE_W, STAGE_H, lerp, seg, prog, env, ease, reading, track, rng } from './anim.js';

const V = (x, y, z) => new THREE.Vector3(x, y, z);
const q = new URLSearchParams(location.search);
// Light levels, tuned by eye against screenshots; ?key=…&rimL=… overrides for tuning.
const L = Object.fromEntries(Object.entries({ key: 70, rimL: 55, rimR: 40, fill: 0.25, env: 0.22, cam: 1.6 })
  .map(([k, v]) => [k, q.has(k) ? Number(q.get(k)) : v]));

export async function createWorld(canvas) {
  // Drawn straight to the screen, with the GPU's own antialiasing: a post-processing chain cost about 20 ms a frame
  // at 1440 × 2560 on an M1 for a barely visible bloom. The vignette and grain are done in the page instead.
  const renderer = new THREE.WebGLRenderer({ canvas, antialias: true, powerPreference: 'high-performance' });
  renderer.setClearColor(0x000000, 1);
  renderer.outputColorSpace = THREE.SRGBColorSpace;
  renderer.toneMapping = THREE.NeutralToneMapping;
  renderer.toneMappingExposure = 1.0;
  renderer.shadowMap.enabled = true;
  renderer.shadowMap.type = THREE.PCFShadowMap;

  const scene = new THREE.Scene();
  scene.background = new THREE.Color(0x000000);
  const pmrem = new THREE.PMREMGenerator(renderer);
  void pmrem;
  void RoomEnvironment;
  // A real small photo studio, captured as light (Poly Haven, CC0), for the reflections and the fill.
  scene.environment = await loadStudio(renderer, 'small');

  const cam = new THREE.PerspectiveCamera(32, STAGE_W / STAGE_H, 0.05, 80);
  scene.add(cam);

  // ---------------- studio
  const floor = new THREE.Mesh(
    new THREE.CircleGeometry(30, 96),
    new THREE.MeshStandardMaterial({ color: '#161616', roughness: 0.82, metalness: 0 }),
  );
  floor.rotation.x = -Math.PI / 2;
  floor.receiveShadow = true;
  scene.add(floor);

  const key = new THREE.SpotLight('#fff7ee', 0, 0, 0.42, 0.85, 2);
  key.position.set(3.2, 8.2, 4.2);
  key.target.position.set(0, 1.4, -0.2);
  key.castShadow = true;
  key.shadow.mapSize.set(1536, 1536);
  key.shadow.bias = -0.0003;
  key.shadow.normalBias = 0.02;
  key.shadow.radius = 4;
  const rimL = new THREE.SpotLight('#e8f0ff', 0, 0, 0.5, 0.7, 2);
  rimL.position.set(-5.5, 4.2, -4.6);
  rimL.target.position.set(0, 1.6, 0);
  const rimR = new THREE.SpotLight('#fff1e2', 0, 0, 0.5, 0.7, 2);
  rimR.position.set(5.2, 3.6, -4.2);
  rimR.target.position.set(0, 1.6, 0);
  const fill = new THREE.DirectionalLight('#ffffff', 0);
  fill.position.set(-2, 1.5, 6);
  const sweep = new THREE.PointLight('#ffffff', 0, 9, 2);
  scene.add(key, key.target, rimL, rimL.target, rimR, rimR.target, fill, sweep);

  // Light that travels with the camera, for the logo.
  const camLight = new THREE.DirectionalLight('#ffffff', 0);
  camLight.position.set(-3, 4, 6);
  camLight.target.position.set(0, 0, -10);
  cam.add(camLight, camLight.target);

  // ---------------- the scale, the fruit, the logo
  const screenTex = createScreen(renderer);
  const sc = buildScale(screenTex.texture);
  scene.add(sc.root);
  const fruit = buildPomegranate();
  // The rind is a photo-scanned pomegranate (Poly Haven "Food Pomegranate 01", CC0), sized to the real 211 g one.
  {
    const scan = (await loadScan('pomegranate')).clone();
    const bb = new THREE.Box3().setFromObject(scan);
    const k = (FRUIT.R * 2) / (bb.max.y - bb.min.y);
    scan.scale.setScalar(k);
    scan.position.set(-(bb.min.x + bb.max.x) / 2 * k, -bb.min.y * k - FRUIT.R * 0.9, -(bb.min.z + bb.max.z) / 2 * k);
    [fruit.rind, fruit.inner, fruit.rim, fruit.membrane].forEach((m) => { m.visible = false; m.userData.keepHidden = true; });
    fruit.shell.add(scan);
    scan.traverse((m) => { if (m.isMesh) fruit.shellGhost.geometry = m.geometry.clone().applyMatrix4(new THREE.Matrix4().compose(scan.position, new THREE.Quaternion(), new THREE.Vector3(k, k, k))); });
  }
  scene.add(fruit.group);
  // The seeds are placed in world space (they leave the fruit), so they live in the scene itself.
  scene.add(fruit.arils);
  const logo = buildLogo();
  cam.add(logo.root);
  const glowTex = new THREE.CanvasTexture((() => {
    const c = document.createElement('canvas');
    c.width = c.height = 256;
    const g = c.getContext('2d');
    const gr = g.createRadialGradient(128, 128, 0, 128, 128, 128);
    gr.addColorStop(0, 'rgba(255,255,255,1)');
    gr.addColorStop(0.35, 'rgba(255,255,255,0.35)');
    gr.addColorStop(1, 'rgba(255,255,255,0)');
    g.fillStyle = gr;
    g.fillRect(0, 0, 256, 256);
    return c;
  })());
  const glow = new THREE.Sprite(new THREE.SpriteMaterial({ map: glowTex, color: GREEN, blending: THREE.AdditiveBlending, depthWrite: false, transparent: true }));
  logo.starPivot.add(glow);

  // The flash from the scale's camera.
  const flashLight = new THREE.PointLight('#ffffff', 0, 6, 1.5);
  flashLight.position.copy(SCALE.camera).add(V(0, -0.1, 0));
  const flashGlow = new THREE.Sprite(new THREE.SpriteMaterial({ map: glowTex, color: '#ffffff', blending: THREE.AdditiveBlending, depthWrite: false, transparent: true }));
  flashGlow.position.copy(SCALE.camera).add(V(0, -0.04, 0.02));
  sc.root.add(flashLight, flashGlow);

  // ---------------------------------------------------------------- helpers
  const screenInfo = {};
  const project = (v) => {
    const p = v.clone().project(cam);
    return { x: (p.x + 1) / 2 * STAGE_W, y: (1 - p.y) / 2 * STAGE_H };
  };
  /** A point in front of the camera that lands on stage pixel (x, y), at distance D along the view. */
  const atStage = (x, y, D) => {
    const dir = V((x / STAGE_W) * 2 - 1, 1 - (y / STAGE_H) * 2, 0.5).unproject(cam).sub(cam.position).normalize();
    const fwd = V(0, 0, -1).applyQuaternion(cam.quaternion);
    return cam.position.clone().addScaledVector(dir, D / dir.dot(fwd));
  };
  const setOpacity = (obj, o) => {
    obj.visible = o > 0.003;
    obj.traverse((m) => {
      if (!m.material || m.material.isShaderMaterial) return;
      if (m.userData.baseOpacity === undefined) m.userData.baseOpacity = m.material.opacity;
      m.material.transparent = o < 1 || m.userData.baseOpacity < 1;
      m.material.opacity = o * m.userData.baseOpacity;
      m.material.depthWrite = o > 0.5;
    });
  };

  // ---------------------------------------------------------------- camera
  const P = SCALE.plateTop;
  const PZ = SCALE.plateZ;
  const shots = [
    { t: 0, pos: [0, 2, 9], target: [0, 2, 0], fov: 32 },
    { t: 14.79, pos: [0, 2, 9], target: [0, 2, 0], fov: 32 },
    // reveal: close and low on the front, then back to see all of it, then round to the right
    { t: 14.8, pos: [-2.0, 0.65, 5.4], target: [0, 0.75, 0.8], fov: 34 },
    { t: 21.5, pos: [-4.3, 2.1, 10.2], target: [0, 1.4, 0], fov: 32 },
    { t: 29.0, pos: [3.8, 2.6, 10.4], target: [0, 1.4, -0.1], fov: 32 },
    // inside: three-quarters, a little higher
    { t: 32.0, pos: [6.6, 4.3, 9.8], target: [0, 1.35, -0.2], fov: 32 },
    { t: 40.0, pos: [6.1, 4.6, 10.2], target: [0, 1.35, -0.2], fov: 32 },
    // weigh: from above the plate
    { t: 43.0, pos: [2.3, 9.6, 10.6], target: [0, 1.35, -0.2], fov: 30 },
    { t: 53.99, pos: [1.7, 9.3, 10.0], target: [0, 1.38, -0.2], fov: 30, ease: ease.linear },
    // the scale's own camera, looking straight down
    { t: 54.0, pos: [SCALE.camera.x, SCALE.camera.y + 0.25, SCALE.camera.z], target: [0, P, PZ + 0.001], fov: 84 },
    { t: 60.99, pos: [SCALE.camera.x, SCALE.camera.y + 0.05, SCALE.camera.z], target: [0, P, PZ + 0.001], fov: 78, ease: ease.linear },
    // know: close on the fruit
    { t: 61.0, pos: [3.3, 2.55, 3.2], target: [0, P + 0.42, PZ], fov: 32 },
    { t: 75.9, pos: [3.6, 2.75, 3.8], target: [0, P + 0.47, PZ], fov: 32, ease: ease.linear },
    { t: 76.0, pos: [0, 2, 9], target: [0, 2, 0], fov: 32 },
    { t: 88.99, pos: [0, 2, 9], target: [0, 2, 0], fov: 32 },
    // outro: the whole scale, turning, under the logo
    { t: 89.0, pos: [-3.5, 2.9, 13.6], target: [0, 0.95, -0.2], fov: 32 },
    { t: 100, pos: [-1.3, 3.2, 14.4], target: [0, 0.95, -0.2], fov: 32, ease: ease.linear },
  ];
  const currentFocus = new THREE.Vector3();
  function placeCamera(t) {
    const s = track(shots, t);
    cam.position.set(...s.pos);
    cam.fov = s.fov;
    cam.updateProjectionMatrix();
    // Looking straight down: keep the arm's side at the top of the frame.
    if (t >= K.povCut && t < 61) cam.up.set(0, 0, -1);
    else cam.up.set(0, 1, 0);
    cam.lookAt(...s.target);
    currentFocus.set(...s.target);
    cam.updateMatrixWorld(true);
  }

  // ---------------------------------------------------------------- the seeds' formations
  const N = fruit.homes.length;
  const r = rng(9);
  // "88", sampled from the glyphs in Thmanyah Sans Bold, in stage pixels.
  const glyph = (() => {
    const c = document.createElement('canvas');
    c.width = 1200;
    c.height = 760;
    const g = c.getContext('2d');
    g.fillStyle = '#fff';
    g.font = "700 660px 'Thmanyah Sans'";
    g.textAlign = 'center';
    g.textBaseline = 'middle';
    g.fillText(String(READING.kcal), 600, 400);
    const d = g.getImageData(0, 0, c.width, c.height).data;
    let area = 0;
    for (let i = 3; i < d.length; i += 4) if (d[i] > 128) area++;
    const step = Math.sqrt(area / N) * 0.93;
    const pts = [];
    for (let y = 0, row = 0; y < c.height; y += step * 0.866, row++) {
      for (let x = (row % 2) * step / 2; x < c.width; x += step) {
        if (d[(Math.floor(y) * c.width + Math.floor(x)) * 4 + 3] > 128) pts.push([x, y]);
      }
    }
    while (pts.length > N) pts.splice(Math.floor(r() * pts.length), 1);
    while (pts.length < N) {
      const q = pts[Math.floor(r() * pts.length)];
      pts.push([q[0] + (r() - 0.5) * step * 0.4, q[1] + (r() - 0.5) * step * 0.4]);
    }
    // Glyph box 1200 × 760 → stage, centred at (540, 880), at 0.62 scale.
    return pts.map(([x, y]) => [540 + (x - 600) * 0.62, 880 + (y - 400) * 0.62]);
  })();
  // Bars: carbs, sugar, protein, fat, each as many seeds as its share of the grams.
  const BAR = { base: 1270, cols: [300, 460, 620, 780], cell: 25, w: 4, d: 3 };
  const grams = [READING.carbs, READING.sugar, READING.protein, READING.fat];
  const total = grams.reduce((a, b) => a + b, 0);
  const counts = grams.map((g) => Math.round((g / total) * N));
  counts[0] += N - counts.reduce((a, b) => a + b, 0);
  const barSlots = [];
  counts.forEach((c, ci) => {
    for (let i = 0; i < c; i++) {
      const layer = Math.floor(i / (BAR.w * BAR.d));
      const inLayer = i % (BAR.w * BAR.d);
      const ix = inLayer % BAR.w;
      const iz = Math.floor(inLayer / BAR.w);
      barSlots.push({ x: BAR.cols[ci] + (ix - (BAR.w - 1) / 2) * BAR.cell, y: BAR.base - layer * BAR.cell * 0.92 - BAR.cell / 2, dz: (iz - 1) * 0.07 });
    }
  });
  const barHeights = counts.map((c) => Math.ceil(c / (BAR.w * BAR.d)) * BAR.cell * 0.92);
  // The seeds nearest the top of the fruit go first, to the top of the number.
  const order = fruit.homes.map((h, i) => i).sort((a, b) => fruit.homes[b].y - fruit.homes[a].y);
  const rank = new Array(N);
  order.forEach((idx, k) => { rank[idx] = k; });
  const glyphOrder = glyph.map((p, i) => i).sort((a, b) => glyph[a][1] - glyph[b][1]);

  const tmpM = new THREE.Matrix4();
  const tmpQ = new THREE.Quaternion();
  const tmpE = new THREE.Euler();
  const tmpS = new THREE.Vector3();
  const bez = (a, b, c, k) => a.clone().multiplyScalar((1 - k) * (1 - k)).addScaledVector(b, 2 * (1 - k) * k).addScaledVector(c, k * k);

  // ---------------------------------------------------------------- per frame
  function update(t) {
    placeCamera(t);

    // ---- lights
    const studio = ((t >= 14.8 && t < 76) || t >= 89) && t < K.fade[1];
    const rimK = t < 76 ? prog(t, ...K.rimOn) : prog(t, 89, 90.6);
    const keyK = t < 76 ? prog(t, ...K.keyOn) : prog(t, 89.4, 91.2);
    const fadeOut = 1 - prog(t, ...K.fade);
    const povDim = t >= K.povCut && t < 61 ? 0.75 : 1;
    // While the seeds make the numbers, the scale falls back into shadow so they stand out.
    const spot = 1 - 0.72 * env(t, K.fly88[0], K.fly88[1], K.knowOut[0], K.knowOut[1]);
    rimL.intensity = L.rimL * rimK * fadeOut * (0.5 + 0.5 * spot);
    rimR.intensity = L.rimR * rimK * fadeOut * (0.5 + 0.5 * spot);
    key.intensity = L.key * keyK * fadeOut * povDim * spot;
    fill.intensity = L.fill * keyK * fadeOut;
    scene.environmentIntensity = studio ? L.env * keyK * fadeOut * (0.45 + 0.55 * spot) + 0.02 : 0.3;
    floor.visible = studio;
    const sw = t < 40 ? seg(t, 17.6, 21.8) : seg(t, 91.0, 95.0);
    sweep.position.set(lerp(-3.5, 3.5, ease.inOut(sw)), 2.6, 2.4);
    sweep.intensity = (t < 40 ? 6 : 1.5) * Math.sin(Math.PI * sw) * fadeOut;

    // ---- logo (camera space)
    const logoOn = t < K.logoOut[1] || t >= K.outroIn[0];
    logo.root.visible = logoOn;
    camLight.intensity = 0;
    if (logoOn) {
      const intro = t < 20;
      const light = intro ? prog(t, 0.2, 2.4) * (1 - prog(t, ...K.logoOut)) : prog(t, 89.6, 91.4) * fadeOut;
      camLight.intensity = L.cam * light * (intro ? 1 : 0.35);
      if (intro) {
        const out = prog(t, ...K.logoOut, ease.in);
        logo.root.position.set(0, 0.55 + out * 0.5, -10);
        logo.root.scale.setScalar(1 + out * 0.15);
        logo.spin.rotation.set(0.1 * env(t, 0.2, 3, 6, 8), lerp(-0.95, 0, prog(t, 0.2, 6.5, ease.out)), 0);
        const fall = ease.in(seg(t, ...K.starFall));
        logo.star.position.y = (1 - fall) * 1.7;
        logo.star.rotation.z = (1 - ease.out(seg(t, K.starFall[0], K.starFall[1] + 0.4))) * Math.PI * 1.5;
        const d = t - K.starFall[1];
        const dipY = d < 0 || d > 0.6 ? 0 : d < 0.12 ? -0.05 * ease.out(d / 0.12) : -0.05 * (1 - ease.inOut((d - 0.12) / 0.48));
        logo.bowl.position.y = dipY;
        logo.starPivot.position.y = logo.starRestY + dipY;
        const starVis = t > K.starFall[0] ? prog(t, K.starFall[0], K.starFall[0] + 0.3) : 0;
        logo.star.visible = starVis > 0;
        logo.starMat.opacity = starVis;
        logo.starMat.transparent = starVis < 1;
        logo.starMat.emissiveIntensity = 0.4 * starVis * light;
        const pulse = t > K.starFall[1] ? Math.exp(-(t - K.starFall[1]) * 2.2) : 0;
        glow.material.opacity = (0.12 + 0.5 * pulse) * starVis * light;
        glow.scale.setScalar(0.9 + pulse * 1.5);
        glow.position.y = logo.star.position.y;
      } else {
        // Outro: above the scale, turning slowly.
        logo.root.position.set(0, 1.86, -8);
        logo.root.scale.setScalar(0.34);
        logo.spin.rotation.set(0.12, Math.sin((t - 89) * 0.5) * 0.35, 0);
        logo.star.position.y = 0;
        logo.star.rotation.z = 0;
        logo.bowl.position.y = 0;
        logo.starPivot.position.y = logo.starRestY;
        logo.star.visible = true;
        logo.starMat.opacity = 1;
        logo.starMat.transparent = false;
        logo.starMat.emissiveIntensity = 0.4 * light;
        glow.material.opacity = 0.25 * light;
        glow.scale.setScalar(0.9);
        glow.position.y = 0;
      }
      logo.bowl.visible = light > 0.003;
      if (!logo.bowl.visible) logo.star.visible = false;
    }

    // ---- the scale
    const scaleOn = studio;
    sc.root.visible = scaleOn;
    // Inside the arm for the camera's own view: hide the arm itself.
    sc.arm.visible = !(t >= K.povCut && t < 61);
    sc.root.rotation.y = t >= 89 ? lerp(-0.55, 0.35, seg(t, 89, 100)) : 0;

    // X-ray: the shell turns to glass, the parts lift apart, then it closes again.
    const xr = t < 50 ? env(t, ...K.xray, K.collapse[0], K.collapse[1] + 0.6) : 0;
    const sp = t < 50 ? env(t, ...K.spread, K.collapse[0], K.collapse[1]) : 0;
    const solid = 1 - xr;
    [sc.body, sc.panel, sc.plateGroup.children[0], ...sc.arm.children.slice(0, 3), sc.vents].forEach((m) => setOpacity(m, solid));
    sc.bodyGhost.material.uniforms.uOpacity.value = xr;
    sc.bodyGhost.visible = xr > 0.003;
    sc.plateGhost.material.uniforms.uOpacity.value = xr;
    sc.plateGhost.visible = xr > 0.003;
    sc.armGhost.children.forEach((g) => { g.material.uniforms.uOpacity.value = xr; });
    sc.armGhost.visible = xr > 0.003;
    sc.edges.material.opacity = xr * 0.45;
    sc.edges.visible = xr > 0.003;
    sc.inside.group.visible = xr > 0.003;
    const ib = (o) => o.userData.base;
    sc.inside.cell.position.y = ib(sc.inside.cell).y + sp * 0.3;
    sc.inside.pi.position.y = ib(sc.inside.pi).y - sp * 0.03;
    sc.inside.camMod.position.y = ib(sc.inside.camMod).y - sp * 0.22;
    sc.inside.hx.position.x = ib(sc.inside.hx).x + sp * 0.35;
    if (sc.screen.userData.z0 === undefined) sc.screen.userData.z0 = sc.screen.position.z;
    sc.screen.position.z = sc.screen.userData.z0 + sp * 0.4;
    sc.inside.tsBoard.position.copy(sc.screen.position).add(V(0, 0, -0.1 - sp * 0.3));
    sc.inside.tsBoard.rotation.set(Math.PI / 2 + sc.screen.rotation.x, 0, 0);
    sc.inside.wires.visible = sp < 0.05 && xr > 0.003;

    // The plate takes the fruit's weight.
    const dl = t - K.drop[1];
    const plateDip = dl < 0 || dl > 0.6 ? 0 : dl < 0.1 ? -0.025 * ease.out(dl / 0.1) : -0.025 * (1 - ease.inOut((dl - 0.1) / 0.5));
    sc.plateGroup.position.y = SCALE.plateBase + sp * 0.7 + plateDip;

    // The touchscreen, in the states the real one goes through.
    let st;
    if (t >= 89) st = { screen: 'result', r: READING, status: 'Sent to app' };
    else if (t < K.drop[1]) st = { screen: 'weigh', weight: 0, stable: false };
    else if (t < K.flash) st = { screen: 'weigh', weight: reading(t, K.drop[1], READING.grams), stable: t > K.drop[1] + 1.6 };
    else if (t < K.flash + 2.4) st = { screen: 'analyzing', weight: READING.grams, frame: Math.floor(t * 3) % 3 };
    else st = { screen: 'result', r: READING, status: 'Sent to app' };
    if (scaleOn) screenTex.draw(st);
    // The screen lights itself, so it fades with the film rather than with the lights.
    sc.display.material.color.setScalar(fadeOut * (t < 89 ? 1 : prog(t, 89, 90)));

    // The camera's flash
    const fl = t > K.flash && t < K.flash + 0.6 ? Math.exp(-(t - K.flash) * 8) : 0;
    flashLight.intensity = 6 * fl;
    flashGlow.material.opacity = fl;
    flashGlow.scale.setScalar(0.6 + fl * 0.8);
    flashGlow.visible = fl > 0.01;

    // ---- the pomegranate
    const fruitOn = scaleOn && ((t >= K.drop[0] && t < K.knowOut[1]) || t >= 89);
    fruit.group.visible = fruitOn;
    const plateY = sc.plateGroup.position.y + SCALE.plateT;
    const restY = plateY + FRUIT.R * 0.9;
    const fall = ease.in(seg(t, ...K.drop));
    if (t < 89) {
      fruit.group.position.set(0, lerp(restY + 2.4, restY, fall), SCALE.plateZ);
      fruit.group.rotation.set(0.04, 0.6 + (1 - fall) * 0.8, -0.03);   // crown up, as it sits on a plate
    } else {
      // on the turning scale
      const a = sc.root.rotation.y;
      fruit.group.position.set(Math.sin(a) * SCALE.plateZ, restY, Math.cos(a) * SCALE.plateZ);
      fruit.group.rotation.set(0.04, 0.6 + a, -0.03);
    }
    fruit.group.updateMatrixWorld(true);

    // Rind to glass: only the part you eat is counted.
    const peel = t < 89 ? env(t, ...K.peel, K.knowOut[0], K.knowOut[1]) : 0;
    setOpacity(fruit.shell, 1 - peel);
    // the glass rind steps back while the seeds make the numbers
    fruit.shellGhost.material.uniforms.uOpacity.value = peel * 0.9 * (1 - 0.75 * prog(t, K.fly88[0], K.fly88[1]));
    fruit.shellGhost.visible = peel > 0.003;

    // Seeds: in the fruit; then the calories; then the nutrients, as bars.
    const arilsOut = t >= K.fly88[0] && t < K.knowOut[1];
    const D = 3.3;
    const formScale = 0.36;
    const center = fruit.group.position.clone().add(V(0, 0.9, 0.6));
    for (let i = 0; i < N; i++) {
      const home = fruit.homes[i].clone().applyMatrix4(fruit.group.matrixWorld);
      let pos = home;
      let s = 1;
      const rr = fruit.rand[i];
      const spin = fruit.spins[i];
      tmpE.copy(spin);
      if (arilsOut) {
        const g = glyph[glyphOrder[rank[i]]];
        const p88 = atStage(g[0], g[1], D + (rr[0] - 0.5) * 0.12);
        const slot = barSlots[rank[i]];
        const pBar = atStage(slot.x, slot.y, D + slot.dz);
        const delay = (rank[i] / N) * 0.9;
        if (t < K.flyBars[0]) {
          const k = ease.inOut(seg(t, K.fly88[0] + delay * 0.8, K.fly88[1] + delay * 0.6));
          const ctrl = center.clone().add(V((rr[1] - 0.5) * 2.4, 0.6 + rr[2] * 1.2, (rr[3] - 0.5) * 1.6));
          pos = bez(home, ctrl, p88, k);
          pos.y += Math.sin(t * 1.6 + rr[0] * 6.28) * 0.006 * k;
          s = lerp(1, formScale, k);
          tmpE.set(spin.x + k * 3 + t * 0.4 * k, spin.y + t * 0.3 * k, spin.z);
        } else {
          const k = ease.inOut(seg(t, K.flyBars[0] + delay * 0.5, K.flyBars[1] + delay * 0.3));
          const ctrl = p88.clone().lerp(pBar, 0.5).add(V((rr[1] - 0.5) * 0.5, 0.25 + rr[2] * 0.3, 0.2));
          pos = bez(p88, ctrl, pBar, k);
          s = formScale * (1 - prog(t, K.knowOut[0], K.knowOut[1], ease.in));
          tmpE.set(spin.x + 3 + t * 0.4 * (1 - k), spin.y + t * 0.3 * (1 - k), spin.z);
        }
      }
      tmpQ.setFromEuler(tmpE);
      tmpS.setScalar(s);
      tmpM.compose(pos, tmpQ, tmpS);
      fruit.arils.setMatrixAt(i, tmpM);
    }
    fruit.arils.instanceMatrix.needsUpdate = true;
    fruit.arils.visible = fruitOn;
    fruit.arils.material.emissiveIntensity = 0.45 + 0.75 * (1 - spot);

    // ---- what the text layer needs
    if (t >= K.callouts[0] - 1 && t < K.collapse[1]) {
      const w = (o, off = V(0, 0, 0)) => project(o.getWorldPosition(V(0, 0, 0)).add(off));
      screenInfo.callouts = {
        cam: w(sc.inside.camMod),
        cell: w(sc.inside.cell, V(-0.45, 0, 0)),
        hx: w(sc.inside.hx),
        pi: w(sc.inside.pi, V(-0.2, 0, 0)),
        screen: w(sc.screen),
      };
    }
    if (t >= K.povCut && t < 61) {
      const c = fruit.group.position;
      const pts = [V(FRUIT.R, 0, 0), V(-FRUIT.R, 0, 0), V(0, 0, FRUIT.R), V(0, 0, -FRUIT.R)].map((o) => project(c.clone().add(o)));
      const xs = pts.map((q) => q.x);
      const ys = pts.map((q) => q.y);
      screenInfo.fruitBox = { x0: Math.min(...xs), x1: Math.max(...xs), y0: Math.min(...ys), y1: Math.max(...ys) };
    }
    if (t >= K.drop[1] && t < K.povCut) screenInfo.lens = project(SCALE.camera);
    screenInfo.bars = { cols: BAR.cols, base: BAR.base, heights: barHeights, width: BAR.cell * BAR.w };
  }

  function setSize(cssW, cssH, ratio) {
    renderer.setPixelRatio(ratio);
    renderer.setSize(cssW, cssH, false);
  }

  function render(t) {
    update(t);
    renderer.render(scene, cam);
  }

  // ---------------- film quality: many samples per frame (see cinema.js)
  const cinema = createCinema(renderer);
  function renderFilm(t, n = 32, fps = 30) {
    const lens = discSamples(n, 2.1);
    const area = discSamples(n, 4.4);
    const order = Array.from({ length: n }, (_, i) => (i * 7) % n);
    const shutter = 0.5 / fps;
    const lights = [key, rimL, rimR];
    cinema.render(scene, cam, n, (i) => {
      update(t + ((i + 0.5) / n - 0.5) * shutter);
      // the lights are softboxes about a metre across: move each over its face
      const a = area[order[i]];
      lights.forEach((l, j) => {
        const dir = l.position.clone().sub(l.target.position).normalize();
        const right = new THREE.Vector3(0, 1, 0).cross(dir).normalize();
        const up = dir.clone().cross(right).normalize();
        const sgn = j % 2 ? -1 : 1;
        l.position.addScaledVector(right, a[0] * 1.1 * sgn).addScaledVector(up, a[1] * 1.1);
      });
      key.shadow.radius = 1.5;
      const target = new THREE.Vector3();
      cam.getWorldDirection(target);
      // while the seeds form the numbers, focus on them (they fly to 3.3 in front of the camera)
      if (t >= K.fly88[0] + 0.6 && t < K.knowOut[1]) {
        currentFocus.copy(cam.position).addScaledVector(target, 3.3);
      }
      const focusDist = currentFocus.distanceTo(cam.position);
      lensShift(cam, currentFocus, Math.min(0.14, focusDist * 0.006), lens[order[(i + 3) % n]]);
    });
    key.shadow.radius = 4;
  }

  if (q.has('debug')) window.__w = { fruit, sc, cam, scene };
  return { render, renderFilm, setSize, screen: screenInfo, renderer };
}
