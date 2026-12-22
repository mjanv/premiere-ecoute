// The spectrum of the album being played, drawn as the dot card demo (`priv/demos/dot-card.html`): a
// staggered grid of dots lit below a skyline, white at the crest, with beams of light above the tallest
// columns. Here the skyline is the music and the colours are those of the cover. It is drawn off screen: the hook blends it into the card, where the
// black ground does not show.

import { shader } from "./shader";

// Bands of the skyline, spread evenly over the octaves between these two frequencies
const BANDS = 64;
const LOWEST_HZ = 50;
const HIGHEST_HZ = 14000;
// The size of a dot cell, in CSS pixels
const PITCH = 7;

const FRAG = `#version 300 es
precision highp float;
out vec4 outColor;
uniform vec2 uRes;
uniform float uTime;
uniform float uUnit;
uniform float uBands[${BANDS}];
uniform vec3 uLow;
uniform vec3 uMid;
uniform vec3 uHigh;
uniform vec3 uBeam;
uniform vec3 uCrest;

float hash(vec2 p) {
  p = fract(p * vec2(123.34, 456.21));
  p += dot(p, p + 45.32);
  return fract(p.x * p.y);
}

// Skyline height (0 bottom, 1 top) at horizontal position x: the level of the band there
float skyline(float x) {
  float at = clamp(x, 0.0, 1.0) * float(${BANDS - 1});
  int i = int(floor(at));
  float level = mix(uBands[i], uBands[min(i + 1, ${BANDS - 1})], fract(at));
  return level * 0.82;
}

void main() {
  vec2 q = gl_FragCoord.xy / uUnit;
  vec2 cell = floor(q);
  float staggered = 1.0 - mod(cell.x + cell.y, 2.0);
  float dot = smoothstep(0.47, 0.3, length(fract(q) - 0.5)) * staggered;
  vec2 center = (cell + 0.5) * uUnit / uRes;
  vec2 uv = gl_FragCoord.xy / uRes;

  // Background: evaluated per column pair so beams have crisp vertical edges.
  float column = floor(q.x / 2.0);
  float hx = skyline((column * 2.0 + 1.0) * uUnit / uRes.x);
  float above = uv.y - hx;
  vec3 bg = vec3(0.0);
  if (above > 0.0) bg = uBeam * smoothstep(0.2, 0.62, hx) * exp(-above * 4.0) * (1.0 - uv.y);

  float h = skyline(center.x);
  vec3 col = bg;
  if (center.y < h) {
    float depth = (h - center.y) * uRes.y / uUnit;
    vec3 lit = mix(uLow, uMid, smoothstep(0.0, 0.36, center.y));
    lit = mix(lit, uHigh, clamp(smoothstep(0.14, 0.55, center.y) * 0.75 + exp(-depth * 0.06) * 0.6, 0.0, 1.0));
    float crest = exp(-depth * 0.5) * (0.3 + 0.7 * hash(cell));
    lit = mix(lit, uCrest, clamp(crest * 1.3, 0.0, 1.0));
    float twinkle = 0.72 + 0.28 * hash(cell + floor(uTime * 5.0) * 17.0);
    col = mix(bg, lit * twinkle, dot);
  }
  outColor = vec4(pow(max(col, 0.0), vec3(1.0 / 1.15)), 1.0);
}`;

// Colours are authored in sRGB; the shader works in roughly linear light.
const rgb = (color) => color.map((v) => Math.pow(v / 255, 1.25));

// The colours of a cover are averages, dull once faint behind the card: pushed away from grey, then
// brought up to a brightest channel that shows through.
const vivid = (color) => {
  const grey = (color[0] + color[1] + color[2]) / 3;
  const strong = color.map((v) => Math.max(0, grey + (v - grey) * 2.2));
  const peak = Math.max(...strong);
  return peak < 8 ? [190, 190, 190] : strong.map((v) => (v * 230) / peak);
};

export class Spectrum {
  // Without WebGL 2 nothing is drawn
  constructor() {
    this.shader = shader(FRAG);
    this.bands = new Float32Array(BANDS);
    this.colours = {};
  }

  // The colours of a palette of the pixel kit: from its darker colour up to its lighter one
  tint({ a, b, hot }) {
    const low = vivid(a);
    const high = vivid(b);
    this.colours = { uLow: low, uMid: low.map((v, i) => (v + high[i]) / 2), uHigh: high, uBeam: low, uCrest: hot };
  }

  // The level of each band (0 to 1) from the frequency bins of the analyser
  listen(analyser) {
    const bins = analyser.frequencyBinCount;
    if (this.data?.length !== bins) this.data = new Uint8Array(bins);
    analyser.getByteFrequencyData(this.data);

    const hz = analyser.context.sampleRate / 2 / bins;
    const bin = (band) => (LOWEST_HZ * Math.pow(HIGHEST_HZ / LOWEST_HZ, band / BANDS)) / hz;
    for (let band = 0; band < BANDS; band++) {
      const from = Math.min(bins - 1, Math.floor(bin(band)));
      const to = Math.min(bins, Math.max(from + 1, Math.floor(bin(band + 1))));
      let peak = 0;
      for (let i = from; i < to; i++) peak = Math.max(peak, this.data[i]);
      this.bands[band] = peak / 255;
    }
  }

  // A frame `width` by `height` pixels, to copy in the same task; null when there is nothing to draw
  draw(analyser, seconds, width, height) {
    if (!this.shader || !analyser) return null;

    const ratio = Math.min(window.devicePixelRatio || 1, 2);
    this.listen(analyser);
    return this.shader.frame(width, height, (gl, uniform) => {
      gl.uniform2f(uniform("uRes"), width, height);
      gl.uniform1f(uniform("uTime"), seconds);
      gl.uniform1f(uniform("uUnit"), PITCH * ratio);
      gl.uniform1fv(uniform("uBands"), this.bands);
      for (const [name, color] of Object.entries(this.colours)) gl.uniform3fv(uniform(name), rgb(color));
    });
  }
}
