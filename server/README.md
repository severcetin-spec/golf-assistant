# AI coach server

A small server that holds the Anthropic API key and answers the app's coach requests, so the key is never in the app.
Claude usage is billed by Anthropic per request (roughly a few cents per round of hole tips plus a round review).
With `GolfCoachURL` empty in `apple/project.yml`, the app uses its built-in coach rules.

## Live setup (Cloudflare, 15 Dec 2026)
The coach runs at https://golf-coach.maxmarine.workers.dev (Cloudflare account "maxmarine"). The Anthropic key and the
access code (APP_TOKEN) are Cloudflare secrets; on the Mac they are also in ~/claude-work/golf-assistant-repo/server/.env (not in git).
The app gets the URL from `GolfCoachURL` in apple/project.yml; the access code is passed at build time:
`xcodebuild ... GOLF_COACH_TOKEN=<APP_TOKEN from server/.env>`. Without it the server answers 403 and the app uses its built-in tips.

## Ubuntu server (alternative)
`server.mjs` (Node 18+, no packages) listens on 127.0.0.1:8787; Caddy in front gives HTTPS with a free certificate.

    sudo apt-get install -y nodejs caddy           # Ubuntu 24.04 has Node 18; caddy may need its apt repo (caddyserver.com/docs/install)
    sudo mkdir -p /opt/golf-coach && sudo cp server.mjs /opt/golf-coach/
    sudo install -m 600 /dev/null /etc/golf-coach.env
    sudo nano /etc/golf-coach.env                  # ANTHROPIC_API_KEY=...  and  APP_TOKEN=<long random text, e.g. from uuidgen>
    sudo cp golf-coach.service /etc/systemd/system/ && sudo systemctl daemon-reload && sudo systemctl enable --now golf-coach

Caddy (`/etc/caddy/Caddyfile`), with a domain name pointing at the server and ports 80/443 open:

    coach.example.com {
        reverse_proxy 127.0.0.1:8787
    }

then `sudo systemctl reload caddy`. With nginx already running, add a server block with `proxy_pass http://127.0.0.1:8787;` and get a certificate with certbot.

Test: `curl -s https://coach.example.com -H 'X-Golf-Token: <token>' -d '{"prompt":"Say hi in 3 words","tier":"quick"}'`

Then set `GolfCoachURL` (https://coach.example.com) and `GolfCoachToken` in `apple/project.yml`, `xcodegen generate`, build.

## Alternative: Cloudflare Worker
`worker.js` + `wrangler.toml` do the same on Cloudflare's free plan: `wrangler secret put ANTHROPIC_API_KEY`, `wrangler secret put APP_TOKEN`, `wrangler deploy`.
