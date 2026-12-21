import { PALETTES } from "../kit";
import { ranked } from "./ranked";

// Your best album tracks: ranked 1 to 5, one per album, each one a small spinning record.

export const duration = 10;

export const draw = (s, card, t, { labels, covers }) =>
  ranked(s, card.data.tracks, t, { pal: PALETTES.ember, covers, label: labels.more_tracks, records: true, first: 1 });
