#!/usr/bin/env bun
// Claude Code Notification hook - Generate enhanced message with project context
// Output: JSON { title, subtitle, message, sound } (all strings)

import { execFile } from "node:child_process";
import { text } from "node:stream/consumers";
import { promisify } from "node:util";

const execFileAsync = promisify(execFile);

interface NotificationHookInput {
  session_id?: string;
  transcript_path?: string;
  cwd?: string;
  permission_mode?: string;
  hook_event_name?: string;
  message?: string;
  title?: string;
  notification_type?: string;
}

interface Output {
  title: string;
  subtitle: string;
  message: string;
  sound: string;
}

async function getRef(cwd: string): Promise<string | null> {
  try {
    await execFileAsync("git", ["rev-parse", "--git-dir"], { cwd });
    const { stdout } = await execFileAsync(
      "git",
      ["branch", "--show-current"],
      { cwd },
    ).catch(() => ({ stdout: "" }));
    const branch = stdout.trim();
    if (branch) return branch;
    return "detached";
  } catch {
    // Ignore errors
  }
  return null;
}

function getSubtitle(notificationType: string, title: string): string {
  switch (notificationType) {
    case "permission_prompt":
      return "Permission";
    case "idle_prompt":
      return "Waiting";
    case "auth_success":
      return "Auth";
    case "elicitation_dialog":
      return "Question";
    default:
      return title || "Notification";
  }
}

async function main(): Promise<void> {
  const jsonStr = await text(process.stdin);

  let input: NotificationHookInput = {};
  try {
    input = JSON.parse(jsonStr);
  } catch {
    console.error("Failed to parse input JSON");
    process.exit(1);
  }

  // input.cwd follows Claude's `cd`, so it can name a scratch directory instead
  // of the project the session was started in.
  const projectDir =
    process.env.CLAUDE_PROJECT_DIR || input.cwd || process.cwd();
  const originalMessage = input.message || "";
  const title = input.title || "";
  const notificationType = input.notification_type || "";
  const project = projectDir.split("/").pop() || "unknown";

  // Gather context
  const ref = await getRef(projectDir);

  // Build project identifier (use parentheses like Stop hook)
  let projectId = project;
  if (ref) projectId = `${project} (${ref})`;

  // Build message (avoid [] as terminal-notifier has issues with brackets)
  const message = `${projectId} - ${originalMessage}`;

  // Get appropriate subtitle
  const subtitle = getSubtitle(notificationType, title);

  const output: Output = {
    title: "Claude Code Notification",
    subtitle,
    message,
    // Differs from cc-notify's default on macOS so that waiting for input does
    // not sound like the Stop notification. Sound names are per platform.
    sound: process.platform === "darwin" ? "Ping" : "message",
  };

  console.log(JSON.stringify(output));
}

main().catch((err) => {
  console.error(err);
  process.exit(1);
});
