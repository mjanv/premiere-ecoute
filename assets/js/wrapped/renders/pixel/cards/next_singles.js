import { PALETTES } from "../kit";
import { ranked } from "./ranked";

// Next singles: the singles ranked 2 to 5, each one a small spinning record, in the colours of the single of the year.

export const duration = 10;

export const draw = (s, card, t, { labels, covers }) =>
  ranked(s, card.data.singles, t, { pal: PALETTES.mint, covers, label: labels.more_singles, records: true });
