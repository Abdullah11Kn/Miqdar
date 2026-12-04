// Film 2's models, built in code: a banana, a stack of orange-cream biscuits, kabsa rice grain by grain, a roast
// chicken piece, salad slices, a phone, and the coins of the calorie columns. Units: 1 = 10 cm, as in models.js.
import * as THREE from 'three';
import { RoundedBoxGeometry } from 'three/examples/jsm/geometries/RoundedBoxGeometry.js';
import { rng } from '../anim.js';

function noise2(seed = 3) {
  const r = rng(seed);
  const N = 256;
  const v = new Float32Array(N * N).map(() => r());
  const at = (x, y) => v[((y & (N - 1)) * N) + (x & (N - 1))];
  const sm = (k) => k * k * (3 - 2 * k);
  return (x, y) => {
    const xi = Math.floor(x);
    const yi = Math.floor(y);
    const fx = sm(x - xi);
    const fy = sm(y - yi);
    const a = at(xi, yi) + (at(xi + 1, yi) - at(xi, yi)) * fx;
    const b = at(xi, yi + 1) + (at(xi + 1, yi + 1) - at(xi, yi + 1)) * fx;
    return a + (b - a) * fy;
  };
}
const fbmOf = (n) => (x, y) => n(x, y) * 0.5 + n(x * 2.1, y * 2.1) * 0.25 + n(x * 4.3, y * 4.3) * 0.15 + n(x * 9, y * 9) * 0.1;

export function canvasTex(w, h, paint, srgb = true) {
  const c = document.createElement('canvas');
  c.width = w;
  c.height = h;
  paint(c.getContext('2d'), w, h);
  const t = new THREE.CanvasTexture(c);
  if (srgb) t.colorSpace = THREE.SRGBColorSpace;
  t.anisotropy = 8;
  return t;
}

/** A soft round shadow on the floor, for grounding things in the white room. */
let blobTex = null;
export function contactShadow(rx, rz, opacity = 0.35) {
  blobTex ??= canvasTex(256, 256, (g) => {
    const gr = g.createRadialGradient(128, 128, 0, 128, 128, 128);
    gr.addColorStop(0, 'rgba(0,0,0,1)');
    gr.addColorStop(0.45, 'rgba(0,0,0,0.55)');
    gr.addColorStop(1, 'rgba(0,0,0,0)');
    g.fillStyle = gr;
    g.fillRect(0, 0, 256, 256);
  }, false);
  const m = new THREE.Mesh(
    new THREE.PlaneGeometry(rx * 2, rz * 2),
    new THREE.MeshBasicMaterial({ map: blobTex, transparent: true, opacity, depthWrite: false, color: '#000' }),
  );
  m.rotation.x = -Math.PI / 2;
  m.renderOrder = -1;
  m.userData.baseOpacity = opacity;
  return m;
}

// ---------------------------------------------------------------- banana

export function buildBanana() {
  const L = 1.75;
  const curve = new THREE.QuadraticBezierCurve3(
    new THREE.Vector3(-L / 2, 0.28, 0), new THREE.Vector3(0, -0.22, 0), new THREE.Vector3(L / 2, 0.3, 0),
  );
  const U = 96;
  const Vn = 40;
  const frames = curve.computeFrenetFrames(U, false);
  const n = noise2(41);
  const fbm = fbmOf(n);
  const pos = [];
  const uv = [];
  const idx = [];
  const radius = (u) => {
    // thick in the middle, a neck towards the stem (u = 0), a blunt tip (u = 1)
    const body = Math.pow(Math.sin(Math.PI * Math.min(1, Math.max(0, (u - 0.02) / 0.96))), 0.42);
    const neck = u < 0.18 ? 0.55 + 0.45 * (u / 0.18) : 1;
    return 0.19 * body * neck + 0.012;
  };
  for (let i = 0; i <= U; i++) {
    const u = i / U;
    const P = curve.getPointAt(u);
    const N = frames.normals[i];
    const B = frames.binormals[i];
    const r = radius(u);
    for (let j = 0; j <= Vn; j++) {
      const th = (j / Vn) * Math.PI * 2;
      // five soft ridges along its length
      const ridge = 1 + 0.07 * Math.pow(Math.abs(Math.cos(th * 2.5)), 3) - 0.03;
      const rr = r * ridge;
      pos.push(P.x + rr * (Math.cos(th) * N.x + Math.sin(th) * B.x), P.y + rr * (Math.cos(th) * N.y + Math.sin(th) * B.y), P.z + rr * (Math.cos(th) * N.z + Math.sin(th) * B.z));
      uv.push(u, j / Vn);
    }
  }
  for (let i = 0; i < U; i++) {
    for (let j = 0; j < Vn; j++) {
      const a = i * (Vn + 1) + j;
      const b = a + Vn + 1;
      idx.push(a, b, a + 1, b, b + 1, a + 1);
    }
  }
  const geo = new THREE.BufferGeometry();
  geo.setAttribute('position', new THREE.Float32BufferAttribute(pos, 3));
  geo.setAttribute('uv', new THREE.Float32BufferAttribute(uv, 2));
  geo.setIndex(idx);
  geo.computeVertexNormals();

  const tex = canvasTex(1024, 256, (g, w, h) => {
    const img = g.createImageData(w, h);
    const sp = noise2(7);
    for (let y = 0; y < h; y++) {
      for (let x = 0; x < w; x++) {
        const u = x / w;
        const v = y / h;
        // ripe yellow, greener towards the stem, a little shade along the ridges
        let r = 241; let gg = 205; let b = 64;
        const green = Math.max(0, 1 - u / 0.16);
        r = r * (1 - green * 0.35); gg = gg * (1 - green * 0.05); b = b * (1 - green * 0.2);
        const ridge = Math.pow(Math.abs(Math.cos(v * Math.PI * 2 * 2.5)), 14);
        r -= ridge * 26; gg -= ridge * 30; b -= ridge * 14;
        const f = fbm(u * 10, v * 6);
        r += (f - 0.5) * 20; gg += (f - 0.5) * 18;
        // freckles
        const s = sp(u * 260, v * 70);
        if (s > 0.86) { const k = Math.min(1, (s - 0.86) * 9); r = r * (1 - k) + 110 * k; gg = gg * (1 - k) + 70 * k; b = b * (1 - k) + 25 * k; }
        // the dark tip
        const tip = Math.max(0, (u - 0.975) / 0.025);
        r = r * (1 - tip) + 52 * tip; gg = gg * (1 - tip) + 36 * tip; b = b * (1 - tip) + 20 * tip;
        const o = (y * w + x) * 4;
        img.data[o] = r; img.data[o + 1] = gg; img.data[o + 2] = b; img.data[o + 3] = 255;
      }
    }
    g.putImageData(img, 0, 0);
  });
  const mat = new THREE.MeshPhysicalMaterial({ map: tex, roughness: 0.48, clearcoat: 0.25, clearcoatRoughness: 0.5, sheen: 0.3, sheenColor: '#fff3c0' });
  const body = new THREE.Mesh(geo, mat);
  body.castShadow = true;
  // The stem, out along the tangent at the neck.
  const p0 = curve.getPointAt(0);
  const t0 = curve.getTangentAt(0).negate();
  const stemCurve = new THREE.QuadraticBezierCurve3(p0.clone().addScaledVector(t0, -0.02), p0.clone().addScaledVector(t0, 0.12), p0.clone().addScaledVector(t0, 0.2).add(new THREE.Vector3(0, 0.05, 0)));
  const stem = new THREE.Mesh(new THREE.TubeGeometry(stemCurve, 12, 0.035, 10), new THREE.MeshPhysicalMaterial({ color: '#7d8a3c', roughness: 0.7 }));
  const cap = new THREE.Mesh(new THREE.CircleGeometry(0.036, 16), new THREE.MeshStandardMaterial({ color: '#3b2a18', roughness: 0.9 }));
  cap.position.copy(stemCurve.getPointAt(1));
  cap.lookAt(cap.position.clone().add(stemCurve.getTangentAt(1)));
  stem.castShadow = true;
  const inner = new THREE.Group();
  inner.add(body, stem, cap);
  // Lie it on its side, centred, its lowest point at y = 0.
  inner.rotation.x = Math.PI / 2;
  const group = new THREE.Group();
  group.add(inner);
  const bb = new THREE.Box3().setFromObject(group);
  inner.position.y = -bb.min.y;
  inner.position.x = -(bb.min.x + bb.max.x) / 2;
  inner.position.z = -(bb.min.z + bb.max.z) / 2;
  return { group, size: bb.getSize(new THREE.Vector3()) };
}

// ---------------------------------------------------------------- orange-cream sandwich biscuits

export function buildBiscuits() {
  const R = 0.26;
  const T = 0.052;
  const prof = [];
  for (let i = 0; i <= 10; i++) {
    const a = (i / 10) * Math.PI;
    prof.push(new THREE.Vector2(R - 0.02 + Math.sin(a) * 0.02, T / 2 - Math.cos(a) * T / 2));
  }
  prof.unshift(new THREE.Vector2(0, 0));
  prof.push(new THREE.Vector2(0, T));
  const waferGeo = new THREE.LatheGeometry(prof, 72);
  // Top face pattern: a ring, a fluted edge and docking holes, as a bump and colour map seen from above.
  const face = canvasTex(512, 512, (g, w) => {
    g.fillStyle = '#c98a45';
    g.fillRect(0, 0, w, w);
    const c = w / 2;
    const gr = g.createRadialGradient(c, c, 0, c, c, c);
    gr.addColorStop(0, 'rgba(225,165,95,1)');
    gr.addColorStop(0.75, 'rgba(205,140,70,1)');
    gr.addColorStop(1, 'rgba(150,90,40,1)');
    g.fillStyle = gr;
    g.beginPath(); g.arc(c, c, c, 0, Math.PI * 2); g.fill();
    g.strokeStyle = 'rgba(120,70,30,.55)';
    g.lineWidth = 7;
    g.beginPath(); g.arc(c, c, c * 0.78, 0, Math.PI * 2); g.stroke();
    for (let i = 0; i < 36; i++) {
      const a = (i / 36) * Math.PI * 2;
      g.beginPath();
      g.moveTo(c + Math.cos(a) * c * 0.84, c + Math.sin(a) * c * 0.84);
      g.lineTo(c + Math.cos(a) * c * 0.97, c + Math.sin(a) * c * 0.97);
      g.stroke();
    }
    g.fillStyle = 'rgba(110,62,26,.7)';
    [[0, 0], [0.32, 0], [-0.32, 0], [0, 0.32], [0, -0.32], [0.23, 0.23], [-0.23, 0.23], [0.23, -0.23], [-0.23, -0.23]].forEach(([x, y]) => {
      g.beginPath(); g.arc(c + x * c, c + y * c, 9, 0, Math.PI * 2); g.fill();
    });
    const n = noise2(3);
    const img = g.getImageData(0, 0, w, w);
    for (let y = 0; y < w; y++) for (let x = 0; x < w; x++) {
      const o = (y * w + x) * 4;
      const k = (n(x / 14, y / 14) - 0.5) * 22;
      img.data[o] += k; img.data[o + 1] += k; img.data[o + 2] += k * 0.6;
    }
    g.putImageData(img, 0, 0);
  });
  // Lathe UVs run round the edge; map the top from above instead, by world-space x/z.
  const uv = waferGeo.attributes.uv;
  const p = waferGeo.attributes.position;
  for (let i = 0; i < p.count; i++) uv.setXY(i, 0.5 + p.getX(i) / (2 * R), 0.5 + p.getZ(i) / (2 * R));
  const waferMat = new THREE.MeshPhysicalMaterial({ map: face, bumpMap: face, bumpScale: 2.2, roughness: 0.78, sheen: 0.4, sheenColor: '#ffe2b8' });
  const creamGeo = new THREE.CylinderGeometry(R * 0.9, R * 0.9, 0.034, 64, 1);
  const cp = creamGeo.attributes.position;
  for (let i = 0; i < cp.count; i++) {
    const y = cp.getY(i);
    const bulge = 1 + 0.035 * (1 - (y / 0.017) ** 2);
    cp.setX(i, cp.getX(i) * bulge);
    cp.setZ(i, cp.getZ(i) * bulge);
  }
  creamGeo.computeVertexNormals();
  const creamMat = new THREE.MeshPhysicalMaterial({ color: '#f39a3a', roughness: 0.42, clearcoat: 0.3, sheen: 0.5, sheenColor: '#ffd2a0' });
  const group = new THREE.Group();
  const r = rng(17);
  let y = 0;
  for (let k = 0; k < 3; k++) {
    const one = new THREE.Group();
    const a = new THREE.Mesh(waferGeo, waferMat);
    const c = new THREE.Mesh(creamGeo, creamMat);
    c.position.y = T + 0.017;
    const b = new THREE.Mesh(waferGeo, waferMat);
    b.position.y = T + 0.034;
    [a, b, c].forEach((m) => { m.castShadow = true; m.receiveShadow = true; });
    one.add(a, c, b);
    one.position.set((r() - 0.5) * 0.05, y, (r() - 0.5) * 0.05);
    one.rotation.set((r() - 0.5) * 0.06, r() * 6.28, (r() - 0.5) * 0.06);
    group.add(one);
    y += T * 2 + 0.034 + 0.004;
  }
  return { group, height: y, R };
}

// ---------------------------------------------------------------- kabsa: rice grain by grain, chicken, salad

/** Mound height at radius r for the rice: a soft dome. */
const MOUND = { R: 0.5, H: 0.25 };
const moundY = (r) => MOUND.H * Math.pow(Math.max(0, 1 - (r / MOUND.R) ** 2), 0.75);

export function buildRice() {
  const r = rng(23);
  const n = noise2(5);
  const homes = [];
  const quats = [];
  const N = 1700;
  const up = new THREE.Vector3(0, 1, 0);
  for (let i = 0; i < N; i++) {
    const a = r() * Math.PI * 2;
    const rad = Math.sqrt(r()) * MOUND.R * 1.04;
    const x = Math.cos(a) * rad;
    const z = Math.sin(a) * rad;
    const h = moundY(Math.min(rad, MOUND.R)) * (0.92 + n(x * 9 + 5, z * 9) * 0.16) - r() * 0.02 + 0.01;
    homes.push(new THREE.Vector3(x, Math.max(0.008, h), z));
    // Lying roughly along the surface, pointing anywhere.
    const q = new THREE.Quaternion().setFromAxisAngle(up, r() * Math.PI * 2);
    q.multiply(new THREE.Quaternion().setFromAxisAngle(new THREE.Vector3(1, 0, 0), Math.PI / 2 + (r() - 0.5) * 0.9));
    quats.push(q);
  }
  const geo = new THREE.CapsuleGeometry(0.0105, 0.044, 2, 6);
  const mat = new THREE.MeshPhysicalMaterial({ color: '#ffffff', roughness: 0.42, clearcoat: 0.35, clearcoatRoughness: 0.4, sheen: 0.5, sheenColor: '#fff0d0' });
  const grains = new THREE.InstancedMesh(geo, mat, N);
  grains.castShadow = true;
  grains.receiveShadow = true;
  grains.frustumCulled = false;
  const col = new THREE.Color();
  for (let i = 0; i < N; i++) {
    // kabsa rice: saffron-gold, some paler, a few deep with spice
    const k = r();
    if (k < 0.08) col.setHSL(0.07, 0.55, 0.36);
    else if (k < 0.3) col.setHSL(0.1, 0.42, 0.78);
    else col.setHSL(0.085 + r() * 0.02, 0.62, 0.58 + r() * 0.1);
    grains.setColorAt(i, col);
  }
  // A dome under the grains, so no gaps show through.
  const prof = [];
  for (let i = 0; i <= 20; i++) {
    const rad = MOUND.R * 0.97 * (1 - i / 20);
    prof.push(new THREE.Vector2(rad, moundY(rad) * 0.9 + 0.004));
  }
  const dome = new THREE.Mesh(
    new THREE.LatheGeometry(prof, 64),
    new THREE.MeshStandardMaterial({ color: '#b97a36', roughness: 0.9, side: THREE.DoubleSide }),
  );
  dome.receiveShadow = true;
  // Raisins and almond slivers, as kabsa has.
  const extras = [];
  const raisinMat = new THREE.MeshPhysicalMaterial({ color: '#3a1d12', roughness: 0.35, clearcoat: 0.6 });
  const almondMat = new THREE.MeshPhysicalMaterial({ color: '#efdcb6', roughness: 0.6 });
  const raisinGeo = new THREE.IcosahedronGeometry(1, 1);
  raisinGeo.scale(0.026, 0.016, 0.02);
  const almondGeo = new RoundedBoxGeometry(0.07, 0.008, 0.022, 2, 0.004);
  for (let i = 0; i < 26; i++) {
    const a = r() * Math.PI * 2;
    const rad = Math.sqrt(r()) * MOUND.R * 0.9;
    const m = new THREE.Mesh(i % 2 ? raisinGeo : almondGeo, i % 2 ? raisinMat : almondMat);
    m.position.set(Math.cos(a) * rad, moundY(rad) + 0.008, Math.sin(a) * rad);
    m.rotation.set((r() - 0.5) * 0.6, r() * 6.28, (r() - 0.5) * 0.6);
    m.castShadow = true;
    extras.push(m);
  }
  return { grains, dome, extras, homes, quats, rand: homes.map(() => [r(), r(), r()]), MOUND };
}

export function buildChicken() {
  const n = noise2(61);
  const fbm = fbmOf(n);
  const pores = noise2(62);
  // Roast skin: golden where it faced the heat, deep brown where it caught, fine pores and wrinkles,
  // shiny where the fat sits (a roughness map), as in a real roast leg.
  const W = 1024;
  const H = 512;
  const colour = canvasTex(W, H, (g) => {
    const img = g.createImageData(W, H);
    for (let y = 0; y < H; y++) for (let x = 0; x < W; x++) {
      const f = fbm(x / 70, y / 70);
      const d = fbm(x / 22 + 9, y / 22);
      const p = pores(x / 3.2, y / 3.2);
      const top = 1 - y / H;
      let r = 214 - f * 60 - (1 - top) * 30;
      let gg = 140 - f * 58 - (1 - top) * 30;
      let b = 62 - f * 32 - (1 - top) * 12;
      if (d > 0.58) { const k = Math.min(1, (d - 0.58) * 4); r = r * (1 - k) + 110 * k; gg = gg * (1 - k) + 52 * k; b = b * (1 - k) + 20 * k; }
      if (d > 0.72) { const k = Math.min(1, (d - 0.72) * 6); r = r * (1 - k) + 62 * k; gg = gg * (1 - k) + 28 * k; b = b * (1 - k) + 12 * k; }
      const pk = p < 0.25 ? (0.25 - p) * 1.6 : 0;
      r *= 1 - pk; gg *= 1 - pk; b *= 1 - pk;
      // spice flecks
      if (pores(x / 1.4 + 40, y / 1.4) > 0.93) { r *= 0.55; gg *= 0.45; b *= 0.4; }
      const o = (y * W + x) * 4;
      img.data[o] = r; img.data[o + 1] = gg; img.data[o + 2] = b; img.data[o + 3] = 255;
    }
    g.putImageData(img, 0, 0);
  });
  const bump = canvasTex(W, H, (g) => {
    const img = g.createImageData(W, H);
    for (let y = 0; y < H; y++) for (let x = 0; x < W; x++) {
      const v = 0.55 * fbm(x / 26, y / 26) + 0.3 * pores(x / 3.2, y / 3.2) + 0.15 * fbm(x / 8, y / 4);
      const o = (y * W + x) * 4;
      img.data[o] = img.data[o + 1] = img.data[o + 2] = v * 255; img.data[o + 3] = 255;
    }
    g.putImageData(img, 0, 0);
  }, false);
  const rough = canvasTex(W, H, (g) => {
    const img = g.createImageData(W, H);
    for (let y = 0; y < H; y++) for (let x = 0; x < W; x++) {
      const v = 0.25 + 0.5 * fbm(x / 40 + 3, y / 40);
      const o = (y * W + x) * 4;
      img.data[o + 1] = v * 255; img.data[o + 3] = 255;
    }
    g.putImageData(img, 0, 0);
  }, false);
  const mat = new THREE.MeshPhysicalMaterial({
    map: colour, bumpMap: bump, bumpScale: 2.4, roughnessMap: rough, roughness: 1,
    clearcoat: 0.6, clearcoatRoughness: 0.22, sheen: 0.4, sheenColor: '#ffc27a', sheenRoughness: 0.5,
  });
  const lump = (geo, amt, seed) => {
    const p = geo.attributes.position;
    const v = new THREE.Vector3();
    for (let i = 0; i < p.count; i++) {
      v.fromBufferAttribute(p, i);
      const k = 1 + (fbm(v.x * 6 + seed, v.z * 6 + v.y * 3) - 0.5) * amt;
      p.setXYZ(i, v.x * k, v.y * k, v.z * k);
    }
    geo.computeVertexNormals();
    return geo;
  };
  // a leg quarter: a broad thigh and a short, thick drumstick ending in the bone
  const thigh = new THREE.Mesh(lump(new THREE.SphereGeometry(0.27, 64, 40).scale(1.25, 0.6, 1.0), 0.2, 1), mat);
  const drumGeo = new THREE.SphereGeometry(0.15, 48, 32).scale(1.6, 0.85, 0.95);
  const dp = drumGeo.attributes.position;
  for (let i = 0; i < dp.count; i++) { const x = dp.getX(i); const k = 1 - Math.max(0, x / 0.24) * 0.45; dp.setY(i, dp.getY(i) * k); dp.setZ(i, dp.getZ(i) * k); }
  const drum = new THREE.Mesh(lump(drumGeo, 0.16, 4), mat);
  drum.position.set(0.3, 0.02, 0.1);
  drum.rotation.set(0, -0.45, 0.12);
  const bone = new THREE.Mesh(new THREE.SphereGeometry(0.045, 24, 16).scale(1.3, 1, 1), new THREE.MeshPhysicalMaterial({ color: '#efe6d2', roughness: 0.5 }));
  bone.position.set(0.52, 0.06, 0.21);
  const group = new THREE.Group();
  [thigh, drum, bone].forEach((m) => { m.castShadow = true; group.add(m); });
  return { group };
}

export function buildSalad() {
  const slices = [];
  const tomato = canvasTex(256, 256, (g, w) => {
    const c = w / 2;
    g.fillStyle = '#c4231c'; g.beginPath(); g.arc(c, c, c, 0, 7); g.fill();
    g.fillStyle = '#e2493a'; g.beginPath(); g.arc(c, c, c * 0.88, 0, 7); g.fill();
    for (let i = 0; i < 4; i++) {
      const a = (i / 4) * Math.PI * 2 + 0.4;
      g.fillStyle = '#f08a5e';
      g.beginPath(); g.ellipse(c + Math.cos(a) * c * 0.48, c + Math.sin(a) * c * 0.48, c * 0.25, c * 0.17, a, 0, 7); g.fill();
      g.fillStyle = '#f6d36a';
      for (let s = 0; s < 5; s++) { g.beginPath(); g.arc(c + Math.cos(a) * c * (0.36 + s * 0.06), c + Math.sin(a) * c * (0.4 + (s % 2) * 0.12), 5, 0, 7); g.fill(); }
    }
    g.fillStyle = '#d83a2c'; g.beginPath(); g.arc(c, c, c * 0.14, 0, 7); g.fill();
  });
  const cucumber = canvasTex(256, 256, (g, w) => {
    const c = w / 2;
    g.fillStyle = '#2f5d23'; g.beginPath(); g.arc(c, c, c, 0, 7); g.fill();
    g.fillStyle = '#bcd98a'; g.beginPath(); g.arc(c, c, c * 0.9, 0, 7); g.fill();
    g.fillStyle = '#dcebb2'; g.beginPath(); g.arc(c, c, c * 0.52, 0, 7); g.fill();
    g.fillStyle = '#f3f2d6';
    for (let i = 0; i < 9; i++) { const a = (i / 9) * Math.PI * 2; g.beginPath(); g.ellipse(c + Math.cos(a) * c * 0.3, c + Math.sin(a) * c * 0.3, 9, 5, a, 0, 7); g.fill(); }
  });
  const make = (R, map, side) => {
    const geo = new THREE.CylinderGeometry(R, R, 0.028, 40);
    const mats = [
      new THREE.MeshPhysicalMaterial({ color: side, roughness: 0.4, clearcoat: 0.4 }),
      new THREE.MeshPhysicalMaterial({ map, roughness: 0.3, clearcoat: 0.6, clearcoatRoughness: 0.15 }),
      new THREE.MeshPhysicalMaterial({ map, roughness: 0.3 }),
    ];
    const m = new THREE.Mesh(geo, mats);
    m.castShadow = true;
    return m;
  };
  const group = new THREE.Group();
  const r = rng(31);
  // Along the front edge of the plate, leaning on the rice.
  for (let i = 0; i < 6; i++) {
    const isT = i % 2 === 0;
    const m = make(isT ? 0.12 : 0.095, isT ? tomato : cucumber, isT ? '#b81d16' : '#2f5d23');
    const a = Math.PI * 0.18 + (i / 5) * Math.PI * 0.62;
    const rad = 0.54;
    m.userData.home = new THREE.Vector3(Math.cos(a) * rad, 0.06, Math.sin(a) * rad);
    m.userData.rot = new THREE.Euler(-0.5 + (r() - 0.5) * 0.3, -a + Math.PI / 2, (r() - 0.5) * 0.3, 'YXZ');
    m.userData.delay = i * 0.08;
    group.add(m);
    slices.push(m);
  }
  return { group, slices };
}

// ---------------------------------------------------------------- the calorie columns

export function buildCoins(count, color) {
  const geo = new THREE.CylinderGeometry(0.34, 0.34, 0.082, 64, 1);
  const mat = new THREE.MeshPhysicalMaterial({ color, roughness: 0.25, metalness: 0, clearcoat: 1, clearcoatRoughness: 0.08, sheen: 0.3 });
  const m = new THREE.InstancedMesh(geo, mat, count);
  m.castShadow = true;
  m.receiveShadow = true;
  m.frustumCulled = false;
  return m;
}

// ---------------------------------------------------------------- phone: an iPhone 15 Pro, to its real proportions

function roundedRect(w, h, r) {
  const s = new THREE.Shape();
  const x = -w / 2;
  const y = -h / 2;
  s.moveTo(x + r, y);
  s.lineTo(x + w - r, y);
  s.absarc(x + w - r, y + r, r, -Math.PI / 2, 0, false);
  s.lineTo(x + w, y + h - r);
  s.absarc(x + w - r, y + h - r, r, 0, Math.PI / 2, false);
  s.lineTo(x + r, y + h);
  s.absarc(x + r, y + h - r, r, Math.PI / 2, Math.PI, false);
  s.lineTo(x, y + r);
  s.absarc(x + r, y + r, r, Math.PI, Math.PI * 1.5, false);
  return s;
}
/** A flat rounded rectangle with 0..1 UVs across it. */
function roundedPlane(w, h, r) {
  const g = new THREE.ShapeGeometry(roundedRect(w, h, r), 24);
  const p = g.attributes.position;
  const uv = g.attributes.uv;
  for (let i = 0; i < p.count; i++) uv.setXY(i, p.getX(i) / w + 0.5, p.getY(i) / h + 0.5);
  return g;
}

export function buildPhone(screenTex) {
  // 71.6 × 147.6 × 8.25 mm; corners about 10 mm
  const W = 0.716;
  const H = 1.476;
  const D = 0.0825;
  const R = 0.1;
  const titanium = new THREE.MeshPhysicalMaterial({ color: '#3d3c3a', metalness: 1, roughness: 0.3, clearcoat: 0.3, clearcoatRoughness: 0.2 });
  const bevel = 0.012;
  const frameGeo = new THREE.ExtrudeGeometry(roundedRect(W - bevel * 2, H - bevel * 2, R - bevel), {
    depth: D - bevel * 2, bevelEnabled: true, bevelThickness: bevel, bevelSize: bevel, bevelSegments: 6, curveSegments: 24,
  });
  frameGeo.translate(0, 0, -(D - bevel * 2) / 2);
  const frame = new THREE.Mesh(frameGeo, titanium);
  frame.castShadow = true;
  frame.receiveShadow = true;
  // front glass and the display under it
  const glass = new THREE.Mesh(roundedPlane(W - 0.006, H - 0.006, R - 0.003),
    new THREE.MeshPhysicalMaterial({ color: '#020202', roughness: 0.02, clearcoat: 1, clearcoatRoughness: 0.02, specularIntensity: 1 }));
  glass.position.z = D / 2 + 0.0006;
  const bez = 0.02;
  const screen = new THREE.Mesh(roundedPlane(W - 0.006 - bez * 2, H - 0.006 - bez * 2, R - 0.003 - bez),
    new THREE.MeshBasicMaterial({ map: screenTex, toneMapped: false }));
  screen.position.z = D / 2 + 0.0012;
  // a faint reflection layer over the display, so the glass reads as glass
  const sheen = new THREE.Mesh(roundedPlane(W - 0.006, H - 0.006, R - 0.003),
    new THREE.MeshPhysicalMaterial({ color: '#000', roughness: 0.03, transparent: true, opacity: 0.06, clearcoat: 1, specularIntensity: 1 }));
  sheen.position.z = D / 2 + 0.0018;
  const island = new THREE.Mesh(roundedPlane(0.126, 0.037, 0.0185), new THREE.MeshBasicMaterial({ color: '#000' }));
  island.position.set(0, H / 2 - 0.006 - bez - 0.03, D / 2 + 0.0015);
  // the back: frosted glass, and the camera plateau with three lenses
  const back = new THREE.Mesh(roundedPlane(W - 0.006, H - 0.006, R - 0.003),
    new THREE.MeshPhysicalMaterial({ color: '#2f2f31', roughness: 0.55, clearcoat: 0.4, clearcoatRoughness: 0.5 }));
  back.rotation.y = Math.PI;
  back.position.z = -D / 2 - 0.0006;
  const plateauGeo = new THREE.ExtrudeGeometry(roundedRect(0.37, 0.37, 0.095), { depth: 0.012, bevelEnabled: true, bevelThickness: 0.004, bevelSize: 0.004, bevelSegments: 3, curveSegments: 16 });
  const plateau = new THREE.Mesh(plateauGeo, new THREE.MeshPhysicalMaterial({ color: '#333335', roughness: 0.2, clearcoat: 1 }));
  plateau.rotation.y = Math.PI;
  const pc = new THREE.Vector3(W / 2 - 0.03 - 0.185, H / 2 - 0.03 - 0.185, -D / 2);
  plateau.position.copy(pc);
  const lensRing = new THREE.MeshPhysicalMaterial({ color: '#4a4947', metalness: 1, roughness: 0.25 });
  const lensGlass = new THREE.MeshPhysicalMaterial({ color: '#05070b', roughness: 0.02, clearcoat: 1, iridescence: 0.5, iridescenceIOR: 1.6 });
  const lenses = new THREE.Group();
  [[-0.075, 0.075], [-0.075, -0.075], [0.08, 0]].forEach(([x, y]) => {
    const ring = new THREE.Mesh(new THREE.CylinderGeometry(0.068, 0.07, 0.03, 48), lensRing);
    ring.rotation.x = Math.PI / 2;
    ring.position.set(pc.x - x, pc.y + y, pc.z - 0.026);
    const gl = new THREE.Mesh(new THREE.CircleGeometry(0.052, 48), lensGlass);
    gl.rotation.y = Math.PI;
    gl.position.set(pc.x - x, pc.y + y, pc.z - 0.042);
    lenses.add(ring, gl);
  });
  const flash = new THREE.Mesh(new THREE.CircleGeometry(0.022, 24), new THREE.MeshPhysicalMaterial({ color: '#f3eee0', roughness: 0.3 }));
  flash.rotation.y = Math.PI;
  flash.position.set(pc.x - 0.08, pc.y + 0.12, pc.z - 0.017);
  // buttons: action and volume on the left, side button on the right
  const btn = (len, x, y) => {
    const b = new THREE.Mesh(new RoundedBoxGeometry(0.014, len, 0.03, 3, 0.006), titanium);
    b.position.set(x, y, 0);
    return b;
  };
  const buttons = [btn(0.07, -W / 2 - 0.004, H / 2 - 0.27), btn(0.11, -W / 2 - 0.004, H / 2 - 0.41), btn(0.11, -W / 2 - 0.004, H / 2 - 0.55), btn(0.16, W / 2 + 0.004, H / 2 - 0.47)];
  const group = new THREE.Group();
  group.add(frame, glass, screen, sheen, island, back, plateau, lenses, flash, ...buttons);
  return { group, screen, W, H };
}
