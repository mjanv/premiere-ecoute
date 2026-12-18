import { reveal } from "./entrances";

// Best run: the tracks of the run slide in from the left, as they were played.
// Returns the animations it starts.
export const enter = (card) => reveal(card);
