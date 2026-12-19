#!/usr/bin/env -S deno run --allow-run --allow-net

// Opens the ms-s1-max Plasma desktop in a window on this machine.
// The RDP server runs only for the duration of the connection, bound
// to loopback on the remote side and reached through an SSH tunnel.

const HOST = "ms-s1-max";
const PORT = 13389;
const USER = "rdp";
const FALLBACK_SIZE = { width: 1280, height: 800 };

interface Size {
  width: number;
  height: number;
}

async function run(
  cmd: string,
  args: string[],
  stdin?: string,
): Promise<{ success: boolean; stdout: string; stderr: string }> {
  const child = new Deno.Command(cmd, {
    args,
    stdin: stdin === undefined ? "null" : "piped",
    stdout: "piped",
    stderr: "piped",
  }).spawn();
  if (stdin !== undefined) {
    const writer = child.stdin.getWriter();
    await writer.write(new TextEncoder().encode(stdin));
    await writer.close();
  }
  const out = await child.output();
  const dec = new TextDecoder();
  return {
    success: out.success,
    stdout: dec.decode(out.stdout),
    stderr: dec.decode(out.stderr),
  };
}

// Size of a tiled window on the focused monitor: logical resolution
// minus reserved layer space, outer gaps, and borders.
async function tiledSize(): Promise<Size> {
  try {
    const monitors = JSON.parse(
      (await run("hyprctl", ["monitors", "-j"])).stdout,
    );
    const m = monitors.find((x: { focused: boolean }) => x.focused) ??
      monitors[0];
    const gaps = (await run("hyprctl", ["getoption", "general:gaps_out"]))
      .stdout.match(/css gap data: ([\d ]+)/)?.[1].trim().split(/\s+/)
      .map(Number) ?? [0, 0, 0, 0];
    const border = Number(
      (await run("hyprctl", ["getoption", "general:border_size"])).stdout
        .match(/int: (\d+)/)?.[1] ?? 0,
    );
    const [left, top, right, bottom] = m.reserved;
    const [gapTop, gapRight, gapBottom, gapLeft] = gaps;
    const size = {
      width: Math.floor(m.width / m.scale) - left - right - gapLeft -
        gapRight - border * 2,
      height: Math.floor(m.height / m.scale) - top - bottom - gapTop -
        gapBottom - border * 2,
    };
    return size.width > 0 && size.height > 0 ? size : FALLBACK_SIZE;
  } catch {
    return FALLBACK_SIZE;
  }
}

function randomPassword(): string {
  const bytes = crypto.getRandomValues(new Uint8Array(24));
  return Array.from(bytes, (b) => b.toString(16).padStart(2, "0")).join("");
}

async function portOpen(port: number): Promise<boolean> {
  try {
    const conn = await Deno.connect({ hostname: "127.0.0.1", port });
    conn.close();
    return true;
  } catch {
    return false;
  }
}

// Starts krdpserver on the remote host and prints its PID. The
// password travels inside the script on stdin, not in ssh arguments.
function remoteStartScript(size: Size, password: string): string {
  return `
set -eu
port=${PORT}
if ss -ltn "sport = :$port" | grep -q LISTEN; then
  # A server left behind by a connection that never cleaned up
  # (killed client, lost network) is replaced; anything else
  # holding the port is left alone.
  old=$(ss -ltnp "sport = :$port" | sed -n 's/.*pid=\\([0-9]*\\).*/\\1/p' | head -1)
  if [ -n "$old" ] && tr '\\0' ' ' < "/proc/$old/cmdline" 2>/dev/null | grep -q krdpserver; then
    kill "$old" 2>/dev/null || true
    for _ in $(seq 1 25); do
      ss -ltn "sport = :$port" | grep -q LISTEN || break
      sleep 0.2
    done
  fi
  if ss -ltn "sport = :$port" | grep -q LISTEN; then
    echo "port $port is already in use on $(hostname)" >&2
    exit 1
  fi
fi
socket=$(pgrep -u "$(id -u)" -a -f "kwin_wayland --" | sed -n 's/.*--socket \\([^ ]*\\).*/\\1/p' | head -1)
if [ -z "$socket" ]; then
  echo "no Plasma Wayland session on $(hostname)" >&2
  exit 1
fi
dir="$HOME/.local/share/krdp"
mkdir -p "$dir"
if [ ! -f "$dir/cert.pem" ] || [ ! -f "$dir/key.pem" ]; then
  (umask 077 && openssl req -x509 -newkey rsa:2048 -nodes -days 3650 \\
    -subj "/CN=${HOST}" -keyout "$dir/key.pem" -out "$dir/cert.pem" 2>/dev/null)
fi
runtime="/run/user/$(id -u)"
setsid nohup env WAYLAND_DISPLAY="$socket" XDG_RUNTIME_DIR="$runtime" \\
  DBUS_SESSION_BUS_ADDRESS="unix:path=$runtime/bus" \\
  krdpserver --plasma --address 127.0.0.1 --port "$port" \\
  --mode RemoteAccess \\
  --virtual-monitor ${size.width}x${size.height}@1 \\
  --certificate "$dir/cert.pem" --certificate-key "$dir/key.pem" \\
  -u ${USER} -p '${password}' >"$dir/server.log" 2>&1 </dev/null &
pid=$!
for _ in $(seq 1 50); do
  if ss -ltn "sport = :$port" | grep -q LISTEN; then
    echo "$pid"
    exit 0
  fi
  kill -0 "$pid" 2>/dev/null || break
  sleep 0.2
done
echo "krdpserver did not start:" >&2
tail -20 "$dir/server.log" >&2
kill "$pid" 2>/dev/null || true
exit 1
`;
}

async function stopRemote(pid: string): Promise<void> {
  // Only stop the process started above, and only while it is still
  // krdpserver.
  const script = `
pid=${pid}
if tr '\\0' ' ' < "/proc/$pid/cmdline" 2>/dev/null | grep -q krdpserver; then
  kill "$pid" 2>/dev/null || true
fi
`;
  await run("ssh", ["-o", "BatchMode=yes", HOST, "bash -s"], script);
}

async function main(): Promise<number> {
  if (await portOpen(PORT)) {
    console.error(
      `local port ${PORT} is already in use; a connection may already be open`,
    );
    return 1;
  }

  const size = await tiledSize();
  const password = randomPassword();

  const started = await run(
    "ssh",
    ["-o", "BatchMode=yes", HOST, "bash -s"],
    remoteStartScript(size, password),
  );
  if (!started.success) {
    console.error(started.stderr.trim() || "failed to start krdpserver");
    return 1;
  }
  const remotePid = started.stdout.trim();

  let tunnel: Deno.ChildProcess | undefined;
  let client: Deno.ChildProcess | undefined;
  let aborted = false;
  const onSignal = () => {
    aborted = true;
    try {
      client?.kill("SIGTERM");
    } catch { /* already gone */ }
  };
  Deno.addSignalListener("SIGINT", onSignal);
  Deno.addSignalListener("SIGTERM", onSignal);

  try {
    tunnel = new Deno.Command("ssh", {
      args: [
        "-N",
        "-o",
        "BatchMode=yes",
        "-o",
        "ExitOnForwardFailure=yes",
        "-L",
        `${PORT}:127.0.0.1:${PORT}`,
        HOST,
      ],
      stdin: "null",
      stdout: "null",
      stderr: "inherit",
    }).spawn();

    let tunnelDied = false;
    tunnel.status.then(() => tunnelDied = true);
    for (
      let i = 0;
      i < 50 && !aborted && !tunnelDied && !(await portOpen(PORT));
      i++
    ) {
      await new Promise((r) => setTimeout(r, 200));
    }
    if (aborted) return 130;
    if (!(await portOpen(PORT))) {
      console.error("SSH tunnel did not come up");
      return 1;
    }

    client = new Deno.Command("xfreerdp", {
      args: [
        `/v:127.0.0.1:${PORT}`,
        `/u:${USER}`,
        `/p:${password}`,
        "/cert:ignore",
        `/size:${size.width}x${size.height}`,
        "/dynamic-resolution",
        "+clipboard",
      ],
      stdin: "null",
      stdout: "null",
      stderr: "piped",
    }).spawn();
    const errors = new Response(client.stderr).text();
    const status = await client.status;
    if (!status.success && !aborted) {
      const tail = (await errors).trim().split("\n").slice(-10).join("\n");
      if (tail) console.error(tail);
    }
    return status.success ? 0 : status.code;
  } finally {
    Deno.removeSignalListener("SIGINT", onSignal);
    Deno.removeSignalListener("SIGTERM", onSignal);
    try {
      tunnel?.kill("SIGTERM");
    } catch { /* already gone */ }
    try {
      await stopRemote(remotePid);
    } catch {
      // A server left behind here is replaced on the next run.
    }
  }
}

Deno.exit(await main());
