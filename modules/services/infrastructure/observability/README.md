# Observability and the Stillframe status page (david)

Metrics, logs and alerts for david and the hosted Stillframe hosts, plus the public status page.
On in `profiles/server.nix`. Kept apart from the hosts it watches, so it still answers when they
don't. It can move to another provider, never onto the provider the hosted hosts use.

| Part | Listens | Data | Kept |
|---|---|---|---|
| Prometheus | `127.0.0.1:9090` | `/var/lib/prometheus2` | 1 year, at most 20 GB |
| Alertmanager | `127.0.0.1:9093` | `/var/lib/alertmanager` | |
| Loki | `127.0.0.1:3100`, some local users only; push on `:3110` (Caddy) | `/var/lib/loki` | 30 days |
| Grafana | `127.0.0.1:3031`; `grafana.theyoder.family` (vHost, internal only) | `/var/lib/grafana` | |
| Status page (Gatus) | `127.0.0.1:8190` behind Caddy, `status.stillfra.me` | `/var/lib/private/gatus-stillframe` | 90 days of checks |

The other hosts' side (exporters, log scrubbing) is in their own repository.

## Looking

Grafana: `https://grafana.theyoder.family` (LAN or tailnet), sign in with Pocket ID; local user `admin` is the fallback. Dashboards: Stillframe overview, Stillframe hosted, Self-hosted, Hosts, Logs.
Dashboards and data sources are files here (`dashboards/*.json`); changes made in the UI can't be
saved, so edit the JSON.

## Secrets

In `secrets/`, each optional: without it that part is off and the build warns.

| File | Holds |
|---|---|
| `observability-targets.age` | other hosts to scrape, JSON below |
| `observability-slack-env.age` | `SLACK_TOKEN=` (bot token, `xoxb-`, `chat:write`) and `SLACK_CHANNEL=` (notices); the bot must be in the channel |
| `observability-slack-alerts-env.age` | `SLACK_ALERTS_CHANNEL=` (what needs a person); the bot must be in the channel |
| `observability-grafana-admin-password.age` | first password of `admin` |
| `observability-grafana-secret-key.age` | `openssl rand -hex 32`; don't change it later |
| `observability-grafana-oidc-secret.age` | client secret from Pocket ID, the value alone |

Encrypt with `secrets/encrypt-secret.sh -n <file> -e`, `git add`, then deploy.

## Pocket ID

At `id.theyoder.family`:

1. OIDC client "Grafana", client ID `grafana`, callback URL
   `https://grafana.theyoder.family/login/generic_oauth`.
2. Group `grafana_admin` with the people who get in; they are Grafana admins. Others are refused.
   If the client is limited to certain groups, include this one.

## Adding a scrape target

A host outside this repo goes in `observability-targets.age`, so its address stays private. Each
entry names its own `job` and `host`. `job="node"` is what "host down" and the dashboards use.

```json
[
  {"targets": ["<tailnet ip>:9100"],  "labels": {"job": "node",        "host": "stillframe"}},
  {"targets": ["<tailnet ip>:20241"], "labels": {"job": "cloudflared", "host": "stillframe"}}
]
```

Application metrics (hosted Stillframe has no `/metrics` yet) are more entries, once each endpoint
is opened on that host:

```json
  {"targets": ["<tailnet ip>:<port>"], "labels": {"job": "app", "host": "stillframe"}}
```

A service on david itself is a `local "<job>" <port>` line in `prometheus.nix`.
The `job="node"` targets (IPv4 addresses, not names) are also the only ones allowed to push logs (Caddy restarts to pick up
a change). A host's own firewall must let david read its ports.

Check a new target at `http://127.0.0.1:9090/targets` on david.

## Alerts

`rules.yml`, sent by Alertmanager to Slack. Give each rule a `severity`:

| Severity | Channel | @channel |
|---|---|---|
| `critical`: needs a person | `SLACK_ALERTS_CHANNEL` | when firing |
| anything else: a notice | `SLACK_CHANNEL` | never |

Each incident is posted once, with one message when it resolves. Without the alerts secret,
everything goes to `SLACK_CHANNEL` with no mention. Units that post their own failures (Stillframe's
backups, Zitadel's backup, archive check and disk guard) are left out of `UnitFailed`.

After changing:

```bash
cd modules/services/infrastructure/observability
nix shell 'nixpkgs#prometheus^cli' -c promtool test rules rules.test.yml
```

Which units a host should be running it says itself (`expected_active_unit`), so their names are
not listed here. On david only the monitoring and ingress units raise "failed". Nothing outside david watches
david: if it is down, no alert is sent.

## Status page

Checks and component names are in `status-page.nix`. Public access is a public hostname on david's
tunnel: `status.stillfra.me` to `https://localhost:443`, with **Origin Server Name**
`status.stillfra.me` (see the tunnel 502 entry in the root `CLAUDE.md`). Go through Caddy, not port
8190, which also serves `/metrics`.

Caddy serves only what the page loads and the badges (`status-page.nix`); add a path there if a
Gatus upgrade breaks the page.

Gatus shows recent checks and at most 30 days of uptime figures. Longer history is in Prometheus
(`gatus_results_endpoint_success{job="stillframe-status"}`). To show numbers from Prometheus on the
page later, add an endpoint that queries `http://127.0.0.1:9090/api/v1/query` with a condition on
`[BODY].data.result[0].value[1]`.

## Disk

Metrics are capped at 20 GB. Loki has no cap: pushes are limited to 512 KB/s and an alert fires
over 10 GB. To cut it down, shorten `retention_period` in `loki.nix`.

## Restoring

Configuration, rules and dashboards come back with a deploy. The data folders above are **not
backed up**; losing them loses history, nothing else. To copy one, stop its service first:

```bash
sudo systemctl stop prometheus
sudo cp -a /var/lib/prometheus2 <somewhere>
sudo systemctl start prometheus
```

Restore by copying back with the service stopped, keeping ownership. A lost Grafana database is
recreated on start with the secret's admin password.
