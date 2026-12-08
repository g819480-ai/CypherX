# Linux Docker startup and pairing TLS diagnosis

**Repository:** `g819480-ai/CypherX`
**Base examined:** `main` at `763026b36c1c6721a06577b08552b5105c6d1f20`
**Date:** 2026-12-06

## Summary

No runtime change is made in this PR. The checked-in bootstrap explicitly rejects Linux, while the repository documents Heroku as its deployment target. There is not enough evidence that Linux VPS hosting is an intended, authorized target; adding Linux to the accepted-platform list would bypass that explicit restriction. Separately, the tracked repository does not contain the pairing implementation: it downloads/starts external bot code, so the exact pairing request URL and retry behavior cannot be safely corrected here. TLS probes from this sandbox saw the documented `.space` pairing hosts close before presenting a certificate, but that does not establish what happens from the affected VPS.

## Linux startup root cause and intent

Static analysis of the obfuscated `index.js` classifier shows that it correctly maps Node's `process.platform === "linux"` to the label `Linux`. A later explicit allowlist accepts `Heroku`, `Render`, `Termux`, `Panel`, `Windows`, `CypherX Platform`, and `macOS`; it does not accept `Linux` or `Linux Container (LXC)`. The resulting `Platform Linux is not allowed!` failure is therefore an allowlist policy decision, not a failure to detect Linux or a Node/Docker compatibility error.

The checked-in deployment evidence is Heroku-specific: `heroku.yml` selects the Dockerfile for its `web` process, and `app.json` declares the `heroku-24` stack. Those files do not establish general Linux VPS support. Because the restriction may be intentional, this PR does not add Linux to the allowlist or otherwise bypass it.

The unsupported-platform branch logs the rejection and exits with a nonzero status. An unlimited container restart policy can repeatedly relaunch that process, making the same explicit rejection appear as an infinite crash loop. This is the container supervisor restarting a terminated process, not an internal infinite retry. The repository has no checked-in Compose/orchestrator configuration to adjust, and no safe policy change can make this platform supported.

## Pairing TLS investigation

The checked-in `index.js` is an obfuscated bootstrapper. The tracked tree does not contain a literal `SESSION_ID` pairing flow or the pairing client; `app.json` declares the existing `SESSION_ID` variable and documents its accepted prefixes. The bootstrap downloads and launches external code (including `cypher.js`), so the exact pairing endpoint, request options, and retry behavior are outside this repository. The downloaded payload was not fetched or executed. No session value was used or logged.

The bootstrap's own updater uses Axios with a 5-second timeout and no custom TLS agent or disabled certificate verification. It references `host.cypherxbot.space` for updater routes; that should not be mistaken for proof that those are the pairing URLs. No change was made to request URLs, TLS settings, session format, or certificate validation.

Read-only probes from the sandbox on 2026-12-06 found:

- `pair.cypherxbot.space`, `pair2.cypherxbot.space`, and `pair3.cypherxbot.space` resolved to `203.161.32.252` and `104.219.250.37`.
- Strict HTTPS probes to both resolved IPs for each of those hosts failed during TLS setup with `SSL_ERROR_SYSCALL`; no certificate was presented. Thus certificate validity/chain could not be assessed for those probes.
- The updater host `host.cypherxbot.space` also closed during TLS setup from this sandbox.
- Two documented Heroku pairing hosts completed TLS verification but returned HTTP 404 at `/`; a third probe timed out. A 404 at the root path does not establish whether an application-specific pairing route works.

These observations are vantage-point-specific. They cannot distinguish an origin/listener problem, a network middlebox, filtering or routing differences, or behavior specific to the affected VPS. Because the pairing implementation and actual failing URL are unavailable, changing TLS policy or retry behavior here would be speculative. Certificate verification must remain enabled; do not use `NODE_TLS_REJECT_UNAUTHORIZED=0`.

For an independent check, run from the affected VPS against the exact pairing URL used by the deployed payload, without including session data in shared logs:

```sh
curl -v --connect-timeout 5 --max-time 10 'https://<pairing-host>/<known-non-sensitive-route>' -o /dev/null
openssl s_client -connect '<pairing-host>:443' -servername '<pairing-host>' -verify_return_error </dev/null
```

If the connection closes before a certificate is sent, investigate the VPS network path and TLS listener/proxy with the pairing-service operator. If the handshake succeeds from the VPS, inspect runtime-only proxy variables, the Node runtime's network path, and the exact downloaded client version—without disabling verification or changing `SESSION_ID` format.

## Files changed

- `docs/linux-vps-startup-and-pairing-tls-diagnosis.md` — this diagnosis and the remaining validation steps.

No runtime code, dependencies, credentials, pairing/session format, commands, plugins, website, manager, worker, or production deployment was changed.

## Checks and limitations

- `node --check index.js` — passed using Linux Node.js `v22.23.4` (meets the declared Node `>=20` engine requirement).
- Docker/Podman runtime build or container startup — not run; Docker tooling/daemon is unavailable in this sandbox. The requested Linux Docker runtime acceptance test therefore remains outstanding.
- The package test command is a placeholder that exits with an error; there is no meaningful automated test suite in the repository.
- The bot was not started: startup can download and execute remote code and may contact external services. No production deployment or restart was performed.
- TLS results above are sandbox observations only, not measurements from the user's VPS.

## Remaining decisions and issues

1. The repository owner must confirm that Linux VPS hosting is an intended, authorized platform before any allowlist change is considered. If confirmed, make that policy change explicitly and test the supported Linux runtime; do not infer support merely from the presence of a Dockerfile.
2. To fix pairing connectivity, identify and review the exact pairing client source/version and request URL, then capture a redacted TLS trace from the affected VPS and the server-side TLS logs. The externally downloaded implementation is not available in this repository.
3. Run the Docker build/startup test on a Linux Docker runner after support intent is confirmed. Until then, treat Linux as explicitly unsupported by the checked-in gate.
4. Configure the deployment supervisor to avoid unlimited restarts for permanent startup failures. Any such operational change belongs in the actual deployment configuration, which is not checked in here.
