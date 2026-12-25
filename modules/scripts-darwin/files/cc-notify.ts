#!/usr/bin/env -S deno run --allow-run --allow-read --allow-env
// Unified Claude Code notification script

import { parseArgs } from "jsr:@std/cli/parse-args";

async function getAvailableSounds(): Promise<string[]> {
  const soundsDirs = [
    "/System/Library/Sounds",
    `${Deno.env.get("HOME")}/Library/Sounds`,
  ];

  const sounds: Set<string> = new Set();

  for (const dir of soundsDirs) {
    try {
      for await (const entry of Deno.readDir(dir)) {
        if (entry.isFile && entry.name.endsWith(".aiff")) {
          sounds.add(entry.name.replace(/\.aiff$/, ""));
        }
      }
    } catch {
      // Directory doesn't exist or not readable
    }
  }

  return [...sounds].sort();
}

function usage(availableSounds: string[]): void {
  console.log(`Usage: cc-notify TITLE [OPTIONS]

Arguments:
  TITLE                Notification title (required, first argument)

Options:
  -s, --subtitle TEXT  Notification subtitle
  -m, --message TEXT   Notification message
  -S, --sound SOUND    Notification sound (default: Hero)
  -q, --quiet          Always suppress sound
  --mute-when-active   Suppress sound only when Ghostty is active and, inside
                       herdr, the tab running this command is focused
  -a, --activate ID    App to activate on click
  -h, --help           Show this help message

Available sounds:`);

  if (availableSounds.length > 0) {
    for (const sound of availableSounds) {
      console.log(`  ${sound}`);
    }
  } else {
    console.log("  No sounds found");
  }

  Deno.exit(1);
}

async function getFrontmostApp(): Promise<string> {
  try {
    const command = new Deno.Command("osascript", {
      args: [
        "-e",
        'tell application "System Events" to get name of first application process whose frontmost is true',
      ],
      stdout: "piped",
      stderr: "piped",
    });

    const { stdout } = await command.output();
    return new TextDecoder().decode(stdout).trim();
  } catch {
    return "";
  }
}

// Ghostty being frontmost does not mean this session is visible: herdr may be
// showing another tab. Returns true when that cannot be determined.
async function isHerdrTabFocused(): Promise<boolean> {
  const tabId = Deno.env.get("HERDR_TAB_ID");
  if (!tabId) return true;

  try {
    const command = new Deno.Command("herdr", {
      args: ["tab", "get", tabId],
      stdout: "piped",
      stderr: "null",
      signal: AbortSignal.timeout(2000),
    });
    const { stdout } = await command.output();
    const response = JSON.parse(new TextDecoder().decode(stdout));
    return response.result?.tab?.focused !== false;
  } catch {
    return true;
  }
}

async function commandExists(cmd: string): Promise<boolean> {
  try {
    const command = new Deno.Command("which", {
      args: [cmd],
      stdout: "null",
      stderr: "null",
    });
    const { success } = await command.output();
    return success;
  } catch {
    return false;
  }
}

async function sendViaTerminalNotifier(
  title: string,
  subtitle: string,
  message: string,
  sound: string,
  activate: string,
): Promise<void> {
  const args = ["-title", title];

  if (subtitle) args.push("-subtitle", subtitle);
  if (message) args.push("-message", message);
  if (sound) args.push("-sound", sound);
  if (activate) args.push("-activate", activate);

  const command = new Deno.Command("terminal-notifier", {
    args,
    stdout: "inherit",
    stderr: "inherit",
  });

  await command.output();
}

async function sendViaOsascript(
  title: string,
  subtitle: string,
  message: string,
  sound: string,
): Promise<void> {
  let notificationText = title;
  if (subtitle) notificationText += ` - ${subtitle}`;
  if (message) notificationText += `: ${message}`;

  let script = `display notification "${notificationText}"`;
  if (sound) script += ` sound name "${sound}"`;

  const command = new Deno.Command("osascript", {
    args: ["-e", script],
    stdout: "inherit",
    stderr: "inherit",
  });

  await command.output();
}

async function main(): Promise<void> {
  const args = parseArgs(Deno.args, {
    string: ["subtitle", "message", "sound", "activate"],
    boolean: ["help", "quiet", "mute-when-active"],
    alias: {
      s: "subtitle",
      m: "message",
      S: "sound",
      q: "quiet",
      a: "activate",
      h: "help",
    },
  });

  const availableSounds = await getAvailableSounds();

  if (args.help) {
    usage(availableSounds);
  }

  const positional = args._ as string[];
  if (positional.length === 0) {
    console.error("Error: TITLE is required");
    usage(availableSounds);
  }

  const title = String(positional[0]);
  const subtitle = args.subtitle || "";
  const message = args.message || "";
  let sound = args.sound || "Hero";
  const quiet = args.quiet || false;
  const muteWhenActive = args["mute-when-active"] || false;
  const activate = args.activate || "";

  // Validate sound if provided
  if (sound && !availableSounds.includes(sound)) {
    console.error(`Error: Sound '${sound}' is not available.`);
    console.error("Available sounds:");
    for (const s of availableSounds) {
      console.error(`  ${s}`);
    }
    Deno.exit(1);
  }

  // Always suppress sound when quiet mode is enabled
  if (quiet) {
    sound = "";
  }

  // Suppress sound when the session is on screen and mute-when-active is enabled
  if (muteWhenActive && sound) {
    const frontmostApp = await getFrontmostApp();
    if (
      frontmostApp.toLowerCase() === "ghostty" && await isHerdrTabFocused()
    ) {
      sound = "";
    }
  }

  // Try terminal-notifier first, fallback to osascript
  if (await commandExists("terminal-notifier")) {
    await sendViaTerminalNotifier(title, subtitle, message, sound, activate);
  } else {
    await sendViaOsascript(title, subtitle, message, sound);
  }
}

main();
