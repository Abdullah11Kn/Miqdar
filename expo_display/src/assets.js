// Real assets, embedded into the built page so it still opens from a USB stick with no internet:
// photo-scanned food and photo-studio light captures from Poly Haven (polyhaven.com), all CC0.
import * as THREE from 'three';
import { GLTFLoader } from 'three/examples/jsm/loaders/GLTFLoader.js';
import { HDRLoader } from 'three/examples/jsm/loaders/HDRLoader.js';

import bananasGltf from '../assets/bananas/bananas.gltf';
import bananasBin from '../assets/bananas/bananas.bin';
import bananasNor from '../assets/bananas/textures/bananas_nor_gl_2k.jpg';
import bananasDiff from '../assets/bananas/textures/bananas_diff_2k.jpg';
import bananasArm from '../assets/bananas/textures/bananas_arm_2k.jpg';
import pomGltf from '../assets/food_pomegranate_01/food_pomegranate_01.gltf';
import pomBin from '../assets/food_pomegranate_01/food_pomegranate_01.bin';
import pomNor from '../assets/food_pomegranate_01/textures/food_pomegranate_01_nor_gl_2k.jpg';
import pomDiff from '../assets/food_pomegranate_01/textures/food_pomegranate_01_diff_2k.jpg';
import pomRough from '../assets/food_pomegranate_01/textures/food_pomegranate_01_rough_2k.jpg';
import appleGltf from '../assets/food_apple_01/food_apple_01.gltf';
import appleBin from '../assets/food_apple_01/food_apple_01.bin';
import appleDiff from '../assets/food_apple_01/textures/food_apple_01_diff_2k.jpg';
import appleNor from '../assets/food_apple_01/textures/food_apple_01_nor_gl_2k.jpg';
import appleRough from '../assets/food_apple_01/textures/food_apple_01_rough_2k.jpg';
import kiwiGltf from '../assets/food_kiwi_01/food_kiwi_01.gltf';
import kiwiBin from '../assets/food_kiwi_01/food_kiwi_01.bin';
import kiwiDiff from '../assets/food_kiwi_01/textures/food_kiwi_01_diff_2k.jpg';
import kiwiNor from '../assets/food_kiwi_01/textures/food_kiwi_01_nor_gl_2k.jpg';
import kiwiRough from '../assets/food_kiwi_01/textures/food_kiwi_01_rough_2k.jpg';
import lycheeGltf from '../assets/food_lychee_01/food_lychee_01.gltf';
import lycheeBin from '../assets/food_lychee_01/food_lychee_01.bin';
import lycheeDiff from '../assets/food_lychee_01/textures/food_lychee_01_diff_2k.jpg';
import lycheeNor from '../assets/food_lychee_01/textures/food_lychee_01_nor_gl_2k.jpg';
import lycheeRough from '../assets/food_lychee_01/textures/food_lychee_01_rough_2k.jpg';
import hdrStudio from '../assets/hdri/photo_studio_01_1k.hdr';
import hdrSmall from '../assets/hdri/studio_small_09_1k.hdr';

const FILES = {
  bananas: { gltf: bananasGltf, files: { 'bananas.bin': bananasBin, 'textures/bananas_nor_gl_2k.jpg': bananasNor, 'textures/bananas_diff_2k.jpg': bananasDiff, 'textures/bananas_arm_2k.jpg': bananasArm } },
  pomegranate: { gltf: pomGltf, files: { 'food_pomegranate_01.bin': pomBin, 'textures/food_pomegranate_01_nor_gl_2k.jpg': pomNor, 'textures/food_pomegranate_01_diff_2k.jpg': pomDiff, 'textures/food_pomegranate_01_rough_2k.jpg': pomRough } },
  apple: { gltf: appleGltf, files: { 'food_apple_01.bin': appleBin, 'textures/food_apple_01_diff_2k.jpg': appleDiff, 'textures/food_apple_01_nor_gl_2k.jpg': appleNor, 'textures/food_apple_01_rough_2k.jpg': appleRough } },
  kiwi: { gltf: kiwiGltf, files: { 'food_kiwi_01.bin': kiwiBin, 'textures/food_kiwi_01_diff_2k.jpg': kiwiDiff, 'textures/food_kiwi_01_nor_gl_2k.jpg': kiwiNor, 'textures/food_kiwi_01_rough_2k.jpg': kiwiRough } },
  lychee: { gltf: lycheeGltf, files: { 'food_lychee_01.bin': lycheeBin, 'textures/food_lychee_01_diff_2k.jpg': lycheeDiff, 'textures/food_lychee_01_nor_gl_2k.jpg': lycheeNor, 'textures/food_lychee_01_rough_2k.jpg': lycheeRough } },
};

const cache = {};
/** A scanned model as a three.js scene, its file references pointed at the embedded copies. */
export function loadScan(name) {
  cache[name] ??= (async () => {
    const { gltf, files } = FILES[name];
    const json = JSON.parse(gltf);
    json.buffers.forEach((b) => { b.uri = files[b.uri]; });
    json.images.forEach((im) => { im.uri = files[im.uri]; });
    const loaded = await new GLTFLoader().parseAsync(JSON.stringify(json), '');
    loaded.scene.traverse((o) => {
      if (!o.isMesh) return;
      o.castShadow = true;
      o.receiveShadow = true;
      o.material.side = THREE.FrontSide;
      Object.values(o.material).forEach((v) => { if (v && v.isTexture) v.anisotropy = 8; });
    });
    return loaded.scene;
  })();
  return cache[name];
}

/** A photo-studio light capture, ready to light a scene and appear in its reflections. */
export async function loadStudio(renderer, which = 'studio') {
  const url = which === 'small' ? hdrSmall : hdrStudio;
  const tex = await new HDRLoader().loadAsync(url);
  tex.mapping = THREE.EquirectangularReflectionMapping;
  const pmrem = new THREE.PMREMGenerator(renderer);
  const env = pmrem.fromEquirectangular(tex).texture;
  tex.dispose();
  pmrem.dispose();
  return env;
}
