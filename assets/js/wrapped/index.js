import { WrappedPlayer } from "./renders/classic";
import { WrappedPlayerPixel } from "./renders/pixel";
import { WrappedStreamer } from "./renders/pixel/streamer";

// The renders of a Wrapped: one LiveView hook per render, each in its own folder under ./renders.
// A hook name here must match the `hook` of a render in PremiereEcouteWeb.Wrapped.Renders.
export const WrappedRenders = {
  WrappedPlayer,
  WrappedPlayerPixel,
  // Not a render: the wall of posters of a streamer's year, drawn with the pixel kit
  WrappedStreamer,
};
