// Tells the server which card came up, for the usage page of the admins. The page names the play itself, so that a
// connection lost and found again does not make two plays of one.
export function seen(hook, index) {
  if (!window.crypto?.randomUUID) return;
  hook.play ||= crypto.randomUUID();
  // Not heard, a card is only missing from the statistics
  hook.pushEvent("card", { play: hook.play, index })?.catch?.(() => {});
}
