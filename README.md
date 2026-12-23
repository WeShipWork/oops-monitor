<p align="center">
  <picture>
    <source media="(prefers-reduced-motion: reduce)" srcset="https://assets.weship.work/oops-monitor/readme/hero-still-77ca464f.jpg">
    <img src="https://assets.weship.work/oops-monitor/readme/hero-0a65c314.webp" width="100%" alt="A pixel-art workshop at night. A heartbeat runs across an old monitor while a neon sign says OOPS MONITOR, backup.sh is up. The line goes flat, the room turns red, and the sign says backup.sh: exit 1. Then the heartbeat returns.">
  </picture>
</p>

<h1 align="center">oops-monitor</h1>

<p align="center">
  <b>Your backup stopped working three weeks ago. Nobody told you.</b><br>
  Put <code>oops-monitor wrap --</code> in front of a job, and it tells you the night it breaks.
</p>

<p align="center">
  <a href="#get-it">Get it</a> ·
  <a href="#three-commands">Three commands</a> ·
  <a href="#the-night-it-breaks">The night it breaks</a> ·
  <a href="#put-it-to-work">Recipes</a> ·
  <a href="#how-big-is-a-heartbeat">How small?</a> ·
  <a href="https://oops.weship.work/blog/written-in-blood">Written in Blood</a>
</p>

<p>
<picture>
  <source media="(max-width: 600px)" srcset=".github/readme/demo-small.svg">
  <img src=".github/readme/demo.svg" width="100%" alt="On the left, a server runs oops-monitor wrap -- ./backup.sh. The job works, a green heart crosses to Oops, and the monitor says UP. The next night the disk is full. A red heart carries the error across, the monitor says DOWN with the message exit 1: backup: no space left on device, and the exit code is still 1.">
</picture>
</p>

<!-- medians for rust-ring-platform on Linux x86 from results/part-two in oops-monitor-lab, and the number of checks in tests/ -->
<picture>
  <source media="(max-width: 600px)" srcset=".github/readme/stats-small.svg">
  <img src=".github/readme/stats.svg" width="100%" alt="0.15 ms for a local ping. 0.75 MiB of memory while a job sleeps. 1.5 MB in one file, with no runtime. 66 behavior checks.">
</picture>

<p align="center"><sub>Measured on Linux x86. A local ping is the whole process: start, connect, send, exit. The <a href="https://github.com/WeShipWork/oops-monitor-lab">code and results</a> are public.</sub></p>

<img src=".github/readme/pulse-up.svg" width="100%" alt="">

## Get it

<!-- release files and version from Cargo.toml and .github/workflows/release.yml -->

```sh
file=oops-monitor-linux-x64   # or oops-monitor-linux-arm64, oops-monitor-macos-arm64
site=https://github.com/WeShipWork/oops-monitor/releases/download/v1.0.0-rc.1

curl -fLO "$site/$file" -fLO "$site/SHA256SUMS"
grep "$file" SHA256SUMS | sha256sum -c -
sudo install -m 755 "$file" /usr/local/bin/oops-monitor
```

There is nothing else to install. The Linux files run on any distribution, and even in an empty container.

> [!NOTE]
> This is a release candidate for 1.0, so commands and options can still change. On macOS, download with `curl` as shown. The file has no Apple Developer signature, so macOS can block it when it comes from a browser. It needs macOS 15 or newer on Apple silicon.

Now give it an address and a job:

```sh
export OOPS_HEARTBEAT_URL="https://oops.weship.work/ping/<token>"
oops-monitor wrap -- ./backup.sh
```

The token comes from a heartbeat monitor in [Oops](https://oops.weship.work). Oops is an invite-only beta today, and [the waitlist is open](https://oops.weship.work/waitlist). You do not need Oops, though: the client works with [any server that accepts a small `POST`](#use-your-own-server).

## Three commands

<table>
<tr>
<td width="33%"><img src=".github/readme/cmd-wrap.svg" width="100%" alt="A job fills its frame, then a heart leaves."></td>
<td width="33%"><img src=".github/readme/cmd-ping.svg" width="100%" alt="One heart crosses the line and arrives."></td>
<td width="33%"><img src=".github/readme/cmd-until.svg" width="100%" alt="Two checks get 503, the third gets 200, and a heart leaves."></td>
</tr>
<tr>
<td valign="top"><b><code>wrap</code></b> runs your job and reports how it ended.</td>
<td valign="top"><b><code>ping</code></b> sends one heartbeat now.</td>
<td valign="top"><b><code>until</code></b> waits for a service, then reports how long that took.</td>
</tr>
</table>

```sh
oops-monitor wrap  -- ./backup.sh
oops-monitor ping  --msg "Backup finished"
oops-monitor until --check-http http://localhost:8080/healthz --deadline 60000
```

<img src=".github/readme/pulse-down.svg" width="100%" alt="">

## The night it breaks

This is what Oops receives when the disk is full. The message is the exit code and the end of the job's own error output:

```json
{"status":"down","msg":"exit 1: backup: no space left on device","ping":800}
```

Your job must not notice any of this, so `wrap` stays out of its way:

- **Your exit code survives.** Scripts, cron and CI see the same code as before.
- **Your output survives.** Each line goes straight through while the job runs.
- **Your signals survive.** `Ctrl+C` and `SIGTERM` reach the job.
- **We can fail, and you will not.** If the heartbeat cannot be sent, the exit code of your job does not change.
- **Your secrets stay out.** The job never receives `OOPS_HEARTBEAT_URL` or `OOPS_TOKEN`.

<table>
<tr>
<td width="90"><img src=".github/readme/mono.png" width="68" alt="Mono, the inspector"></td>
<td><b>Mono, our inspector:</b> “The job always says it is fine. I ask for the exit code.”</td>
</tr>
</table>

If the machine itself dies, no message can leave it. That is why Oops also expects each heartbeat on time, and raises the alarm when one does not arrive.

<img src=".github/readme/pulse-back.svg" width="100%" alt="">

## Put it to work

<details>
<summary><b>cron</b></summary>

<br>

```crontab
OOPS_HEARTBEAT_URL=https://oops.weship.work/ping/<token>
15 2 * * * /usr/local/bin/oops-monitor wrap -- /opt/backup.sh
```

</details>

<details>
<summary><b>systemd timer</b></summary>

<br>

```ini
# /etc/systemd/system/backup.service
[Unit]
Description=Nightly backup

[Service]
Type=oneshot
EnvironmentFile=/etc/oops-monitor.env
ExecStart=/usr/local/bin/oops-monitor wrap -- /opt/backup.sh
```

```ini
# /etc/systemd/system/backup.timer
[Timer]
OnCalendar=02:15
Persistent=true

[Install]
WantedBy=timers.target
```

Put `OOPS_HEARTBEAT_URL=…` in `/etc/oops-monitor.env`, and let only root read that file.

</details>

<details>
<summary><b>Docker, even <code>FROM scratch</code></b></summary>

<br>

<!-- SHA-256 of oops-monitor-linux-x64 from SHA256SUMS of the current release -->

```dockerfile
FROM scratch
ADD --chmod=755 --checksum=sha256:022e2f54f71d2ba3bd240ee5401dbe9a5f61c9e7e6ebc07f820be79ba0cf1661 \
  https://github.com/WeShipWork/oops-monitor/releases/download/v1.0.0-rc.1/oops-monitor-linux-x64 /oops-monitor
ENTRYPOINT ["/oops-monitor"]
```

HTTPS works there too. When a container has no certificates, the client uses its own list.

</details>

<details>
<summary><b>GitHub Actions</b></summary>

<br>

```yaml
name: Nightly
on:
  schedule:
    - cron: "15 2 * * *"
jobs:
  backup:
    runs-on: ubuntu-latest
    env:
      OOPS_HEARTBEAT_URL: ${{ secrets.OOPS_HEARTBEAT_URL }}
    steps:
      - uses: actions/checkout@v7
      - run: |
          curl -fsSLo oops-monitor https://github.com/WeShipWork/oops-monitor/releases/download/v1.0.0-rc.1/oops-monitor-linux-x64
          chmod +x oops-monitor
          ./oops-monitor wrap -- ./backup.sh
```

</details>

<details id="use-your-own-server">
<summary><b>Your own server</b></summary>

<br>

The client sends one request. Answer it with any 2xx status.

```http
POST /ping/<token>
Content-Type: application/json

{"status":"up","ping":1601}
```

`status` is `up` or `down`. `msg` is text, up to 512 bytes. `ping` is a duration in milliseconds. The last two can be absent.

</details>

<details>
<summary><b>Every option and exit code</b></summary>

<!-- options and defaults parsed in src/main.rs -->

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

</details>

## How big is a heartbeat?

We wrote this client in eight languages and runtimes. Here are six of them. **One heart is one `oops-monitor`.**

<!-- Linux x86 file sizes from results/part-two in oops-monitor-lab -->
<picture>
  <source media="(max-width: 600px)" srcset=".github/readme/hearts-small.svg">
  <img src=".github/readme/hearts.svg" width="100%" alt="File sizes on Linux x86: Zig 0.52 MiB, Blood 1.05 MiB, Rust 1.42 MiB, which is this client, Go 4.68 MiB, Deno 80.3 MiB, Bun 104.2 MiB.">
</picture>

Yes, Zig and Blood are smaller. We still picked Rust, and we wrote down why. The story is covered in blood:

<p align="center">
  <a href="https://oops.weship.work/blog/written-in-blood">
    <picture>
      <source media="(prefers-reduced-motion: reduce)" srcset="https://assets.weship.work/oops/blog/written-in-blood-034914df.png">
      <img src="https://assets.weship.work/oops-monitor/readme/blood-004b56c2.webp" width="100%" alt="Blood bursts out of the monitor and floods the workshop. The title Written in Blood rises from it.">
    </picture>
  </a>
</p>

<p align="center"><b><a href="https://oops.weship.work/blog/written-in-blood">Read “Written in Blood” and watch the video →</a></b></p>

## Trust it

- **Certificates:** the client uses the certificates of your system. On Linux, it uses an included list only when the system has none. Set `SSL_CERT_FILE` to use your own list.
- **Redirects:** it never follows a redirect for a heartbeat, so your secret address does not leak to another site.
- **Error output:** when a job fails, the client sends the end of its error output, up to 512 bytes. Do not print secrets there.
- **Proxies:** it reads `HTTP_PROXY`, `HTTPS_PROXY` and `NO_PROXY`. It does not support proxy passwords or SOCKS.
- **Tested for real:** the checks run the finished file against real local servers, on Linux and macOS, for every change.

Found a hole? Send [a private report](https://github.com/WeShipWork/oops-monitor/security/advisories/new), not a public issue.

<details id="build-it">
<summary><b>Build it and test it yourself</b></summary>

<br>

You need Rust. On Linux, install `musl-tools` too. The tests need Node.js 26.

```sh
./build.sh
node tests/conformance.mjs dist/oops-monitor
node tests/edge-cases.mjs dist/oops-monitor
```

This one needs Docker and a Linux file:

```sh
docker run --rm -v "$PWD:/repo:ro" node:26-bookworm bash /repo/tests/certificates.sh /repo/dist/oops-monitor
```

Add `--public` to the last two to test a public address too.

</details>

<br>

<picture>
  <source media="(max-width: 600px)" srcset=".github/readme/acronym-small.svg">
  <img src=".github/readme/acronym.svg" width="100%" alt="What Oops stands for changes every three seconds. Outages occur, panic skipped. Oh, our prod stopped. One outage past sleep. Oh, our plasma spilled.">
</picture>

<p align="center"><sub>Made at night by <a href="https://oops.weship.work">WeShipWork</a>. MIT License.</sub></p>
