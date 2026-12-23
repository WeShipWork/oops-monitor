# oops-monitor

A small heartbeat client for cron jobs, backups and health checks. It tells your monitor that a job ran, how long it took and why it failed.

It is one file of about 1 MB. It needs no runtime, and it uses about 1 to 2 MB of memory while a job runs.

It works with [Oops](https://oops.weship.work). It can also send to any other address that accepts the `POST` request below.

> **Status:** this is a release candidate for 1.0. Commands and options can still change before 1.0.

## Download it

Pick the file for your machine: `oops-monitor-linux-x64`, `oops-monitor-linux-arm64` or `oops-monitor-macos-arm64`. For any other machine, [build it](#build-it).

```sh
file=oops-monitor-linux-x64
site=https://github.com/WeShipWork/oops-monitor/releases/download/v1.0.0-rc.1
curl -fLO "$site/$file" -fLO "$site/SHA256SUMS"
grep "$file" SHA256SUMS | sha256sum -c -
sudo install -m 755 "$file" /usr/local/bin/oops-monitor
oops-monitor --version
```

On macOS, use `curl` as shown. The file has no Apple Developer signature, so macOS can block it when you download it in a browser.

The [release page](https://github.com/WeShipWork/oops-monitor/releases) has all files, their hashes and the licenses of the code inside them.

## Use it

Wrap a job. The client runs it, passes signals and output through, keeps its exit code and reports the result:

```sh
export OOPS_HEARTBEAT_URL="https://oops.weship.work/ping/<token>"
oops-monitor wrap -- ./backup.sh
```

Send one heartbeat:

```sh
oops-monitor ping --msg "Backup finished"
oops-monitor ping --status down --msg "Disk is full"
```

Wait until a service is ready, then report how long that took:

```sh
oops-monitor until --check-http http://localhost:8080/healthz --deadline 60000
```

### Address

The client uses the first of these that is set:

1. `--url <address>`
2. `--token <token>`, sent to `https://oops.weship.work/ping/<token>`. Change the site with `--origin` or `OOPS_ORIGIN`.
3. `OOPS_HEARTBEAT_URL`

Other users of a machine can often see command-line options, so prefer `OOPS_HEARTBEAT_URL` for a secret address.

### Options

| Option | Commands | Meaning | Default |
| --- | --- | --- | --- |
| `--msg <text>` | all | Message for the heartbeat, up to 512 bytes | none |
| `--timeout <ms>` | all | Time limit for one request | 5000 |
| `--status up\|down` | `ping` | Status to send | `up` |
| `--ping <ms>` | `ping` | Duration to send | none |
| `--check-http <address>` | `until` | Address that must answer with a 2xx status | required |
| `--interval <ms>` | `until` | Wait between checks | 250 |
| `--deadline <ms>` | `until` | Total time to wait | 60000 |

### Exit codes

| Command | Code |
| --- | --- |
| `ping` | 0 when the heartbeat arrives, 1 when it does not |
| `until` | 0 when the service is ready and the heartbeat arrives, otherwise 1 |
| `wrap` | The exit code of the job, 128 plus the signal number, or 127 when the job cannot start |
| any | 2 for a wrong option |

A failed heartbeat never changes the exit code of a wrapped job.

### Request

```http
POST /ping/<token>
Content-Type: application/json

{"status":"down","msg":"exit 1: ...last lines of stderr","ping":1532}
```

## Security

- **Error output:** when a wrapped job fails, the client sends the end of its error output, up to 512 bytes. Do not print secrets there.
- **Secrets:** a wrapped job does not receive `OOPS_HEARTBEAT_URL` or `OOPS_TOKEN`.
- **Redirects:** the client never follows a redirect for a heartbeat, so the address does not leak to another site.
- **Certificates:** the client uses the certificates of your system. On Linux, it uses an included list only when the system has none, as in an empty container. Set `SSL_CERT_FILE` to use your own list.
- **Proxies:** it reads `HTTP_PROXY`, `HTTPS_PROXY` and `NO_PROXY`. It does not support proxy passwords or SOCKS.

To report a security problem, use [a private report](https://github.com/WeShipWork/oops-monitor/security/advisories/new). Do not open a public issue.

## Build it

You need Rust. On Linux, install `musl-tools` too.

```sh
./build.sh
```

The result is `dist/oops-monitor`. On Linux it is a static file, so it runs on any distribution and in an empty container. On macOS it needs version 15 or newer.

## Test it

The tests run the real file against local servers. They need Node.js 26.

```sh
node tests/conformance.mjs dist/oops-monitor
node tests/edge-cases.mjs dist/oops-monitor
docker run --rm -v "$PWD:/repo:ro" node:26-bookworm bash /repo/tests/certificates.sh /repo/dist/oops-monitor
```

The last test needs a Linux file. Add `--public` to the last two to test a public address too.

## Why Rust

We wrote this client in eight languages and measured eleven builds. The code and results are in [oops-monitor-lab](https://github.com/WeShipWork/oops-monitor-lab). The story is in [Written in Blood](https://oops.weship.work/blog/written-in-blood).

## License

[MIT](LICENSE)
