// Says which conversation this pi has open, so the desktop's session restore can open
// the same one again: two in one folder can't be told apart from outside. Only its ID is
// written, to the runtime folder, by the number of the process. Nothing leaves the PC.
// After asmyshlyaev177/omarchy-last-session (MIT, Copyright (c) 2026 Aleksandr Smyshliaev).

import { mkdirSync, rmSync, writeFileSync } from "node:fs";
import { join } from "node:path";
import type { ExtensionAPI } from "@earendil-works/pi-coding-agent";

export default function (pi: ExtensionAPI) {
  const runtime = process.env.XDG_RUNTIME_DIR;
  if (!runtime) return;
  const folder = join(runtime, "anarchy-agent-chats");
  const file = join(folder, String(process.pid));

  // Also when another conversation is opened in the same window.
  pi.on("session_start", async (_event, ctx) => {
    try {
      const id = ctx.sessionManager.getSessionId();
      if (!id) return;
      mkdirSync(folder, { recursive: true, mode: 0o700 });
      writeFileSync(file, id, { mode: 0o600 });
    } catch {
      // Without it the conversation is looked for by when it was written to.
    }
  });

  pi.on("session_shutdown", async (event) => {
    if (event.reason === "quit") rmSync(file, { force: true });
  });
}
