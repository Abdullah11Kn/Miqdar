// The 3D models, built in code: the Miqdar scale (from Abdullah's photos of the real one, 2026-12-04), what is
// inside it, a pomegranate with its seeds, and the logo. Units: 1 = 10 cm.
import * as THREE from 'three';
import { SVGLoader } from 'three/examples/jsm/loaders/SVGLoader.js';
import { RoundedBoxGeometry } from 'three/examples/jsm/geometries/RoundedBoxGeometry.js';
import { mergeGeometries } from 'three/examples/jsm/utils/BufferGeometryUtils.js';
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

// Proportions measured from Abdullah's photos of the real scale (2026-12-04): the body is about twice as wide as it is
// tall, its top 1.8 times as deep as it is tall and its foot 2.4 times; the front slopes back to the top; the plate,
// raised on a short post, covers about 70% of the top's depth; the arm stands against the back wall, rises to about
// 2.4 times the body's height and bends forward with a chamfered corner, the camera under its tip; a rocker switch and
// the cable socket on the back under the arm; six vents low on each side near the back; a foot at each end.
const H = 1.18;                 // body height
const ZB = -1.25;               // back face
const ZT = ZB + 2.14;           // front edge of the top
const ZF = ZB + 2.83;           // front edge of the foot
const W = 2.36;
const LID = 0.012;
const STUB = 0.05;              // the post under the plate
const PLATE_T = 0.045;
// The arm's head, as in the close-up photo: the post ends at `top`; above it the head's back rises at a slant to a
// peak, its top slopes down to a short tip pointing forward, and its underside rises gently to the tip. The camera
// sits under the head, angled down at the plate.
const ARM = { w: 0.38, back: ZB - 0.17, front: ZB - 0.005, bottom: 0.27, top: 2.6, peakZ: 0.34, peakY: 0.17, tipZ: 0.47, tipTop: 0.1, tipUnder: 0.055, camZ: 0.29 };
export const SCALE = {
  width: W,
  top: H,
  back: ZB,
  frontTop: ZT,
  frontFoot: ZF,
  plateZ: ZB + 0.556 * 2.14,
  plateR: 0.74,
  plateBase: H + LID + STUB,
  plateT: PLATE_T,
  plateTop: H + LID + STUB + PLATE_T,
  armTop: ARM.top + ARM.peakY,
  cellY: H - 0.12,
  camera: new THREE.Vector3(0, ARM.top - 0.035, ARM.back + ARM.camZ), // the lens, under the arm's head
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
  // Ivory PLA, as printed: satin, faintly lined.
  const lines = canvasTex(256, 256, (g, w, h) => {
    const img = g.createImageData(w, h);
    const n = noise2(77);
    for (let y = 0; y < h; y++) for (let x = 0; x < w; x++) {
      const v = 128 + Math.sin((y / h) * Math.PI * 2 * 48) * 30 + (n(x / 9, y / 3) - 0.5) * 40;
      const o = (y * w + x) * 4;
      img.data[o] = img.data[o + 1] = img.data[o + 2] = v; img.data[o + 3] = 255;
    }
    g.putImageData(img, 0, 0);
  }, false);
  lines.wrapS = lines.wrapT = THREE.RepeatWrapping;
  lines.repeat.set(2, 2);
  const pla = new THREE.MeshPhysicalMaterial({
    color: '#efede3', roughness: 0.6, metalness: 0, sheen: 0.35, sheenRoughness: 0.8, sheenColor: '#fffdf2',
    bumpMap: lines, bumpScale: 0.12,
  });
  const dark = new THREE.MeshPhysicalMaterial({ color: '#0b0b0b', roughness: 0.35, clearcoat: 0.6 });
  const hole = new THREE.MeshStandardMaterial({ color: '#4c4a40', roughness: 0.9 });

  // Body: the side profile, with a foot at each end and the sloped front, extruded across the width.
  const b = 0.035;
  const prof = [
    [ZB + b, b], [ZB + 0.12, b], [ZB + 0.12, 0.055], [ZF - 0.2, 0.055], [ZF - 0.2, b], [ZF - b, b],
    [ZT + 0.03, H - b], [ZB + b, H - b],
  ];
  const shape = new THREE.Shape();
  shape.moveTo(prof[0][0], prof[0][1]);
  prof.slice(1).forEach(([u, v]) => shape.lineTo(u, v));
  shape.closePath();
  const bodyGeo = new THREE.ExtrudeGeometry(shape, {
    depth: W - 2 * b, bevelEnabled: true, bevelThickness: b, bevelSize: b, bevelSegments: 5, curveSegments: 4,
  });
  bodyGeo.rotateY(-Math.PI / 2);
  bodyGeo.translate((W - 2 * b) / 2, 0, 0);
  bodyGeo.computeVertexNormals();
  const body = new THREE.Mesh(bodyGeo, pla);
  body.castShadow = true;
  body.receiveShadow = true;
  const bodyGhost = new THREE.Mesh(bodyGeo, ghostMaterial());
  const edges = new THREE.LineSegments(
    new THREE.EdgesGeometry(bodyGeo, 35),
    new THREE.LineBasicMaterial({ color: '#dff7ea', transparent: true, opacity: 0, depthWrite: false }),
  );

  // The lid on top, inset from the edges with a fine seam.
  const panel = new THREE.Mesh(box(W - 0.15, LID, ZT - ZB - 0.15, 0.006), pla);
  panel.position.set(0, H + LID / 2 - 0.001, (ZB + ZT) / 2);
  panel.castShadow = panel.receiveShadow = true;

  // Plate: a thin disc with a chamfered edge, on a short post that shows as a gap beneath it.
  // The rim is turned (a lathe); the top is a flat disc of its own, because a lathe's centre point shades badly.
  const pprof = [[0.69, PLATE_T], [0.715, PLATE_T], [0.74, PLATE_T - 0.016], [0.74, 0.008], [0.73, 0], [0.05, 0]]
    .map(([r, y]) => new THREE.Vector2(r, y));
  const plateGeo = mergeGeometries([
    new THREE.LatheGeometry(pprof, 128).toNonIndexed(),
    new THREE.CircleGeometry(0.6905, 128).rotateX(-Math.PI / 2).translate(0, PLATE_T, 0).toNonIndexed(),
  ]);
  // the plate is smooth: no print lines, which shimmer on a disc seen from above
  const plateMat = pla.clone();
  plateMat.bumpMap = null;
  const plate = new THREE.Mesh(plateGeo, plateMat);
  plate.castShadow = plate.receiveShadow = true;
  const stub = new THREE.Mesh(new THREE.CylinderGeometry(0.13, 0.13, STUB, 32), pla);
  stub.position.y = -STUB / 2;
  const plateGroup = new THREE.Group();
  plateGroup.add(plate, stub);
  plateGroup.position.set(0, SCALE.plateBase, SCALE.plateZ);
  const plateGhost = new THREE.Mesh(plate.geometry, ghostMaterial());
  plateGroup.add(plateGhost);

  // Arm: one piece, its side profile extruded across its width: up the back wall, a chamfered corner, forward to the tip.
  const A = ARM;
  const armShape = new THREE.Shape();
  [[A.back, A.bottom], [A.front, A.bottom], [A.front, A.top], [A.back + A.tipZ, A.top + A.tipUnder],
    [A.back + A.tipZ, A.top + A.tipTop], [A.back + A.peakZ, A.top + A.peakY], [A.back, A.top]]
    .forEach(([z, y], i) => (i ? armShape.lineTo(z, y) : armShape.moveTo(z, y)));
  armShape.closePath();
  const ab = 0.012;
  const armGeo = new THREE.ExtrudeGeometry(armShape, { depth: A.w - 2 * ab, bevelEnabled: true, bevelThickness: ab, bevelSize: ab, bevelSegments: 3 });
  armGeo.rotateY(-Math.PI / 2);
  armGeo.translate((A.w - 2 * ab) / 2, 0, 0);
  armGeo.computeVertexNormals();
  const arm = new THREE.Group();
  const armMesh = new THREE.Mesh(armGeo, pla);
  armMesh.castShadow = armMesh.receiveShadow = true;
  // The camera under the tip: a square bezel with the lens.
  // The camera module: a dark square under the head, flat against its underside, the lens aimed at the plate.
  const camHousing = new THREE.Mesh(box(0.13, 0.035, 0.13, 0.008), new THREE.MeshPhysicalMaterial({ color: '#1d1d1b', roughness: 0.45 }));
  camHousing.position.copy(SCALE.camera).add(new THREE.Vector3(0, 0.035, 0));
  // aimed at the plate, as the real one is
  const aim = new THREE.Quaternion().setFromUnitVectors(
    new THREE.Vector3(0, -1, 0),
    new THREE.Vector3(0, SCALE.plateTop, SCALE.plateZ).sub(SCALE.camera).normalize(),
  );
  camHousing.rotation.x = -Math.atan2(A.tipUnder, A.tipZ - (A.front - A.back));
  const lens = new THREE.Mesh(
    new THREE.SphereGeometry(0.04, 48, 24, 0, Math.PI * 2, Math.PI / 2, Math.PI / 2),
    new THREE.MeshPhysicalMaterial({ color: '#05070a', roughness: 0.05, metalness: 0.2, clearcoat: 1, iridescence: 0.6 }),
  );
  lens.position.copy(SCALE.camera).add(new THREE.Vector3(0, 0.012, 0));
  lens.quaternion.copy(aim);
  arm.add(armMesh, camHousing, lens);
  const armGhost = new THREE.Group();
  armGhost.add(new THREE.Mesh(armGeo, ghostMaterial()));

  // Touchscreen on the sloped front: black glass in a bezel, showing the scale's real screen.
  const bottom = new THREE.Vector2(ZF - 0.02, 0.06);   // (z, y)
  const topEdge = new THREE.Vector2(ZT + 0.03, H);
  const d = topEdge.clone().sub(bottom);
  const slopeLen = d.length();
  d.normalize();
  const tilt = Math.atan2(-d.x, d.y);
  const at = bottom.clone().addScaledVector(d, slopeLen * 0.5);
  const screen = new THREE.Group();
  screen.position.set(0, at.y, at.x);
  screen.rotation.x = -tilt;
  screen.translateZ(0.012);
  const bezel = new THREE.Mesh(box(0.98, 0.76, 0.02, 0.01), new THREE.MeshPhysicalMaterial({ color: '#050505', roughness: 0.2, clearcoat: 1 }));
  const display = new THREE.Mesh(new THREE.PlaneGeometry(0.86, 0.645), new THREE.MeshBasicMaterial({ map: screenTexture, toneMapped: false }));
  display.position.z = 0.0105;
  const glass = new THREE.Mesh(
    new THREE.PlaneGeometry(0.96, 0.74),
    new THREE.MeshPhysicalMaterial({ color: '#000', roughness: 0.04, transparent: true, opacity: 0.12, clearcoat: 1 }),
  );
  glass.position.z = 0.012;
  // the flat cable showing in the slot under the glass, as on the real one
  const slot = new THREE.Mesh(new THREE.PlaneGeometry(0.62, 0.03), new THREE.MeshStandardMaterial({ color: '#8a5a1c', roughness: 0.5, metalness: 0.3 }));
  slot.position.set(0, -0.4, 0.002);
  screen.add(bezel, display, glass, slot);

  // Vents: six slots low on each side, near the back.
  const vents = new THREE.Group();
  [-1, 1].forEach((side) => {
    for (let i = 0; i < 6; i++) {
      const v = new THREE.Mesh(box(0.012, 0.034, 0.2, 0.012), hole);
      v.position.set(side * (W / 2 + 0.001), 0.36 + i * 0.075, ZB + 0.27);
      vents.add(v);
    }
  });

  // On the back: the rocker switch under the arm and the cable socket beside it.
  const back = new THREE.Group();
  const rocker = new THREE.Mesh(box(0.13, 0.2, 0.05, 0.01), dark);
  rocker.position.set(0.02, 0.15, ZB - 0.02);
  const socket = new THREE.Mesh(box(0.1, 0.05, 0.03, 0.01), dark);
  socket.position.set(-0.22, 0.14, ZB - 0.012);
  back.add(rocker, socket);

  // The power cable, out of the socket and away across the table.
  // out to the side, so it never runs up behind the scale in a shot from the front
  const cablePts = [[-0.22, 0.14, ZB - 0.05], [-0.32, 0.06, ZB - 0.2], [-0.8, 0.02, ZB - 0.32], [-1.7, 0.02, ZB - 0.25], [-3.2, 0.02, ZB - 0.1]]
    .map((p) => new THREE.Vector3(...p));
  const cable = new THREE.Mesh(
    new THREE.TubeGeometry(new THREE.CatmullRomCurve3(cablePts), 80, 0.02, 10),
    new THREE.MeshPhysicalMaterial({ color: '#111', roughness: 0.4, clearcoat: 0.5 }),
  );
  cable.castShadow = true;

  const inside = buildInside();

  root.add(body, bodyGhost, edges, panel, plateGroup, arm, armGhost, screen, vents, back, cable, inside.group);
  return {
    root, body, bodyGhost, edges, panel, plateGroup, plateGhost, arm, armGhost, screen, display, vents, back, cable, inside,
    solids: [body, panel, plate, armMesh, vents],
  };
}

function buildInside() {
  const group = new THREE.Group();
  const pcb = new THREE.MeshPhysicalMaterial({ color: '#15603a', roughness: 0.45, clearcoat: 0.4 });
  const metal = new THREE.MeshPhysicalMaterial({ color: '#c9ccd1', roughness: 0.32, metalness: 1 });
  const chip = new THREE.MeshPhysicalMaterial({ color: '#141414', roughness: 0.5 });
  const gold = new THREE.MeshPhysicalMaterial({ color: '#d4a64a', roughness: 0.3, metalness: 1 });

  // Raspberry Pi 4, on the floor of the case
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
  pi.position.set(-0.3, 0.1, ZB + 0.6);

  // Load cell: an aluminium bar under the plate, with its two holes and the strain gauge under a label.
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
  cell.position.set(0, SCALE.cellY, SCALE.plateZ);

  // HX711, the amplifier that reads the load cell
  const hx = new THREE.Group();
  const hxBoard = new THREE.Mesh(box(0.24, 0.012, 0.14, 0.006), pcb);
  const hxChip = new THREE.Mesh(box(0.08, 0.016, 0.05, 0.003), chip);
  hxChip.position.y = 0.012;
  hx.add(hxBoard, hxChip);
  hx.position.set(0.6, 0.5, ZB + 0.35);

  // Wires from the load cell to the HX711
  const wires = new THREE.Group();
  ['#d33', '#222', '#2a6', '#eee'].forEach((c, i) => {
    const curve = new THREE.CatmullRomCurve3([
      new THREE.Vector3(0.62, SCALE.cellY, SCALE.plateZ + (i - 1.5) * 0.02),
      new THREE.Vector3(0.78, SCALE.cellY - 0.2, SCALE.plateZ - 0.3),
      new THREE.Vector3(0.66, 0.65, ZB + 0.45 + i * 0.01),
      new THREE.Vector3(0.6, 0.51, ZB + 0.35 + (i - 1.5) * 0.02),
    ]);
    wires.add(new THREE.Mesh(new THREE.TubeGeometry(curve, 40, 0.007, 6), new THREE.MeshPhysicalMaterial({ color: c, roughness: 0.4 })));
  });

  // Camera Module 3, in the arm's tip
  const camMod = new THREE.Group();
  const camBoard = new THREE.Mesh(box(0.25, 0.012, 0.24, 0.01), pcb);
  const camBody = new THREE.Mesh(box(0.085, 0.05, 0.085, 0.006), chip);
  camBody.position.y = -0.03;
  const camLens = new THREE.Mesh(new THREE.CylinderGeometry(0.03, 0.03, 0.03, 32), metal);
  camLens.position.y = -0.065;
  camMod.add(camBoard, camBody, camLens);
  camMod.position.copy(SCALE.camera).add(new THREE.Vector3(0, 0.08, 0));

  // Touchscreen's own board, behind the glass
  const tsBoard = new THREE.Mesh(box(0.9, 0.012, 0.68, 0.01), pcb);

  group.add(pi, cell, hx, wires, camMod, tsBoard);
  group.traverse((o) => { if (o.isMesh) o.castShadow = true; });
  [pi, cell, hx, camMod].forEach((o) => { o.userData.base = o.position.clone(); });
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
