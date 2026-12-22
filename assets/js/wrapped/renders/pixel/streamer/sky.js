// A night sky over the whole card, as the stars of the OBS widget (`hooks/star_field.js`): pixel stars that
// flash, open a cross for the big ones and settle to a faint dot, and shooting stars with a trail along a
// slightly curved path. The widget lights one star per vote; here they flash again and again, and nothing is
// kept between frames: a frame follows from the seconds alone.

const STARS = 700;
const SHOOTERS = 14;
// The side of a star, in units of the grid of the card
const DOT = 0.75;
const TWINKLE_S = 2.2;
const REST = 0.35;
const FLIGHT_S = 1.5;
const TRAIL = 16;

// A number from 0 to 1 that depends only on its arguments
const random = (i, k) => {
  const v = Math.sin(i * 127.1 + k * 311.7) * 43758.5453;
  return v - Math.floor(v);
};

const mix = (a, b, k) => a.map((v, i) => v + (b[i] - v) * k);

// `shooting` tells whether stars also cross the sky
export function sky(s, t, { low, high, shooting = true }) {
  const left = -s.ox;
  const px = (x, y, color, alpha) => s.back.rect(x, y, DOT, DOT, color, alpha);

  for (let i = 0; i < STARS; i++) {
    const x = left + random(i, 1) * s.cols;
    const y = random(i, 2) * s.h;
    const value = random(i, 3);
    const colour = mix(low, high, value);
    const dim = 0.55 + 0.45 * value;
    // Each star flashes at its own pace
    const period = 3 + random(i, 4) * 9;
    const since = (t + random(i, 5) * period) % period;

    let level = REST;
    if (since < TWINKLE_S) {
      const rise = Math.min(1, since / 0.12);
      const fall = Math.pow(1 - since / TWINKLE_S, 2);
      level = rise * (REST + (1 - REST) * fall);
      // A cross at the flash for big stars
      if (random(i, 6) < 0.3 && fall > 0.35) {
        for (const [dx, dy] of [[-1, 0], [1, 0], [0, -1], [0, 1]]) px(x + dx * DOT, y + dy * DOT, colour, dim * fall * 0.7);
      }
    }
    px(x, y, colour, dim * level);
  }

  if (!shooting) return;
  for (let i = 0; i < SHOOTERS; i++) {
    const period = 2.5 + random(i, 7) * 3;
    const at = t + random(i, 8) * period;
    const since = at % period;
    if (since > FLIGHT_S) continue;

    // Another path at each flight
    const flight = i * 1000 + Math.floor(at / period);
    const from = [left + random(flight, 9) * s.cols, random(flight, 10) * s.h * 0.8];
    const angle = random(flight, 11) * Math.PI * 2;
    const length = s.cols * (0.2 + random(flight, 12) * 0.2);
    const to = [from[0] + Math.cos(angle) * length, from[1] + Math.sin(angle) * length * 0.6];
    const bow = (random(flight, 13) - 0.5) * 0.5 * length;
    const bend = [(from[0] + to[0]) / 2 - Math.sin(angle) * bow, (from[1] + to[1]) / 2 + Math.cos(angle) * bow];
    const along = (k) => [0, 1].map((d) => (1 - k) * (1 - k) * from[d] + 2 * k * (1 - k) * bend[d] + k * k * to[d]);

    const k = 1 - Math.pow(1 - since / FLIGHT_S, 2);
    const step = DOT / length;
    // Pixels behind the head, fading and breaking up
    for (let n = TRAIL; n > 0; n--) {
      const f = n / TRAIL;
      if (random(flight, 20 + n) < f * 0.8 || k - n * step < 0) continue;
      const [x, y] = along(k - n * step);
      px(x, y, high, 1 - f);
    }
    const [x, y] = along(k);
    px(x, y, [255, 255, 255], 1);
  }
}
