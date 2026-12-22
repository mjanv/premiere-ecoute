// The flowing ribbons of the dither cards demo (`priv/demos/dither-cards.html`): a smooth warped noise
// turned into square dots by ordered dithering, which gives print-like halftone edges.

import { shader } from "./shader";

// The size of a dot cell, in units of the grid of the card
const CELL = 2;
// Where the flow starts: the demo opens on this moment
const FROM_S = 12;

const FRAG = `#version 300 es
precision highp float;
out vec4 outColor;
uniform vec2 uRes;
uniform float uTime;
uniform float uCells;
uniform vec3 uPaper;
uniform vec3 uInk;
uniform vec3 uAlt;

float hash(vec2 p) {
  p = fract(p * vec2(123.34, 456.21));
  p += dot(p, p + 45.32);
  return fract(p.x * p.y);
}
float noise(vec2 p) {
  vec2 i = floor(p), f = fract(p);
  f = f * f * (3.0 - 2.0 * f);
  return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

float bayer2(vec2 a) { a = floor(a); return fract(a.x / 2.0 + a.y * a.y * 0.75); }
float bayer4(vec2 a) { return bayer2(0.5 * a) * 0.25 + bayer2(a); }
float bayer8(vec2 a) { return bayer4(0.5 * a) * 0.25 + bayer2(a); }

// Smooth, large-scale noise: only two octaves, so ribbons stay clean.
float soft(vec2 p) { return noise(p) * 0.7 + noise(p * 2.1 + 4.3) * 0.3; }

float liquid(vec2 uv, float t) {
  vec2 p = uv * 1.05 + vec2(0.0, t * 0.02);
  vec2 w = vec2(soft(p + t * 0.06), soft(p + 5.2 - t * 0.05));
  vec2 w2 = vec2(soft(p + 2.6 * w + 1.7 + t * 0.04), soft(p + 2.6 * w + 9.2));
  float n = soft(p + 2.4 * w2);
  // Ribbons run along the lines where the warped noise crosses its middle
  // value; a wide soft falloff around them becomes the halftone halo.
  float ridge = clamp(1.0 - abs(n - 0.5) * 7.0, 0.0, 1.0);
  float second = clamp(1.0 - abs(n - 0.36) * 14.0, 0.0, 1.0);
  float body = pow(ridge, 2.5) * 1.3 + pow(second, 4.0) * 0.9;
  float halo = pow(clamp(1.0 - abs(n - 0.5) * 3.0, 0.0, 1.0), 1.5) * 0.4 + soft(p * 1.6 + 3.0) * 0.1;
  return clamp(body + halo, 0.0, 1.0);
}

void main() {
  float unit = uRes.x / uCells;
  vec2 q = gl_FragCoord.xy / unit;
  vec2 cell = floor(q);
  vec2 center = (cell + 0.5) * unit / uRes;
  // The same scale of ribbons on a wide panel as on a tall one
  float v = liquid(center * vec2(uRes.x, uRes.y) / max(uRes.x, uRes.y) * 1.4, uTime);

  float on = step(bayer8(cell) * 0.94 + 0.03, v);
  // Sparse areas keep small separate squares; dense areas close up.
  float size = mix(0.62, 1.02, smoothstep(0.45, 0.8, v));
  vec2 f = abs(fract(q) - 0.5);
  float square = step(max(f.x, f.y), size * 0.5);
  vec3 ink = mix(uInk, uAlt, step(0.86, hash(cell + 2.0)) * (1.0 - smoothstep(0.4, 0.75, v)));
  outColor = vec4(mix(uPaper, ink, on * square), 1.0);
}`;

const rgb = (color) => color.map((v) => v / 255);

export class Ribbons {
  constructor() {
    this.shader = shader(FRAG);
  }

  // Ribbons of `ink`, flecked with `alt`, on `paper`, over an area of the card, under its pixels and type
  paint(s, x, y, w, h, seconds, { paper, ink, alt }) {
    const frame = this.shader?.frame(Math.round(w * s.unit), Math.round(h * s.unit), (gl, uniform) => {
      gl.uniform2f(uniform("uRes"), w * s.unit, h * s.unit);
      gl.uniform1f(uniform("uTime"), FROM_S + seconds);
      gl.uniform1f(uniform("uCells"), w / CELL);
      gl.uniform3fv(uniform("uPaper"), rgb(paper));
      gl.uniform3fv(uniform("uInk"), rgb(ink));
      gl.uniform3fv(uniform("uAlt"), rgb(alt));
    });
    if (frame) s.ctx.drawImage(frame, x, y, w, h);
  }
}
