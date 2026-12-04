// The 3D models, built in code: the Miqdar scale (from Abdullah's photos of the real one, 2026-12-04), what is
// inside it, a pomegranate with its seeds, and the logo. Units: 1 = 10 cm.
import * as THREE from 'three';
import { SVGLoader } from 'three/examples/jsm/loaders/SVGLoader.js';
import { RoundedBoxGeometry } from 'three/examples/jsm/geometries/RoundedBoxGeometry.js';
import { LOGO } from './logo_paths.js';
import { rng } from './anim.js';

export const GREEN = new THREE.Color('#3ECB7F');

// ---------------------------------------------------------------- small helpers

function noise2(seed = 3) {
  // Value noise on a lattice, smooth, tileable in x over `period`.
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

function canvasTex(w, h, paint, srgb = true) {
  const c = document.createElement('canvas');
  c.width = w;
  c.height = h;
  paint(c.getContext('2d'), w, h);
  const t = new THREE.CanvasTexture(c);
  if (srgb) t.colorSpace = THREE.SRGBColorSpace;
  t.anisotropy = 8;
  return t;
}

const box = (w, h, d, r = 0.01, seg = 3) => new RoundedBoxGeometry(w, h, d, seg, Math.min(r, w / 2, h / 2, d / 2));

// ---------------------------------------------------------------- the scale

export const SCALE = {
  width: 2.2,
  top: 1.6,          // height of the top face
  plateZ: -0.28,     // plate centre, front-back
  plateR: 0.74,
  plateTop: 1.6 + 0.075,
  camera: new THREE.Vector3(0, 1.6 + 2.33, -0.42), // the lens, under the arm's overhang
};

/** A ghost of a mesh for the x-ray: bright at grazing angles, clear face-on. */
export function ghostMaterial() {
  return new THREE.ShaderMaterial({
    transparent: true,
    depthWrite: false,
    blending: THREE.AdditiveBlending,
    side: THREE.DoubleSide,
    uniforms: { uOpacity: { value: 0 }, uColor: { value: new THREE.Color('#dff7ea') } },
    vertexShader: `varying vec3 vN; varying vec3 vV;
      void main(){ vec4 mv = modelViewMatrix * vec4(position,1.); vN = normalize(normalMatrix * normal); vV = normalize(-mv.xyz);
      gl_Position = projectionMatrix * mv; }`,
    fragmentShader: `varying vec3 vN; varying vec3 vV; uniform float uOpacity; uniform vec3 uColor;
      void main(){ float f = pow(1. - abs(dot(normalize(vN), normalize(vV))), 2.2);
      gl_FragColor = vec4(uColor * (0.04 + f * 0.6) * uOpacity, 1.); }`,
  });
}

export function buildScale(screenTexture) {
  const root = new THREE.Group();
  const pla = new THREE.MeshPhysicalMaterial({
    color: '#efede6', roughness: 0.58, metalness: 0, sheen: 0.4, sheenRoughness: 0.8, sheenColor: '#ffffff',
  });
  const dark = new THREE.MeshPhysicalMaterial({ color: '#0b0b0b', roughness: 0.35, clearcoat: 0.6 });

  // Body: the side profile (back, top, sloped front with a small lip), extruded across the width.
  const b = 0.05;
  const shape = new THREE.Shape();
  const P = [[-1.15 + b, b], [1.15 - b, b], [1.15 - b, 0.14], [0.62 - b * 0.4, 1.6 - b], [-1.15 + b, 1.6 - b]];
  shape.moveTo(P[0][0], P[0][1]);
  P.slice(1).forEach(([u, v]) => shape.lineTo(u, v));
  shape.closePath();
  const bodyGeo = new THREE.ExtrudeGeometry(shape, {
    depth: SCALE.width - 2 * b, bevelEnabled: true, bevelThickness: b, bevelSize: b, bevelSegments: 6, curveSegments: 4,
  });
  bodyGeo.rotateY(-Math.PI / 2);
  bodyGeo.translate((SCALE.width - 2 * b) / 2, 0, 0);
  bodyGeo.computeVertexNormals();
  const body = new THREE.Mesh(bodyGeo, pla);
  body.castShadow = true;
  body.receiveShadow = true;
  const bodyGhost = new THREE.Mesh(bodyGeo, ghostMaterial());
  const edges = new THREE.LineSegments(
    new THREE.EdgesGeometry(bodyGeo, 35),
    new THREE.LineBasicMaterial({ color: '#dff7ea', transparent: true, opacity: 0, depthWrite: false }),
  );

  // The raised panel on top, inset from the edges.
  const panel = new THREE.Mesh(box(1.98, 0.022, 1.6, 0.01), pla);
  panel.position.set(0, SCALE.top + 0.006, -0.3);
  panel.castShadow = panel.receiveShadow = true;

  // Plate: a shallow disc with a stepped rim, on the load cell.
  const prof = [[0, 0.075], [0.69, 0.075], [0.725, 0.066], [0.742, 0.045], [0.742, 0.012], [0.72, 0.0], [0.6, 0.0], [0.0, 0.0]]
    .map(([r, y]) => new THREE.Vector2(r, y));
  const plate = new THREE.Mesh(new THREE.LatheGeometry(prof, 128), pla);
  plate.castShadow = plate.receiveShadow = true;
  const plateGroup = new THREE.Group();
  plateGroup.add(plate);
  plateGroup.position.set(0, SCALE.top + 0.012, SCALE.plateZ);
  const plateGhost = new THREE.Mesh(plate.geometry, ghostMaterial());
  plateGroup.add(plateGhost);

  // Arm: a post at the back, an overhang over the plate, the camera underneath.
  const arm = new THREE.Group();
  const post = new THREE.Mesh(box(0.36, 2.4, 0.3, 0.04), pla);
  post.position.set(0, SCALE.top + 1.2, -1.0);
  const over = new THREE.Mesh(box(0.42, 0.13, 0.8, 0.035), pla);
  over.position.set(0, SCALE.top + 2.4 - 0.065, -0.74);
  const cap = new THREE.Mesh(box(0.46, 0.05, 0.84, 0.02), pla);
  cap.position.set(0, SCALE.top + 2.4 + 0.02, -0.74);
  [post, over, cap].forEach((m) => { m.castShadow = m.receiveShadow = true; arm.add(m); });
  const camHousing = new THREE.Mesh(new THREE.CylinderGeometry(0.075, 0.08, 0.035, 48), dark);
  camHousing.position.copy(SCALE.camera).add(new THREE.Vector3(0, 0.03, 0));
  const lens = new THREE.Mesh(
    new THREE.SphereGeometry(0.045, 48, 24, 0, Math.PI * 2, Math.PI / 2, Math.PI / 2),
    new THREE.MeshPhysicalMaterial({ color: '#05070a', roughness: 0.05, metalness: 0.2, clearcoat: 1, iridescence: 0.6 }),
  );
  lens.position.copy(SCALE.camera).add(new THREE.Vector3(0, 0.015, 0));
  arm.add(camHousing, lens);
  const armGhost = new THREE.Group();
  [post, over, cap].forEach((m) => { const g = new THREE.Mesh(m.geometry, ghostMaterial()); g.position.copy(m.position); armGhost.add(g); });

  // Touchscreen on the sloped front: black glass in a bezel, showing the scale's real screen.
  const bottom = new THREE.Vector2(1.15, 0.14);   // (z, y)
  const topEdge = new THREE.Vector2(0.62, 1.6);
  const d = topEdge.clone().sub(bottom);
  const slopeLen = d.length();
  d.normalize();
  const tilt = Math.atan2(-d.x, d.y);             // lean back from vertical
  const at = bottom.clone().addScaledVector(d, slopeLen * 0.47);
  const screen = new THREE.Group();
  screen.position.set(0, at.y, at.x);
  screen.rotation.x = -tilt;
  screen.translateZ(0.045);
  const bezel = new THREE.Mesh(box(0.98, 0.76, 0.03, 0.02), new THREE.MeshPhysicalMaterial({ color: '#050505', roughness: 0.2, clearcoat: 1 }));
  const display = new THREE.Mesh(
    new THREE.PlaneGeometry(0.88, 0.66),
    new THREE.MeshBasicMaterial({ map: screenTexture, toneMapped: false }),
  );
  display.position.z = 0.0165;
  const glass = new THREE.Mesh(
    new THREE.PlaneGeometry(0.96, 0.74),
    new THREE.MeshPhysicalMaterial({ color: '#000', roughness: 0.04, transparent: true, opacity: 0.12, clearcoat: 1 }),
  );
  glass.position.z = 0.018;
  screen.add(bezel, display, glass);

  // Vents on the right side, as on the real case.
  const vents = new THREE.Group();
  for (let i = 0; i < 7; i++) {
    const v = new THREE.Mesh(box(0.02, 0.5, 0.045, 0.01), dark);
    v.position.set(SCALE.width / 2 + 0.002, 0.7, 0.15 + i * 0.09);
    vents.add(v);
  }

  // The power cable, out of the back and away across the table.
  const cablePts = [[0.55, 0.28, -1.2], [0.6, 0.18, -1.45], [0.75, 0.04, -1.8], [1.3, 0.03, -2.6], [2.4, 0.03, -3.4]]
    .map((p) => new THREE.Vector3(...p));
  const cable = new THREE.Mesh(
    new THREE.TubeGeometry(new THREE.CatmullRomCurve3(cablePts), 80, 0.022, 10),
    new THREE.MeshPhysicalMaterial({ color: '#111', roughness: 0.4, clearcoat: 0.5 }),
  );
  cable.castShadow = true;

  // ---------------- inside
  const inside = buildInside();

  root.add(body, bodyGhost, edges, panel, plateGroup, arm, armGhost, screen, vents, cable, inside.group);
  return {
    root, body, bodyGhost, edges, panel, plateGroup, plateGhost, arm, armGhost, screen, display, vents, cable, inside,
    solids: [body, panel, plate, post, over, cap, vents],
  };
}

function buildInside() {
  const group = new THREE.Group();
  const pcb = new THREE.MeshPhysicalMaterial({ color: '#15603a', roughness: 0.45, clearcoat: 0.4 });
  const metal = new THREE.MeshPhysicalMaterial({ color: '#c9ccd1', roughness: 0.32, metalness: 1 });
  const chip = new THREE.MeshPhysicalMaterial({ color: '#141414', roughness: 0.5 });
  const gold = new THREE.MeshPhysicalMaterial({ color: '#d4a64a', roughness: 0.3, metalness: 1 });

  // Raspberry Pi 4
  const pi = new THREE.Group();
  const board = new THREE.Mesh(box(0.85, 0.016, 0.56, 0.02), pcb);
  const soc = new THREE.Mesh(box(0.15, 0.014, 0.15, 0.005), metal);
  soc.position.set(-0.08, 0.015, 0.02);
  const ram = new THREE.Mesh(box(0.11, 0.012, 0.07, 0.004), chip);
  ram.position.set(0.1, 0.014, 0.02);
  const usb1 = new THREE.Mesh(box(0.17, 0.16, 0.13, 0.01), metal);
  usb1.position.set(0.36, 0.088, -0.12);
  const usb2 = usb1.clone();
  usb2.position.z = 0.06;
  const eth = new THREE.Mesh(box(0.2, 0.135, 0.16, 0.01), metal);
  eth.position.set(0.36, 0.075, 0.21);
  const header = new THREE.Mesh(box(0.52, 0.03, 0.05, 0.004), chip);
  header.position.set(-0.05, 0.023, -0.24);
  const pins = new THREE.InstancedMesh(new THREE.BoxGeometry(0.008, 0.05, 0.008), gold, 40);
  const m = new THREE.Matrix4();
  for (let i = 0; i < 40; i++) {
    m.setPosition(-0.05 - 0.24 + (i % 20) * 0.025, 0.04, -0.24 + (i < 20 ? -0.012 : 0.012));
    pins.setMatrixAt(i, m);
  }
  pi.add(board, soc, ram, usb1, usb2, eth, header, pins);
  pi.position.set(-0.2, 0.32, -0.35);

  // Load cell: an aluminium bar with its two holes and the strain gauge under a label.
  const cell = new THREE.Group();
  const bar = new THREE.Mesh(box(1.25, 0.13, 0.13, 0.008), metal);
  const holeMat = new THREE.MeshBasicMaterial({ color: '#050505' });
  [-0.06, 0.06].forEach((x) => {
    const h = new THREE.Mesh(new THREE.CylinderGeometry(0.035, 0.035, 0.132, 24), holeMat);
    h.rotation.x = Math.PI / 2;
    h.position.x = x;
    cell.add(h);
  });
  const label = new THREE.Mesh(box(0.28, 0.004, 0.1, 0.002), new THREE.MeshPhysicalMaterial({ color: '#f4f4f0', roughness: 0.6 }));
  label.position.y = 0.067;
  cell.add(bar, label);
  cell.position.set(0, 1.4, -0.28);

  // HX711, the amplifier that reads the load cell
  const hx = new THREE.Group();
  const hxBoard = new THREE.Mesh(box(0.24, 0.012, 0.14, 0.006), pcb);
  const hxChip = new THREE.Mesh(box(0.08, 0.016, 0.05, 0.003), chip);
  hxChip.position.y = 0.012;
  hx.add(hxBoard, hxChip);
  hx.position.set(0.55, 0.75, -0.75);

  // Wires from the load cell to the HX711
  const wires = new THREE.Group();
  ['#d33', '#222', '#2a6', '#eee'].forEach((c, i) => {
    const curve = new THREE.CatmullRomCurve3([
      new THREE.Vector3(0.62, 1.4, -0.28 + (i - 1.5) * 0.02),
      new THREE.Vector3(0.75, 1.2, -0.45),
      new THREE.Vector3(0.62, 0.9, -0.7 + i * 0.01),
      new THREE.Vector3(0.55, 0.77, -0.75 + (i - 1.5) * 0.02),
    ]);
    wires.add(new THREE.Mesh(new THREE.TubeGeometry(curve, 40, 0.007, 6), new THREE.MeshPhysicalMaterial({ color: c, roughness: 0.4 })));
  });

  // Camera Module 3, inside the overhang
  const camMod = new THREE.Group();
  const camBoard = new THREE.Mesh(box(0.25, 0.012, 0.24, 0.01), pcb);
  const camBody = new THREE.Mesh(box(0.085, 0.05, 0.085, 0.006), chip);
  camBody.position.y = -0.03;
  const camLens = new THREE.Mesh(new THREE.CylinderGeometry(0.03, 0.03, 0.03, 32), metal);
  camLens.position.y = -0.065;
  camMod.add(camBoard, camBody, camLens);
  camMod.position.copy(SCALE.camera).add(new THREE.Vector3(0, 0.1, 0));

  // Touchscreen's own board, behind the glass
  const tsBoard = new THREE.Mesh(box(0.9, 0.012, 0.68, 0.01), pcb);

  group.add(pi, cell, hx, wires, camMod, tsBoard);
  group.traverse((o) => { if (o.isMesh) o.castShadow = true; });
  return { group, pi, cell, hx, wires, camMod, tsBoard };
}

// ---------------------------------------------------------------- the pomegranate

export const FRUIT = { R: 0.42, cut: 0.1, arils: 460 };

export function buildPomegranate() {
  const { R, cut } = FRUIT;
  const group = new THREE.Group();
  const n = noise2(11);
  const fbm = (x, y) => n(x, y) * 0.5 + n(x * 2.1, y * 2.1) * 0.25 + n(x * 4.3, y * 4.3) * 0.15 + n(x * 9, y * 9) * 0.1;

  // Rind: red blush over yellow-green, fine speckles and a few bruises, like the real one in the photos.
  const rindTex = canvasTex(1024, 512, (g, w, h) => {
    const img = g.createImageData(w, h);
    const sp = noise2(29);
    for (let y = 0; y < h; y++) {
      for (let x = 0; x < w; x++) {
        const u = x / w;
        const v = y / h;
        const blush = Math.min(1, Math.max(0, fbm(u * 6, v * 3) * 1.6 - 0.35 + (0.55 - v) * 0.6));
        let r = 205 + (178 - 205) * blush;
        let gg = 176 + (62 - 176) * blush;
        let bl = 92 + (48 - 92) * blush;
        const s = sp(u * 180, v * 90);
        if (s > 0.8) { const k = (s - 0.8) * 3; r *= 1 - k * 0.35; gg *= 1 - k * 0.5; bl *= 1 - k * 0.5; }
        const bruise = fbm(u * 3 + 7, v * 2 + 3);
        if (bruise > 0.66) { const k = Math.min(1, (bruise - 0.66) * 6); r = r * (1 - k) + 70 * k; gg = gg * (1 - k) + 45 * k; bl = bl * (1 - k) + 25 * k; }
        const o = (y * w + x) * 4;
        img.data[o] = r; img.data[o + 1] = gg; img.data[o + 2] = bl; img.data[o + 3] = 255;
      }
    }
    g.putImageData(img, 0, 0);
  });
  const thetaCut = Math.acos(cut / R);
  const rindGeo = new THREE.SphereGeometry(R, 128, 64, 0, Math.PI * 2, thetaCut, Math.PI - thetaCut);
  // A little lumpy, as fruit is.
  const p = rindGeo.attributes.position;
  const v3 = new THREE.Vector3();
  for (let i = 0; i < p.count; i++) {
    v3.fromBufferAttribute(p, i);
    const k = 1 + (fbm(Math.atan2(v3.z, v3.x) * 1.2 + 5, v3.y * 3) - 0.5) * 0.06;
    if (v3.y < cut - 0.002) v3.multiplyScalar(k);
    p.setXYZ(i, v3.x, v3.y, v3.z);
  }
  rindGeo.computeVertexNormals();
  const rindMat = new THREE.MeshPhysicalMaterial({
    map: rindTex, roughness: 0.42, clearcoat: 0.35, clearcoatRoughness: 0.4, bumpMap: rindTex, bumpScale: 0.6,
  });
  const rind = new THREE.Mesh(rindGeo, rindMat);
  rind.castShadow = true;
  const pith = new THREE.MeshPhysicalMaterial({ color: '#f2e6b3', roughness: 0.75, sheen: 1, sheenColor: '#fff6d0', side: THREE.BackSide });
  const inner = new THREE.Mesh(rindGeo.clone().scale(0.93, 0.93, 0.93), pith);
  const rOut = Math.sqrt(R * R - cut * cut);
  const rim = new THREE.Mesh(
    new THREE.RingGeometry(rOut * 0.93, rOut * 1.0, 128),
    new THREE.MeshPhysicalMaterial({ color: '#efd77e', roughness: 0.7, side: THREE.DoubleSide }),
  );
  rim.rotation.x = -Math.PI / 2;
  rim.position.y = cut;
  // The pale membrane between the seeds, under the top layer.
  const membraneTex = canvasTex(512, 512, (g, w, h) => {
    const img = g.createImageData(w, h);
    for (let y = 0; y < h; y++) {
      for (let x = 0; x < w; x++) {
        const f = fbm(x / 60, y / 60);
        const o = (y * w + x) * 4;
        img.data[o] = 236 + f * 14; img.data[o + 1] = 222 + f * 18 - (f > 0.62 ? 30 : 0); img.data[o + 2] = 168 + f * 30; img.data[o + 3] = 255;
      }
    }
    g.putImageData(img, 0, 0);
  });
  const membrane = new THREE.Mesh(
    new THREE.CircleGeometry(rOut * 0.93, 96),
    new THREE.MeshPhysicalMaterial({ map: membraneTex, roughness: 0.7, sheen: 0.8, sheenColor: '#fff' }),
  );
  membrane.rotation.x = -Math.PI / 2;
  membrane.position.y = cut - 0.03;

  // Seeds (arils): glassy red drops, packed inside, the top layer showing above the membrane.
  const r = rng(5);
  const homes = [];
  const far = (pt, d) => homes.every((h) => h.distanceToSquared(pt) >= d * d);
  // The cut face first, packed tight so it reads as a face of seeds; then the inside, which shows when the rind turns to glass.
  for (let tries = 0; tries < 30000; tries++) {
    const a = r() * Math.PI * 2;
    const rad = Math.sqrt(r()) * rOut * 0.9;
    const pt = new THREE.Vector3(Math.cos(a) * rad, cut - 0.006 + r() * 0.016, Math.sin(a) * rad);
    if (far(pt, 0.056)) homes.push(pt);
  }
  for (let tries = 0; tries < 60000 && homes.length < FRUIT.arils; tries++) {
    const pt = new THREE.Vector3(r() * 2 - 1, -r(), r() * 2 - 1).normalize().multiplyScalar(Math.cbrt(r()) * R * 0.86);
    pt.y = Math.min(pt.y, cut - 0.05);
    if (pt.lengthSq() > (R * 0.86) ** 2) continue;
    if (far(pt, 0.064)) homes.push(pt);
  }
  const arilGeo = new THREE.IcosahedronGeometry(1, 2);
  arilGeo.scale(0.031, 0.04, 0.031);
  // Glassy without real transmission (which draws the whole scene a second time): clearcoat, sheen and a glow inside.
  const arilMat = new THREE.MeshPhysicalMaterial({
    color: '#a8001c', roughness: 0.16, metalness: 0, clearcoat: 1, clearcoatRoughness: 0.03,
    specularIntensity: 1, specularColor: '#ffd0d6', sheen: 0.6, sheenRoughness: 0.35, sheenColor: '#ff4d63',
    emissive: '#5a0010', emissiveIntensity: 0.45,
  });
  const arils = new THREE.InstancedMesh(arilGeo, arilMat, homes.length);
  arils.castShadow = true;
  const col = new THREE.Color();
  const spins = homes.map(() => new THREE.Euler(r() * 6.28, r() * 6.28, r() * 6.28));
  homes.forEach((h, i) => {
    col.setHSL((0.975 + r() * 0.035) % 1, 0.9, 0.3 + r() * 0.14);
    arils.setColorAt(i, col);
  });
  arils.frustumCulled = false;

  const shell = new THREE.Group();
  shell.add(rind, inner, rim, membrane);
  const shellGhost = new THREE.Mesh(rindGeo, ghostMaterial());
  shellGhost.material.uniforms.uColor.value.set('#ffd9b0');
  group.add(shell, shellGhost, arils);
  return { group, shell, shellGhost, rind, inner, rim, membrane, arils, homes, spins, rand: homes.map(() => [r(), r(), r(), r()]) };
}

// ---------------------------------------------------------------- the logo

export function buildLogo() {
  const S = 2.1 / LOGO.markWidth;
  const cx = LOGO.markWidth / 2;
  const cy = LOGO.markHeight / 2;
  const extrude = (d, depth, ox, oy) => {
    const data = new SVGLoader().parse(`<svg xmlns="http://www.w3.org/2000/svg"><path d="${d}"/></svg>`);
    const shapes = data.paths.flatMap((pp) => pp.toShapes(true));
    const g = new THREE.ExtrudeGeometry(shapes, {
      depth, curveSegments: 14, bevelEnabled: true, bevelThickness: 7, bevelSize: 3.5, bevelOffset: -3.5, bevelSegments: 5,
    });
    g.translate(-ox, -oy, -depth / 2);
    g.scale(S, -S, -S); // SVG y points down; mirroring y and z together keeps the faces' winding
    return g;
  };
  const bowlMat = new THREE.MeshPhysicalMaterial({ color: '#ffffff', roughness: 0.3, clearcoat: 1, clearcoatRoughness: 0.06 });
  const starMat = new THREE.MeshPhysicalMaterial({
    color: GREEN, emissive: GREEN, emissiveIntensity: 0.4, roughness: 0.22, clearcoat: 1, clearcoatRoughness: 0.05,
  });
  const bowl = new THREE.Mesh(extrude(LOGO.bowl, 70, cx, cy), bowlMat);
  const star = new THREE.Mesh(extrude(LOGO.star, 90, LOGO.starCenterX, LOGO.starCenterY), starMat);
  const starPivot = new THREE.Group();
  starPivot.position.set((LOGO.starCenterX - cx) * S, -(LOGO.starCenterY - cy) * S, 0.02);
  starPivot.add(star);
  const spin = new THREE.Group();
  spin.add(bowl, starPivot);
  const root = new THREE.Group();
  root.add(spin);
  return { root, spin, bowl, star, starPivot, bowlMat, starMat, starRestY: starPivot.position.y };
}
