// Golf Assistant AI coach server (Cloudflare Worker).
// The iPhone app POSTs {prompt, tier, lang}; this asks Claude and returns {text}.
// The Anthropic API key stays here (a Worker secret), never in the app.
// Secrets: ANTHROPIC_API_KEY, APP_TOKEN (the same value as GolfCoachToken in the app's Info.plist).

import PRIVACY from '../docs/privacy.html';   // bundled as text by wrangler; served at /privacy

const MODELS = { quick: 'claude-haiku-5-5', default: 'claude-sonnet-5-5' };

export default {
  async fetch(req, env) {
    const path = new URL(req.url).pathname.replace(/\/+$/, '');
    if (req.method === 'GET' && (path === '/privacy' || path === '/privacy.html'))
      return new Response(PRIVACY, { headers: { 'content-type': 'text/html; charset=utf-8', 'cache-control': 'public, max-age=3600' } });
    if (req.method !== 'POST') return new Response('Golf coach server', { status: 200 });
    if (env.APP_TOKEN && req.headers.get('X-Golf-Token') !== env.APP_TOKEN) return json({ error: 'forbidden' }, 403);
    let body;
    try { body = await req.json(); } catch { return json({ error: 'bad json' }, 400); }
    const prompt = String(body.prompt || '').slice(0, 12000);   // a round with every hole is about 5 000 characters
    if (!prompt) return json({ error: 'empty prompt' }, 400);
    const model = MODELS[body.tier] || MODELS.default;
    const r = await fetch('https://api.anthropic.com/v1/messages', {
      method: 'POST',
      headers: { 'content-type': 'application/json', 'x-api-key': env.ANTHROPIC_API_KEY, 'anthropic-version': '2023-06-01' },
      body: JSON.stringify({ model, max_tokens: 700, messages: [{ role: 'user', content: prompt }] }),
    });
    if (!r.ok) return json({ error: 'upstream ' + r.status }, 502);
    const out = await r.json();
    const text = (out.content || []).filter(c => c.type === 'text').map(c => c.text).join('').trim();
    return json({ text });
  },
};

function json(o, status = 200) { return new Response(JSON.stringify(o), { status, headers: { 'content-type': 'application/json' } }); }
