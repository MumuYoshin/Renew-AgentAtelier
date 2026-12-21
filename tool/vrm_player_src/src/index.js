import * as THREE from 'three';
import { GLTFLoader } from 'three/examples/jsm/loaders/GLTFLoader.js';
import { VRMLoaderPlugin, VRMUtils } from '@pixiv/three-vrm';
import {
  VRMAnimationLoaderPlugin,
  createVRMAnimationClip,
} from '@pixiv/three-vrm-animation';

function postHost(type, value) {
  try {
    if (window.VrmHost && typeof window.VrmHost.postMessage === 'function') {
      window.VrmHost.postMessage(JSON.stringify({ type, value }));
    }
  } catch (_) {
    // Ignore host transport failures during teardown.
  }
}

function clamp(v, min, max) {
  return Math.max(min, Math.min(max, v));
}

function lerp(a, b, t) {
  return a + (b - a) * t;
}

class VrmStagePlayer {
  constructor() {
    this.canvas = document.getElementById('stage');
    this.renderer = null;
    this.scene = new THREE.Scene();
    this.camera = new THREE.PerspectiveCamera(28, 1, 0.1, 40);

    this.vrm = null;
    this.mixer = null;
    this.idleAction = null;
    this.oneShotAction = null;
    this.vrmaCache = new Map();
    this.manifest = {};

    this.baseTarget = new THREE.Vector3(0, 1.35, 0);
    this.baseDistance = 1.65;

    this.targetCam = { yaw: 0, pitch: 0, distanceScale: 1, panX: 0, panY: 0 };
    this.currentCam = { yaw: 0, pitch: 0, distanceScale: 1, panX: 0, panY: 0 };

    this.state = {
      expression: 'neutral',
      intensity: 'normal',
      action: null,
      actionNonce: 0,
      speaking: false,
      speechEnergy: 0,
      paused: false,
    };
    this.lastActionNonce = -1;

    this.expressionWeights = new Map();
    this.blinkTimer = 2.8;
    this.blinkProgress = -1;
    this.elapsed = 0;

    this.lookTarget = new THREE.Object3D();
    this.lookTarget.position.set(0, 1.45, 2.0);
    this.scene.add(this.lookTarget);
    this.gazeOverrideTimer = 0;
    this.gazeTargetOffset = { x: 0, y: 0 };

    this.rafId = null;
    this.lastTime = 0;
    this.disposed = false;

    this._initRenderer();
    this._initLights();
    this._bindResize();
  }

  _initRenderer() {
    this.renderer = new THREE.WebGLRenderer({
      canvas: this.canvas,
      alpha: true,
      antialias: true,
      powerPreference: 'high-performance',
    });
    this.renderer.setClearColor(0x000000, 0);
    this.renderer.setPixelRatio(Math.min(window.devicePixelRatio || 1, 2));
    this.renderer.outputColorSpace = THREE.SRGBColorSpace;
    this._resize();

    this.canvas.addEventListener('webglcontextlost', (event) => {
      event.preventDefault();
      this._stopLoop();
      postHost('error', 'WebGL context lost');
    });
  }

  _initLights() {
    const hemi = new THREE.HemisphereLight(0xffffff, 0xc8ccd8, 0.95);
    hemi.position.set(0, 3, 1);
    this.scene.add(hemi);

    const key = new THREE.DirectionalLight(0xfffaf2, 1.15);
    key.position.set(1.2, 2.2, 2.5);
    this.scene.add(key);

    const rim = new THREE.DirectionalLight(0xdce8ff, 0.35);
    rim.position.set(-1.5, 1.5, -1.8);
    this.scene.add(rim);
  }

  _bindResize() {
    window.addEventListener('resize', () => this._resize());
  }

  _resize() {
    if (!this.renderer) return;
    const width = Math.max(1, window.innerWidth);
    const height = Math.max(1, window.innerHeight);
    this.camera.aspect = width / height;
    this.camera.updateProjectionMatrix();
    this.renderer.setSize(width, height, false);
  }

  async init(config) {
    try {
      const modelUrl = config.modelUrl || 'https://vrm.local/model/model.vrm';
      const manifestUrl = config.manifestUrl || 'https://vrm.local/model/vrm_manifest.json';

      try {
        const res = await fetch(manifestUrl);
        if (res.ok) {
          this.manifest = await res.json();
        }
      } catch (_) {
        this.manifest = {};
      }

      if (this.manifest && this.manifest.camera) {
        this.setCamera(this.manifest.camera, true);
      }

      const loader = new GLTFLoader();
      loader.register((parser) => new VRMLoaderPlugin(parser));

      const gltf = await loader.loadAsync(modelUrl);
      const vrm = gltf.userData.vrm;
      if (!vrm) {
        throw new Error('Loaded GLB does not contain valid VRM data.');
      }

      VRMUtils.removeUnnecessaryVertices(gltf.scene);
      VRMUtils.combineSkeletons(gltf.scene);
      VRMUtils.rotateVRM0(vrm);

      vrm.scene.traverse((obj) => {
        obj.frustumCulled = false;
      });

      this.vrm = vrm;
      this.scene.add(vrm.scene);

      if (vrm.lookAt) {
        vrm.lookAt.target = this.lookTarget;
      }

      this._autoFrame(vrm);
      this._applyCamera(true);
      this.mixer = new THREE.AnimationMixer(vrm.scene);

      // Load optional idle VRMA if present in manifest.
      const idlePath =
        this.manifest &&
        this.manifest.idle &&
        typeof this.manifest.idle.vrmaPath === 'string'
          ? this.manifest.idle.vrmaPath
          : null;
      if (idlePath) {
        try {
          const clip = await this._loadVrmaClip(idlePath);
          if (clip && this.mixer) {
            this.idleAction = this.mixer.clipAction(clip);
            this.idleAction.setLoop(THREE.LoopRepeat, Infinity);
            this.idleAction.play();
          }
        } catch (_) {
          // Fall back gracefully to procedural idle.
        }
      }

      const expressions = vrm.expressionManager
        ? vrm.expressionManager.expressions.map((e) => e.expressionName)
        : [];
      const actions =
        this.manifest && this.manifest.actions
          ? Object.keys(this.manifest.actions)
          : [];

      this._startLoop();
      postHost('ready', { expressions, actions });
    } catch (err) {
      postHost('error', String(err && err.message ? err.message : err));
    }
  }

  _autoFrame(vrm) {
    vrm.scene.updateMatrixWorld(true);
    const headNode = vrm.humanoid ? vrm.humanoid.getNormalizedBoneNode('head') : null;
    const hipsNode = vrm.humanoid ? vrm.humanoid.getNormalizedBoneNode('hips') : null;
    const chestNode =
      (vrm.humanoid && vrm.humanoid.getNormalizedBoneNode('upperChest')) ||
      (vrm.humanoid && vrm.humanoid.getNormalizedBoneNode('chest'));

    if (headNode && hipsNode) {
      const headPos = new THREE.Vector3();
      const hipsPos = new THREE.Vector3();
      headNode.getWorldPosition(headPos);
      hipsNode.getWorldPosition(hipsPos);

      const torsoHeight = Math.max(0.35, headPos.y - hipsPos.y);
      const focusY = chestNode
        ? (() => {
            const p = new THREE.Vector3();
            chestNode.getWorldPosition(p);
            return lerp(p.y, headPos.y, 0.45);
          })()
        : hipsPos.y + torsoHeight * 0.78;

      this.baseTarget.set(headPos.x, focusY, headPos.z);
      this.baseDistance = clamp(torsoHeight * 2.25, 0.95, 2.6);
      this.lookTarget.position.set(headPos.x, headPos.y, headPos.z + 2.0);
      return;
    }

    const box = new THREE.Box3().setFromObject(vrm.scene);
    const size = new THREE.Vector3();
    const center = new THREE.Vector3();
    box.getSize(size);
    box.getCenter(center);
    this.baseTarget.set(center.x, box.min.y + size.y * 0.72, center.z);
    this.baseDistance = clamp(size.y * 1.15, 1.0, 3.0);
  }

  async _loadVrmaClip(relativePath) {
    if (!this.vrm) return null;
    if (this.vrmaCache.has(relativePath)) {
      return this.vrmaCache.get(relativePath);
    }
    const encoded = relativePath
      .split('/')
      .map((s) => encodeURIComponent(s))
      .join('/');
    const url = `https://vrm.local/model/${encoded}`;
    const loader = new GLTFLoader();
    loader.register((parser) => new VRMAnimationLoaderPlugin(parser));
    const gltf = await loader.loadAsync(url);
    const vrmAnimations = gltf.userData.vrmAnimations;
    if (!vrmAnimations || !vrmAnimations.length) {
      return null;
    }
    const clip = createVRMAnimationClip(vrmAnimations[0], this.vrm);
    this.vrmaCache.set(relativePath, clip);
    return clip;
  }

  async _triggerAction(semantic) {
    if (!this.vrm || !this.mixer || !semantic) return;
    const entry =
      this.manifest && this.manifest.actions
        ? this.manifest.actions[semantic]
        : null;
    if (!entry || typeof entry.vrmaPath !== 'string') return;

    try {
      const clip = await this._loadVrmaClip(entry.vrmaPath);
      if (!clip || !this.mixer) return;
      const next = this.mixer.clipAction(clip);
      next.reset();
      next.setLoop(THREE.LoopOnce, 1);
      next.clampWhenFinished = false;
      if (this.oneShotAction && this.oneShotAction !== next) {
        this.oneShotAction.fadeOut(0.2);
      }
      if (this.idleAction) {
        this.idleAction.fadeOut(0.2);
      }
      next.fadeIn(0.2).play();
      this.oneShotAction = next;

      const onFinished = (e) => {
        if (e.action !== next) return;
        this.mixer.removeEventListener('finished', onFinished);
        if (this.oneShotAction === next) {
          this.oneShotAction = null;
        }
        if (this.idleAction) {
          this.idleAction.reset().fadeIn(0.25).play();
        }
      };
      this.mixer.addEventListener('finished', onFinished);
    } catch (_) {
      // Ignore failed one-shot animation loads.
    }
  }

  update(nextState) {
    if (!nextState || typeof nextState !== 'object') return;
    if (typeof nextState.expression === 'string') {
      this.state.expression = nextState.expression;
    }
    if (typeof nextState.intensity === 'string') {
      this.state.intensity = nextState.intensity;
    }
    if (typeof nextState.speaking === 'boolean') {
      this.state.speaking = nextState.speaking;
    }
    if (typeof nextState.speechEnergy === 'number' && Number.isFinite(nextState.speechEnergy)) {
      this.state.speechEnergy = clamp(nextState.speechEnergy, 0, 1);
    }
    if (typeof nextState.actionNonce === 'number' && nextState.actionNonce !== this.lastActionNonce) {
      this.lastActionNonce = nextState.actionNonce;
      this.state.action = typeof nextState.action === 'string' ? nextState.action : null;
      this.state.actionNonce = nextState.actionNonce;
      if (this.state.action) {
        this._triggerAction(this.state.action);
      }
    }
    if (typeof nextState.paused === 'boolean') {
      const wasPaused = this.state.paused;
      this.state.paused = nextState.paused;
      if (this.state.paused) {
        this._stopLoop();
      } else if (wasPaused && this.vrm) {
        this._startLoop();
      }
    }
  }

  setCamera(cam, immediate = false) {
    if (!cam || typeof cam !== 'object') return;
    if (typeof cam.yaw === 'number') this.targetCam.yaw = clamp(cam.yaw, -Math.PI, Math.PI);
    if (typeof cam.pitch === 'number') this.targetCam.pitch = clamp(cam.pitch, -1.05, 1.05);
    if (typeof cam.distanceScale === 'number') {
      this.targetCam.distanceScale = clamp(cam.distanceScale, 0.35, 2.8);
    }
    if (typeof cam.panX === 'number') this.targetCam.panX = clamp(cam.panX, -1.5, 1.5);
    if (typeof cam.panY === 'number') this.targetCam.panY = clamp(cam.panY, -1.5, 1.5);
    if (immediate) {
      this.currentCam = { ...this.targetCam };
      this._applyCamera(true);
    }
  }

  resetCamera() {
    this.targetCam = { yaw: 0, pitch: 0, distanceScale: 1, panX: 0, panY: 0 };
  }

  lookAt(nx, ny) {
    // nx, ny in 0..1 screen coordinates
    this.gazeTargetOffset.x = clamp((nx - 0.5) * 1.4, -0.7, 0.7);
    this.gazeTargetOffset.y = clamp((0.4 - ny) * 0.9, -0.45, 0.45);
    this.gazeOverrideTimer = 2.6;
  }

  _applyCamera(immediate) {
    const smooth = immediate ? 1 : 0.16;
    this.currentCam.yaw = lerp(this.currentCam.yaw, this.targetCam.yaw, smooth);
    this.currentCam.pitch = lerp(this.currentCam.pitch, this.targetCam.pitch, smooth);
    this.currentCam.distanceScale = lerp(
      this.currentCam.distanceScale,
      this.targetCam.distanceScale,
      smooth,
    );
    this.currentCam.panX = lerp(this.currentCam.panX, this.targetCam.panX, smooth);
    this.currentCam.panY = lerp(this.currentCam.panY, this.targetCam.panY, smooth);

    const dist = this.baseDistance * this.currentCam.distanceScale;
    const tx = this.baseTarget.x + this.currentCam.panX;
    const ty = this.baseTarget.y + this.currentCam.panY;
    const tz = this.baseTarget.z;

    const cosPitch = Math.cos(this.currentCam.pitch);
    const camX = tx + Math.sin(this.currentCam.yaw) * cosPitch * dist;
    const camY = ty + Math.sin(this.currentCam.pitch) * dist;
    const camZ = tz + Math.cos(this.currentCam.yaw) * cosPitch * dist;

    this.camera.position.set(camX, camY, camZ);
    this.camera.lookAt(tx, ty, tz);
  }

  _applyProceduralIdle(delta) {
    if (!this.vrm || !this.vrm.humanoid) return;
    // Skip procedural arm/spine pose while a VRMA clip is actively driving bones.
    if (this.idleAction || this.oneShotAction) return;

    const h = this.vrm.humanoid;
    const t = this.elapsed;
    const breath = Math.sin(t * 1.55);
    const sway = Math.sin(t * 0.62);

    const setRot = (boneName, x, y, z) => {
      const node = h.getNormalizedBoneNode(boneName);
      if (!node) return;
      node.rotation.set(x, y, z);
    };

    // Relaxed natural standing pose (replaces T-Pose).
    setRot('leftUpperArm', 0.08, 0.06, 1.18 + breath * 0.015);
    setRot('rightUpperArm', 0.08, -0.06, -1.18 - breath * 0.015);
    setRot('leftLowerArm', 0.06, 0.16, 0.14);
    setRot('rightLowerArm', 0.06, -0.16, -0.14);

    // Subtle torso breathing and gentle sway.
    setRot('spine', breath * 0.014, sway * 0.018, sway * 0.008);
    setRot('chest', breath * 0.012, 0, 0);
    setRot('neck', -breath * 0.008, sway * 0.02, -sway * 0.01);
  }

  _updateExpressions(delta) {
    const manager = this.vrm && this.vrm.expressionManager;
    if (!manager) return;

    const exprMap = (this.manifest && this.manifest.expressions) || {};
    const lipMap = (this.manifest && this.manifest.lipSync) || {};
    const blinkName =
      (this.manifest && this.manifest.blink) ||
      (manager.getExpression('blink') ? 'blink' : null);

    const intensityScale =
      this.state.intensity === 'weak'
        ? 0.45
        : this.state.intensity === 'strong'
          ? 1.0
          : 0.85;

    const activeExprName =
      this.state.expression && this.state.expression !== 'neutral'
        ? exprMap[this.state.expression] || null
        : null;

    // Auto-blink state machine.
    let blinkWeight = 0;
    const suppressBlink =
      this.state.expression === 'laughing' && this.state.intensity === 'strong';
    if (!suppressBlink && blinkName) {
      if (this.blinkProgress >= 0) {
        this.blinkProgress += delta / 0.15;
        if (this.blinkProgress >= 1) {
          this.blinkProgress = -1;
          this.blinkTimer = 2.6 + Math.random() * 3.2;
        } else {
          blinkWeight = Math.sin(this.blinkProgress * Math.PI);
        }
      } else {
        this.blinkTimer -= delta;
        if (this.blinkTimer <= 0) {
          this.blinkProgress = 0;
        }
      }
    }

    // Lip-sync vowel weights driven by speech energy.
    const energy = this.state.speaking ? clamp(this.state.speechEnergy, 0, 1) : 0;
    const aaName = lipMap.aa || (manager.getExpression('aa') ? 'aa' : manager.getExpression('a') ? 'a' : null);
    const ohName = lipMap.oh || (manager.getExpression('oh') ? 'oh' : manager.getExpression('o') ? 'o' : null);
    const ihName = lipMap.ih || (manager.getExpression('ih') ? 'ih' : manager.getExpression('i') ? 'i' : null);

    const aaTarget = energy > 0.02 ? clamp(energy * 0.9, 0, 0.95) : 0;
    const ohTarget =
      energy > 0.08 ? clamp(energy * 0.35 * (0.5 + 0.5 * Math.sin(this.elapsed * 13.0)), 0, 0.45) : 0;
    const ihTarget =
      energy > 0.08 ? clamp(energy * 0.25 * (0.5 + 0.5 * Math.cos(this.elapsed * 17.0)), 0, 0.35) : 0;

    // Collect all managed expression names to smoothly interpolate.
    const managed = new Set(Object.values(exprMap));
    if (blinkName) managed.add(blinkName);
    if (aaName) managed.add(aaName);
    if (ohName) managed.add(ohName);
    if (ihName) managed.add(ihName);

    const exprSpeed = Math.min(1, delta * 9.0);
    const lipSpeed = Math.min(1, delta * 22.0);

    for (const name of managed) {
      if (!name) continue;
      let target = 0;
      let speed = exprSpeed;
      if (name === blinkName) {
        target = blinkWeight;
        speed = 1;
      } else if (name === aaName) {
        target = aaTarget;
        speed = lipSpeed;
      } else if (name === ohName) {
        target = ohTarget;
        speed = lipSpeed;
      } else if (name === ihName) {
        target = ihTarget;
        speed = lipSpeed;
      } else if (name === activeExprName) {
        target = intensityScale;
      }
      const prev = this.expressionWeights.get(name) || 0;
      const next = lerp(prev, target, speed);
      this.expressionWeights.set(name, next);
      try {
        manager.setValue(name, next);
      } catch (_) {
        // Ignore expressions not present in this model.
      }
    }
  }

  _updateGaze(delta) {
    if (this.gazeOverrideTimer > 0) {
      this.gazeOverrideTimer -= delta;
      if (this.gazeOverrideTimer <= 0) {
        this.gazeTargetOffset.x = 0;
        this.gazeTargetOffset.y = 0;
      }
    }
    const desiredX = this.camera.position.x + this.gazeTargetOffset.x;
    const desiredY = this.baseTarget.y + 0.1 + this.gazeTargetOffset.y;
    const desiredZ = this.camera.position.z;
    const t = Math.min(1, delta * 5.0);
    this.lookTarget.position.set(
      lerp(this.lookTarget.position.x, desiredX, t),
      lerp(this.lookTarget.position.y, desiredY, t),
      lerp(this.lookTarget.position.z, desiredZ, t),
    );
  }

  _startLoop() {
    if (this.rafId !== null || this.disposed || this.state.paused) return;
    this.lastTime = performance.now();
    const tick = (now) => {
      if (this.disposed || this.state.paused) {
        this.rafId = null;
        return;
      }
      this.rafId = requestAnimationFrame(tick);
      const delta = clamp((now - this.lastTime) / 1000, 0.001, 0.1);
      this.lastTime = now;
      this.elapsed += delta;

      this._applyCamera(false);
      this._applyProceduralIdle(delta);
      if (this.mixer) {
        this.mixer.update(delta);
      }
      this._updateExpressions(delta);
      this._updateGaze(delta);
      if (this.vrm) {
        this.vrm.update(delta);
      }
      if (this.renderer) {
        this.renderer.render(this.scene, this.camera);
      }
    };
    this.rafId = requestAnimationFrame(tick);
  }

  _stopLoop() {
    if (this.rafId !== null) {
      cancelAnimationFrame(this.rafId);
      this.rafId = null;
    }
  }
}

const player = new VrmStagePlayer();
window.vrmPlayer = {
  init: (cfg) => player.init(cfg || {}),
  update: (state) => player.update(state),
  setCamera: (cam, immediate) => player.setCamera(cam, Boolean(immediate)),
  resetCamera: () => player.resetCamera(),
  lookAt: (nx, ny) => player.lookAt(nx, ny),
};

if (window.__VRM_BOOT_CONFIG__) {
  player.init(window.__VRM_BOOT_CONFIG__);
}
