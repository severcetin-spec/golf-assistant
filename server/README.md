# AI coach server

A tiny Cloudflare Worker that holds the Anthropic API key and answers the app's coach requests.
Cost: Cloudflare Workers free plan (100 000 requests a day); Claude usage is billed by Anthropic per request
(roughly a few cents per round of 18 hole tips plus a round review).

## Set up (once, about 10 minutes)
1. Create an Anthropic API key at console.anthropic.com (Settings > API keys) and add credit.
2. Create a free Cloudflare account, then on the Mac:

       npm install -g wrangler
       cd server
       wrangler login
       wrangler secret put ANTHROPIC_API_KEY     # paste the key
       wrangler secret put APP_TOKEN             # any long random text, e.g. from: uuidgen
       wrangler deploy

   `wrangler deploy` prints the address, like https://golf-coach.<your-name>.workers.dev
3. In `apple/project.yml` set `GolfCoachURL` to that address and `GolfCoachToken` to the APP_TOKEN text,
   then `xcodegen generate` and build.

With `GolfCoachURL` empty the app uses its built-in coach rules, so nothing breaks before this is done.
