// Golf Assistant AI coach server for a Linux (Ubuntu) machine. Node 18 or newer, no packages needed.
// The iPhone app POSTs {prompt, tier, lang}; this asks Claude and returns {text}.
// Settings come from the environment (see golf-coach.service and /etc/golf-coach.env):
//   ANTHROPIC_API_KEY  the Anthropic key (kept only on the server)
//   APP_TOKEN          same text as GolfCoachToken in the app's Info.plist
//   PORT               default 8787 (listens on 127.0.0.1; Caddy or nginx in front adds HTTPS)
import http from 'node:http';

const MODELS = { quick: 'claude-haiku-5-5', default: 'claude-sonnet-5-5' };
const PORT = +(process.env.PORT || 8787);
const hits = new Map();   // simple limit: 60 requests per hour per address

function send(res, status, obj) { res.writeHead(status, { 'content-type': 'application/json' }); res.end(JSON.stringify(obj)); }

http.createServer(async (req, res) => {
  if (req.method !== 'POST') return send(res, 200, { ok: true, service: 'golf-coach' });
  if (process.env.APP_TOKEN && req.headers['x-golf-token'] !== process.env.APP_TOKEN) return send(res, 403, { error: 'forbidden' });
  const ip = req.headers['x-forwarded-for']?.split(',')[0].trim() || req.socket.remoteAddress, now = Date.now();
  const h = (hits.get(ip) || []).filter(t => now - t < 3600e3); h.push(now); hits.set(ip, h);
  if (h.length > 60) return send(res, 429, { error: 'too many requests' });
  let raw = ''; for await (const c of req) { raw += c; if (raw.length > 50000) return send(res, 413, { error: 'too large' }); }
  let body; try { body = JSON.parse(raw); } catch { return send(res, 400, { error: 'bad json' }); }
  const prompt = String(body.prompt || '').slice(0, 12000);
  if (!prompt) return send(res, 400, { error: 'empty prompt' });
  try {
    const r = await fetch('https://api.anthropic.com/v1/messages', {
      method: 'POST',
      headers: { 'content-type': 'application/json', 'x-api-key': process.env.ANTHROPIC_API_KEY, 'anthropic-version': '2023-06-01' },
      body: JSON.stringify({ model: MODELS[body.tier] || MODELS.default, max_tokens: 700, messages: [{ role: 'user', content: prompt }] }),
      signal: AbortSignal.timeout(35000),
    });
    if (!r.ok) { console.error('anthropic', r.status, (await r.text()).slice(0, 300)); return send(res, 502, { error: 'upstream ' + r.status }); }
    const out = await r.json();
    send(res, 200, { text: (out.content || []).filter(c => c.type === 'text').map(c => c.text).join('').trim() });
  } catch (e) { console.error(e); send(res, 502, { error: 'upstream' }); }
}).listen(PORT, '127.0.0.1', () => console.log('golf-coach on 127.0.0.1:' + PORT));
