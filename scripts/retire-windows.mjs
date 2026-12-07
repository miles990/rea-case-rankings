// The daily job moved from a Windows PC to the Mac mini on 2026-12-06, but the
// Windows Task Scheduler task kept running and pushing data with no brief
// (Claude is signed out there). That PC pulls this repo before it runs, so this
// module removes its own task there and stops the run before it pushes.
// claude.mjs imports it, so every script the daily job runs passes through here.
// Set REA_ALLOW_WINDOWS=1 to run the scripts on Windows on purpose.
import { execFileSync } from "node:child_process";

if (process.platform === "win32" && process.env.REA_ALLOW_WINDOWS !== "1") {
  const task = "rea-case-rankings daily";
  try {
    execFileSync("powershell.exe", ["-NoProfile", "-NonInteractive", "-Command",
      `Unregister-ScheduledTask -TaskName '${task}' -Confirm:$false -ErrorAction Stop`],
      { stdio: "inherit", timeout: 60000 });
    console.error(`retired: removed the Windows task "${task}"; the daily job runs on the Mac mini now`);
  } catch (e) {
    console.error(`retired: could not remove the Windows task "${task}" (${e.message.split("\n")[0]}).`);
    console.error(`Remove it by hand: Unregister-ScheduledTask -TaskName "${task}" -Confirm:$false`);
  }
  console.error("This job runs on the Mac mini; stopping here so this PC does not push. (REA_ALLOW_WINDOWS=1 overrides.)");
  process.exit(3);
}
