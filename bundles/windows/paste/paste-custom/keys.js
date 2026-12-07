// Keeps keys.json current across Herdr updates. Herdr gives an upgrade's new default
// shortcuts only to an untouched keys.json, and installing this mod edits it. So once per
// Herdr version this fetches Herdr's default and rebuilds the file from it (rebase.js).
// The default is fetched by moving keys.json aside: Herdr writes its default within
// seconds, byte for byte the file it ships. The first run only records that default.

import { appHome, exec, notify, readTextFile, setShared, shared, updates, writeTextFile } from "herdr";
import { rebase } from "./rebase.js";

const STATE = "paste-custom.keys"; // { version, base }: base is that version's default keys.json text
const BUSY = "paste-custom.keys.busy"; // set before the first await: two copies must not both move the file
const ASIDE = "keys.json.paste-custom"; // the person's keys.json while Herdr writes its default
const WAIT_MS = 15000;

// Returns "recorded", "rebuilt", or null when there is nothing to do.
export async function syncKeys(cx) {
  const version = updates().app.version;
  const saved = shared(STATE);
  if (saved?.version === version) return null;
  if (Date.now() - (shared(BUSY) ?? 0) < 2 * WAIT_MS) return null;
  setShared(BUSY, Date.now());
  try {
    return await rebuild(cx, version, saved);
  } finally {
    setShared(BUSY, 0);
  }
}

async function rebuild(cx, version, saved) {
  const home = appHome();
  const file = `${home}\\keys.json`;
  const aside = `${home}\\${ASIDE}`;
  const errorFile = `${home}\\keys.error`;
  if ((await readTextFile(aside)) !== null) {
    throw new Error(`${aside} 가 남아 있습니다. 지난번 키 설정 맞추기가 끝나지 않았고, 그 파일이 그때의 keys.json 입니다.`);
  }
  const before = await readTextFile(errorFile);
  if (before !== null) throw new Error(`keys.json 에 이미 오류가 있어 손대지 않았습니다: ${before.trim()}`);
  const mine = await readTextFile(file);
  if (mine === null) throw new Error("keys.json 이 없습니다.");
  const mineKeys = JSON.parse(mine);

  await cmd(["move", "/y", "keys.json", ASIDE]);
  if ((await readTextFile(aside)) !== mine) {
    throw new Error(`keys.json 을 ${aside} 로 옮기지 못했습니다. keys.json 이 그대로인지 확인하십시오.`);
  }
  let fresh;
  try {
    fresh = await waitForDefault(cx, file);
    const text = saved ? rebase(JSON.parse(saved.base), mineKeys, fresh) : mine;
    await writeTextFile(file, text, fresh);
    await cx.sleep(1500);
    const error = await readTextFile(errorFile);
    if (error !== null) throw new Error(`Herdr 가 맞춘 keys.json 을 받지 않았습니다: ${error.trim()}`);
  } catch (e) {
    try {
      const now = await readTextFile(file);
      if (now !== mine) await writeTextFile(file, mine, now);
    } catch (r) {
      throw new Error(`${e?.message ?? e} 원래 keys.json 도 되돌리지 못했습니다(${r?.message ?? r}). 원래 파일은 ${aside} 입니다.`);
    }
    await removeAside(aside);
    throw e;
  }
  await removeAside(aside);
  setShared(STATE, { version, base: fresh });
  return saved ? "rebuilt" : "recorded";
}

async function waitForDefault(cx, file) {
  for (let waited = 0; waited < WAIT_MS; waited += 250) {
    await cx.sleep(250);
    const text = await readTextFile(file);
    if (text === null) continue;
    try {
      JSON.parse(text);
      return text;
    } catch {
      // Herdr is still writing it; the deadline below still holds.
    }
  }
  throw new Error(`keys.json 을 치운 뒤 ${WAIT_MS / 1000}초 동안 Herdr 가 기본 파일을 쓰지 않았습니다.`);
}

async function removeAside(aside) {
  await cmd(["del", "/q", ASIDE]);
  if ((await readTextFile(aside)) !== null) throw new Error(`${aside} 를 지우지 못했습니다.`);
}

// cmd.exe: Herdr's exec runs console programs without a window, as its Changes panel does with git.
async function cmd(args) {
  const r = await exec("cmd.exe", ["/d", "/c", ...args], { cwd: appHome() });
  if (r.code !== 0) throw new Error(`cmd ${args.join(" ")}: ${(r.stderr || r.stdout).trim()} (code ${r.code})`);
}

export function reportSync(result) {
  if (result === "rebuilt") {
    notify({ title: "키 설정을 새 Herdr 에 맞췄습니다", body: "새 기본 단축키에 Ctrl+V 설정과 직접 바꾼 키를 다시 넣었습니다.", level: "info" });
  }
}
