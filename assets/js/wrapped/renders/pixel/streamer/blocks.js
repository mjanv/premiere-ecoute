// The solid letters of the block type demo (`priv/demos/block-type.html`): lines of condensed type as large as the
// window, pushed out of the page as blocks whose tops catch the light, printed with a worn, grainy ink.

import { shader } from "./shader";

// Pixels drawn per unit of the card: enough for clean edges, few enough for any graphics card
const DENSITY = 3;
const FONT = '800 400px "Bricolage Grotesque", Impact, sans-serif';

// For each pixel that is not on a letter, it walks down and to the right in small steps. If it meets a letter within
// the depth of the blocks, it is part of that block: of its top when the edge it met is flat, or else of its side.
const FRAG = `#version 300 es
precision highp float;
out vec4 outColor;
uniform vec2 uRes;
uniform float uDepth;
uniform vec2 uLean;
uniform sampler2D uText;
uniform vec3 uPage;
uniform vec3 uSide;
uniform vec3 uTop;
uniform vec3 uFace;

// p counts in heights of the picture, from its top left corner
float ink(vec2 p) { return texture(uText, vec2(p.x * uRes.y / uRes.x, p.y)).r; }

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

// What the last pixel shaded is: the page (0), the front of a letter (1) or a wall (2), and how deep on that wall
float part;
float deep;

vec3 shade(vec2 p) {
  part = 1.0;
  deep = 0.0;
  if (ink(p) > 0.5) return uFace;
  vec2 dir = normalize(uLean);
  const int STEPS = 24;
  float stride = uDepth / float(STEPS);
  for (int i = 1; i <= STEPS; i++) {
    if (ink(p + dir * stride * float(i)) > 0.5) {
      // Back to the edge, then how the letter changes around it
      float lo = stride * float(i - 1), hi = stride * float(i);
      for (int k = 0; k < 4; k++) {
        float mid = 0.5 * (lo + hi);
        if (ink(p + dir * mid) > 0.5) hi = mid; else lo = mid;
      }
      vec2 hit = p + dir * hi;
      float e = 0.005;
      float gx = ink(hit + vec2(e, 0.0)) - ink(hit - vec2(e, 0.0));
      float gy = ink(hit + vec2(0.0, e)) - ink(hit - vec2(0.0, e));
      part = 2.0;
      deep = hi / uDepth;
      return gy > 1.4 * abs(gx) ? uTop : uSide;
    }
  }
  part = 0.0;
  return uPage;
}

void main() {
  vec3 col = vec3(0.0);
  // Two samples to smooth the edges
  for (int i = 0; i < 2; i++) {
    vec2 at = gl_FragCoord.xy + vec2(0.25, -0.25) * (float(i) * 2.0 - 1.0);
    col += shade(vec2(at.x, uRes.y - at.y) / uRes.y);
  }
  col *= 0.5;

  // The print, in dots of the grid of the card. It belongs to the paper: it stays still while the blocks lean
  vec2 cell = floor(gl_FragCoord.xy / 2.0);
  vec2 at = gl_FragCoord.xy / uRes.y;
  float cloud = noise(at * 5.0 + 3.0) * 0.65 + noise(at * 14.0) * 0.35;
  float grain = hash(cell + 7.0);
  float screen = bayer4(cell) + 0.03;
  if (part > 1.5) {
    // The walls darken towards the page, in halftone
    col *= screen < deep * 0.5 ? 0.84 : 1.0;
    col += (grain - 0.5) * 0.05;
  } else if (part > 0.5) {
    // The ink of the letters is worn in places
    float worn = smoothstep(0.55, 0.9, cloud) * 0.2 + 0.012;
    col = grain < worn ? mix(col, uTop, 0.5) : col - grain * 0.025;
  } else {
    // Clouds of a darker ink over the page
    col = screen < smoothstep(0.45, 0.95, cloud) * 0.5 ? col * 0.91 : col;
    col += (grain - 0.5) * 0.06;
  }
  outColor = vec4(col, 1.0);
}`;

const rgb = (color) => color.map((v) => v / 255);

// The lines in white on black, each stretched to the width and to its share of the height. `box` is in units.
function print(lines, width, height, box) {
  const canvas = document.createElement("canvas");
  canvas.width = width * DENSITY;
  canvas.height = height * DENSITY;
  const ctx = canvas.getContext("2d");
  ctx.scale(DENSITY, DENSITY);
  ctx.fillRect(0, 0, width, height);
  ctx.fillStyle = "#fff";
  ctx.font = FONT;

  const total = lines.reduce((sum, { share }) => sum + share, 0);
  const room = box.h - box.gap * (lines.length - 1);
  let y = box.y;
  for (const { text, share } of lines) {
    const line = text.toUpperCase();
    const m = ctx.measureText(line);
    // The height of the capitals, so that a comma or an accent does not squash its line
    const capitals = ctx.measureText("H").actualBoundingBoxAscent;
    const h = (room * share) / total;
    ctx.save();
    ctx.translate(box.x, y);
    ctx.scale(box.w / (m.actualBoundingBoxLeft + m.actualBoundingBoxRight), h / capitals);
    ctx.fillText(line, m.actualBoundingBoxLeft, capitals);
    ctx.restore();
    y += h + box.gap;
  }
  return canvas;
}

export class Blocks {
  constructor() {
    this.shader = shader(FRAG);
  }

  // `lines` of `{ text, share }` over the whole card, their blocks `depth` deep, in parts of its height, and leaning
  // by `lean`. Returns whether it could be drawn.
  paint(s, lines, { depth, lean, page, side, top, face }) {
    const ready = document.fonts.check(FONT);
    const width = s.cols;
    const key = `${width}|${s.h}|${ready}|${lines.map(({ text }) => text).join("|")}`;
    const frame = this.shader?.frame(width * DENSITY, s.h * DENSITY, (gl, uniform) => {
      if (this.key !== key) {
        this.key = key;
        this.texture ||= gl.createTexture();
        gl.bindTexture(gl.TEXTURE_2D, this.texture);
        for (const filter of [gl.TEXTURE_MIN_FILTER, gl.TEXTURE_MAG_FILTER]) gl.texParameteri(gl.TEXTURE_2D, filter, gl.LINEAR);
        for (const wrap of [gl.TEXTURE_WRAP_S, gl.TEXTURE_WRAP_T]) gl.texParameteri(gl.TEXTURE_2D, wrap, gl.CLAMP_TO_EDGE);
        const box = { x: 20, y: 28, w: width - 30, h: s.h - 50, gap: 20 };
        gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA, gl.RGBA, gl.UNSIGNED_BYTE, print(lines, width, s.h, box));
      }
      gl.uniform2f(uniform("uRes"), width * DENSITY, s.h * DENSITY);
      gl.uniform1f(uniform("uDepth"), depth);
      gl.uniform2f(uniform("uLean"), ...lean);
      gl.uniform1i(uniform("uText"), 0);
      Object.entries({ uPage: page, uSide: side, uTop: top, uFace: face }).forEach(([name, color]) => gl.uniform3fv(uniform(name), rgb(color)));
    });
    if (frame) s.ctx.drawImage(frame, -s.ox, 0, width, s.h);
    return Boolean(frame);
  }
}
