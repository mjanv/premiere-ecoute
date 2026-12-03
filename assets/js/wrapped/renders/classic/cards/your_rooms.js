import { reveal, count } from "./entrances";

// Your rooms: the avatar of the streamer lands, then the share of their sessions rolls up.
// Returns the animations it starts.
export const enter = (card) => [...reveal(card), ...count(card)];
