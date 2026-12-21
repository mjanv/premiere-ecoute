import { fitCanvas, onResize, rgb } from "./overlay_canvas";

// Soft veils of lavender and pink light folding slowly over dark plum, with a fine printed grain.
// From the light-veils demo (priv/demos/light-veils.html), in the colours of --gradient-primary: the dark
// runs from violet on the left to pink on the right, like the gradient. Mount on a <canvas> that
// fills its parent; the veils lean a little towards the pointer. Paused while off screen.

const PALETTE = { dark: "#4a22b0", darkEnd: "#93184f", haze: "#8b4fff", glow: "#db2777", hot: "#ffe0f0" };
// Where the veils start: a moment where they already cross the frame
const START_S = 8;

const VERT = `#version 300 es
in vec2 position;
void main() { gl_Position = vec4(position, 0.0, 1.0); }`;

// A smooth, slowly bending field cut into repeating bands; each band is brightest at its leading edge
// and trails off behind it. Read three times at shifted positions, one per colour channel, for fringes.
const FRAG = `#version 300 es
precision highp float;
out vec4 outColor;
uniform vec2 uRes;
uniform float uTime;
uniform vec2 uPointer;
uniform vec3 uDark;
uniform vec3 uDarkEnd;
uniform vec3 uHaze;
uniform vec3 uGlow;
uniform vec3 uHot;

float hash(vec2 p) {
  p = fract(p * vec2(123.34, 456.21));
  p += dot(p, p + 45.32);
  return fract(p.x * p.y);
}
float noise(vec2 p) {
  vec2 i = floor(p), f = fract(p);
  f = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
  return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}
float soft(vec2 p) { return noise(p) * 0.68 + noise(p * 1.93 + 5.1) * 0.32; }

float sheet(float f, float bands, float shift) {
  float a = fract(f * bands + shift);
  return exp(-a * 8.5) * smoothstep(0.0, 0.14, a) * 1.55 + exp(-(1.0 - a) * 30.0) * 0.12;
}

float veils(vec2 p, float t) {
  vec2 q = p + uPointer * 0.25;
  q += 0.75 * (vec2(soft(p * 0.55 + vec2(t * 0.05, 0.0)), soft(p * 0.55 + vec2(4.0, -t * 0.04))) - 0.5);
  q += 0.32 * (vec2(soft(q * 1.2 + vec2(9.0, t * 0.035)), soft(q * 1.2 + vec2(2.0 - t * 0.03, 6.0))) - 0.5);
  float f = soft(q * 0.62 + vec2(t * 0.02, 1.0));
  float g = soft(q * 0.5 + vec2(13.0, -t * 0.025));
  float light = sheet(f, 2.6, t * 0.03) * 0.95 + sheet(g, 1.9, 0.4 - t * 0.02) * 0.6;
  return light * smoothstep(0.3, 0.8, soft(p * 0.45 + vec2(-t * 0.03, 20.0)) + 0.14);
}

vec3 tone(float v) {
  vec3 dark = mix(uDark, uDarkEnd, gl_FragCoord.x / uRes.x);
  vec3 c = mix(dark, uHaze, smoothstep(0.04, 0.5, v) * 0.85);
  c = mix(c, uGlow, smoothstep(0.25, 0.8, v));
  return mix(c, uHot, smoothstep(0.7, 1.15, v));
}

void main() {
  // In a wide strip, the veils keep the size they have on a screen: the strip shows a slice of them
  float scale = max(min(uRes.x, uRes.y), uRes.x / 5.0);
  vec2 p = (gl_FragCoord.xy - 0.5 * uRes) / scale * 1.5;
  float t = uTime;
  vec2 fringe = vec2(0.016, 0.009);
  float r = veils(p - fringe, t), g = veils(p, t), b = veils(p + fringe, t);
  vec3 col = vec3(tone(r).r, tone(g).g, tone(b).b);

  vec2 cell = gl_FragCoord.xy / max(2.0, scale / 300.0);
  float screen = 0.5 + 0.5 * sin(cell.x * 3.14159) * sin(cell.y * 3.14159);
  col *= 0.95 + 0.1 * screen;
  col += (hash(gl_FragCoord.xy + t) - 0.5) * 0.035;
  outColor = vec4(col, 1.0);
}`;

function compile(gl, type, source) {
  const shader = gl.createShader(type);
  gl.shaderSource(shader, source);
  gl.compileShader(shader);
  if (!gl.getShaderParameter(shader, gl.COMPILE_STATUS)) throw new Error(gl.getShaderInfoLog(shader));
  return shader;
}

function program(gl) {
  const prog = gl.createProgram();
  gl.attachShader(prog, compile(gl, gl.VERTEX_SHADER, VERT));
  gl.attachShader(prog, compile(gl, gl.FRAGMENT_SHADER, FRAG));
  gl.linkProgram(prog);
  if (!gl.getProgramParameter(prog, gl.LINK_STATUS)) throw new Error(gl.getProgramInfoLog(prog));
  gl.useProgram(prog);
  gl.bindBuffer(gl.ARRAY_BUFFER, gl.createBuffer());
  gl.bufferData(gl.ARRAY_BUFFER, new Float32Array([-1, -1, 1, -1, -1, 1, 1, 1]), gl.STATIC_DRAW);
  const position = gl.getAttribLocation(prog, "position");
  gl.enableVertexAttribArray(position);
  gl.vertexAttribPointer(position, 2, gl.FLOAT, false, 0, 0);
  const u = {};
  for (const name of ["uRes", "uTime", "uPointer", "uDark", "uDarkEnd", "uHaze", "uGlow", "uHot"]) u[name] = gl.getUniformLocation(prog, name);
  for (const [name, colour] of [["uDark", PALETTE.dark], ["uDarkEnd", PALETTE.darkEnd], ["uHaze", PALETTE.haze], ["uGlow", PALETTE.glow], ["uHot", PALETTE.hot]])
    gl.uniform3fv(u[name], rgb(colour).map((v) => v / 255));
  return u;
}

// Without WebGL 2: the gradient, still
function flat(canvas) {
  const ctx = canvas.getContext("2d");
  const g = ctx.createLinearGradient(0, 0, canvas.width, 0);
  g.addColorStop(0, PALETTE.haze);
  g.addColorStop(1, PALETTE.glow);
  ctx.fillStyle = g;
  ctx.fillRect(0, 0, canvas.width, canvas.height);
}

export const LightVeils = {
  mounted() {
    const canvas = this.el;
    const gl = canvas.getContext("webgl2", { antialias: false, alpha: false });
    let u = null;
    try {
      if (gl) u = program(gl);
    } catch (error) {
      console.error(error);
    }
    if (!u) {
      this.observer = onResize(canvas, () => flat(canvas));
      return;
    }

    const reduced = matchMedia("(prefers-reduced-motion: reduce)").matches;
    const pointer = [0, 0];
    const target = [0, 0];
    let clock = START_S;
    let last = 0;

    // The veils follow the pointer over the parent, slowly
    this.onPointer = (event) => {
      const box = canvas.getBoundingClientRect();
      target[0] = ((event.clientX - box.left) / box.width - 0.5) * 2;
      target[1] = (0.5 - (event.clientY - box.top) / box.height) * 2;
    };
    this.onLeave = () => (target[0] = target[1] = 0);
    this.parent = canvas.parentElement;
    this.parent.addEventListener("pointermove", this.onPointer);
    this.parent.addEventListener("pointerleave", this.onLeave);

    const frame = (now) => {
      this.raf = null;
      if (this.gone) return;
      const dt = Math.min(0.05, (now - last) / 1000 || 0);
      last = now;
      if (!gl.isContextLost()) {
        if (!reduced) clock += dt;
        for (const i of [0, 1]) pointer[i] += (target[i] - pointer[i]) * Math.min(1, dt * 1.5);
        if (fitCanvas(canvas).changed) gl.viewport(0, 0, canvas.width, canvas.height);
        gl.uniform2f(u.uRes, canvas.width, canvas.height);
        gl.uniform1f(u.uTime, clock);
        gl.uniform2f(u.uPointer, pointer[0], pointer[1]);
        gl.drawArrays(gl.TRIANGLE_STRIP, 0, 4);
      }
      if (!reduced && this.visible) this.raf = requestAnimationFrame(frame);
    };

    // Draws only while on screen; with reduced motion, one still frame
    this.visible = true;
    this.intersection = new IntersectionObserver(([entry]) => {
      this.visible = entry.isIntersecting;
      if (this.visible && !this.raf) {
        last = performance.now();
        this.raf = requestAnimationFrame(frame);
      }
    });
    this.intersection.observe(canvas);
    this.raf = requestAnimationFrame(frame);
  },

  destroyed() {
    this.gone = true;
    if (this.raf) cancelAnimationFrame(this.raf);
    this.observer?.disconnect();
    this.intersection?.disconnect();
    this.parent?.removeEventListener("pointermove", this.onPointer);
    this.parent?.removeEventListener("pointerleave", this.onLeave);
  },
};
