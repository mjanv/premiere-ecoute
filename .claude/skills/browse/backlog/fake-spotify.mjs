// The few routes of Spotify the backlog uses, answered from albums.json, so that no flow reaches a real account.
// node fake-spotify.mjs [port]
import fs from 'fs';
import http from 'http';

const albums = JSON.parse(fs.readFileSync(new URL('./albums.json', import.meta.url)));
const simplify = text => text.normalize('NFD').replace(/\p{M}/gu, '').toLowerCase();
const artistId = name => Buffer.from(simplify(name)).toString('hex').slice(0, 22).padEnd(22, '0');
const artist = name => ({ id: artistId(name), name, uri: `spotify:artist:${artistId(name)}`, images: [{ url: albums.find(a => a.artist === name).cover_url, height: 320, width: 320 }] });
const item = a => ({
  id: a.id, name: a.name, album_type: 'album', artists: [artist(a.artist)], release_date: a.release_date,
  total_tracks: a.total_tracks, images: [{ url: a.cover_url, height: 300, width: 300 }],
});
const full = a => ({
  ...item(a),
  tracks: { items: Array.from({ length: a.total_tracks }, (_, i) => ({ id: `${a.id.slice(0, 18)}${String(i + 1).padStart(4, '0')}`, name: `Track ${i + 1}`, track_number: i + 1, duration_ms: 200000, artists: [artist(a.artist)] })), total: a.total_tracks, next: null },
});
const matches = (text, query) => simplify(query).replace(/(artist|album):/g, '').replace(/year:\S+|"/g, '').split(/\s+/).filter(Boolean).every(word => simplify(text).includes(word));

function answer(path, params) {
  const q = params.get('q') ?? '';
  if (path === '/token') return { access_token: 'fake', token_type: 'Bearer', expires_in: 3600 };
  if (path === '/search' && params.get('type') === 'artist') {
    const names = [...new Set(albums.map(a => a.artist))].filter(name => matches(name, q));
    return { artists: { items: names.slice(0, 5).map(artist) } };
  }
  if (path === '/search') return { albums: { items: albums.filter(a => matches(`${a.artist} ${a.name}`, q)).slice(0, 10).map(item) } };
  const [, kind, id, rest] = path.split('/');
  if (kind === 'albums') return albums.filter(a => a.id === id).map(full)[0];
  if (kind === 'artists' && rest === 'albums') return { items: albums.filter(a => artistId(a.artist) === id).map(item), next: null };
}

const port = Number(process.argv[2] ?? 4779);
http.createServer((req, res) => {
  const url = new URL(req.url, 'http://localhost');
  const body = answer(url.pathname, url.searchParams);
  res.writeHead(body ? 200 : 404, { 'content-type': 'application/json' }).end(JSON.stringify(body ?? { error: 'not found' }));
}).listen(port, '127.0.0.1', () => console.log(`fake Spotify on ${port}`));
