// The film-quality render: each frame is the average of many renders, each a little different, as a camera with a
// real lens, a real shutter and large soft lights would see it.
//   - the time moves within the shutter (motion blur),
//   - the camera moves across its aperture while keeping the focus point still (depth of field),
//   - the lights move across their size (soft shadows) and a sky light comes from many directions (soft occlusion),
//   - the picture moves by less than a pixel (smooth edges).
// It runs in linear light and is tone-mapped once at the end, as a camera would. Too slow for the live page; the
// videos are made with it (tools/render_video.mjs), and the live page draws one plain sample per frame.
import * as THREE from 'three';

/** Points spread evenly on a unit disc (a sunflower pattern), so every frame uses the same pattern: no flicker. */
export function discSamples(n, seed = 0) {
  const g = Math.PI * (3 - Math.sqrt(5));
  return Array.from({ length: n }, (_, i) => {
    const r = Math.sqrt((i + 0.5) / n);
    const a = i * g + seed;
    return [Math.cos(a) * r, Math.sin(a) * r];
  });
}

/** Directions over the upper hemisphere, cosine-weighted, the same every frame. */
export function domeSamples(n) {
  return discSamples(n, 1.3).map(([x, z]) => new THREE.Vector3(x, Math.sqrt(Math.max(0, 1 - x * x - z * z)), z));
}

export function createCinema(renderer) {
  const size = new THREE.Vector2();
  let frameRT = null;
  let accRT = null;
  const quadCam = new THREE.OrthographicCamera(-1, 1, 1, -1, 0, 1);
  const quadGeo = new THREE.PlaneGeometry(2, 2);
  // Adds one sample's light at weight 1/n. Its alpha is ignored: glowing layers drawn additively push a frame's
  // alpha above 1, which would otherwise count that sample more than once.
  const addMat = new THREE.ShaderMaterial({
    uniforms: { map: { value: null }, uW: { value: 1 } },
    vertexShader: 'varying vec2 vUv; void main(){ vUv = uv; gl_Position = vec4(position.xy, 0., 1.); }',
    fragmentShader: 'uniform sampler2D map; uniform float uW; varying vec2 vUv; void main(){ gl_FragColor = vec4(texture2D(map, vUv).rgb * uW, 1.0); }',
    blending: THREE.CustomBlending, blendSrc: THREE.OneFactor, blendDst: THREE.OneFactor, blendEquation: THREE.AddEquation,
    blendSrcAlpha: THREE.ZeroFactor, blendDstAlpha: THREE.OneFactor,
    depthTest: false, depthWrite: false, transparent: true,
  });
  const addQuad = new THREE.Mesh(quadGeo, addMat);
  const addScene = new THREE.Scene();
  addScene.add(addQuad);
  // The final copy to the screen: tone mapping and sRGB are applied here, once, to the averaged light.
  const outMat = new THREE.MeshBasicMaterial({ depthTest: false, depthWrite: false });
  const outScene = new THREE.Scene();
  outScene.add(new THREE.Mesh(quadGeo, outMat));

  function ensure() {
    renderer.getDrawingBufferSize(size);
    if (frameRT && frameRT.width === size.x && frameRT.height === size.y) return;
    frameRT?.dispose();
    accRT?.dispose();
    const opts = { type: THREE.FloatType, depthBuffer: true, samples: 0 };
    frameRT = new THREE.WebGLRenderTarget(size.x, size.y, { ...opts, type: THREE.HalfFloatType });
    accRT = new THREE.WebGLRenderTarget(size.x, size.y, { ...opts, depthBuffer: false });
  }

  /**
   * Draws one film frame. sample(i, n) sets the scene for sub-sample i (time, lights, camera); it must leave the
   * camera's view offset to us. Returns nothing; the result is on the screen.
   */
  function render(scene, cam, n, sample) {
    ensure();
    const jit = discSamples(n, 0.7);
    const clear = new THREE.Color();
    const clearA = renderer.getClearAlpha();
    renderer.getClearColor(clear);
    const autoClear = renderer.autoClear;
    renderer.autoClear = false;            // the average builds up in accRT; never clear it between samples
    renderer.setRenderTarget(accRT);
    renderer.setClearColor(0x000000, 1);
    renderer.clear(true, true, true);
    renderer.setClearColor(clear, clearA);
    addMat.uniforms.map.value = frameRT.texture;
    addMat.uniforms.uW.value = 1 / n;
    for (let i = 0; i < n; i++) {
      sample(i, n);
      // less than a pixel of shift, for smooth edges
      cam.setViewOffset(size.x, size.y, jit[i][0] * 0.5, jit[i][1] * 0.5, size.x, size.y);
      renderer.setRenderTarget(frameRT);
      renderer.clear(true, true, true);
      renderer.render(scene, cam);
      cam.clearViewOffset();
      renderer.setRenderTarget(accRT);
      renderer.render(addScene, quadCam);
    }
    renderer.setRenderTarget(null);
    outMat.map = accRT.texture;
    renderer.clear(true, true, true);
    renderer.render(outScene, quadCam);
    renderer.autoClear = autoClear;
  }

  return { render };
}

/**
 * Moves a camera across a lens of the given radius, keeping the point it looks at in focus.
 * Call after the camera is placed and pointed at `focus`.
 */
export function lensShift(cam, focus, radius, [u, v]) {
  if (!radius) return;
  const right = new THREE.Vector3().setFromMatrixColumn(cam.matrixWorld, 0);
  const up = new THREE.Vector3().setFromMatrixColumn(cam.matrixWorld, 1);
  cam.position.addScaledVector(right, u * radius).addScaledVector(up, v * radius);
  const keepUp = cam.up.clone();
  cam.lookAt(focus);
  cam.up.copy(keepUp);
  cam.updateMatrixWorld(true);
}
