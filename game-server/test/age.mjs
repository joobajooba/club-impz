// Ages (D-153): 13 and under join and move like anyone, but can't chat and never receive chat. Under 18s stay
// guests even with a good sign-in. A game that doesn't say the player's age gets neither.
import { spawn } from "node:child_process";
import { createServer } from "node:http";
import { WebSocket } from "ws";

let failed = 0;
const check = (ok, what) => { console.log(`${ok ? "ok  " : "FAIL"} ${what}`); if (!ok) failed++; };
const wait = (ms) => new Promise((ok) => setTimeout(ok, ms));

// A stand-in impz.club that accepts every sign-in, so only the age can be the reason for a refusal.
let asked = 0;
const site = createServer((req, res) => {
  asked++;
  res.setHeader("Content-Type", "application/json");
  res.end(JSON.stringify(req.url.startsWith("/api/profile") ? { profile: { username: "Holder" } } : { imps: [], traits: {} }));
});
await new Promise((ok) => site.listen(18105, ok));

const PORT = 18104;
const env = { ...process.env, PORT: String(PORT), SITE: "http://localhost:18105", MAX_PER_IP: "10" };
const server = spawn(process.execPath, ["server.mjs"], { env, stdio: ["ignore", "pipe", "inherit"] });
await new Promise((ok) => server.stdout.on("data", (d) => String(d).includes("Club Impz beta") && ok()));

const signIn = (n) => ({ wallet: `0x${String(n).repeat(40)}`, session: "good" });
async function join(extra) {
  const ws = new WebSocket(`ws://localhost:${PORT}/ws`);
  const got = [];
  ws.on("message", (d) => got.push(JSON.parse(String(d))));
  await new Promise((ok) => ws.on("open", ok));
  const say = (msg) => ws.send(JSON.stringify(msg));
  say({ t: "hello", world: "hub", p: [0, 0, 0], y: 0, m: 0, look: {}, ...extra });
  await wait(300);
  return { ws, got, say, welcome: got.find((m) => m.t === "welcome"), chats: () => got.filter((m) => m.t === "chat") };
}

const adult = await join({ age: "18_plus", ...signIn(1) });
check(adult.welcome?.name === "Holder" && !adult.welcome.guest, "18 or over: signs in as before");
adult.say({ t: "chat", text: "before they joined" });
await wait(200);
const askedBefore = asked;

const child = await join({ age: "13_under", ...signIn(2) });
const teen = await join({ age: "14_17", ...signIn(5) });
check(teen.welcome?.guest && /^Guest \d{4}$/.test(teen.welcome.name), `14 to 17: joins, as a guest (${teen.welcome?.name})`);
check(teen.welcome?.chat.length === 1, "14 to 17: gets the recent chat");
const silent = await join(signIn(3));                       // an old or changed game that says no age
const odd = await join({ age: true, ...signIn(4) });
for (const [who, c] of [["13 or under", child], ["no age given", silent], ["a made-up answer", odd]]) {
  check(c.welcome?.guest && /^Guest \d{4}$/.test(c.welcome.name), `${who}: joins, as a guest (${c.welcome?.name})`);
  check(c.welcome?.chat.length === 0, `${who}: gets no recent chat`);
}
check(asked === askedBefore, "their wallets are never looked up");

child.say({ t: "chat", text: "hi" });
child.say({ t: "auth", age: "18_plus", ...signIn(2) });    // signing in later, or changing the answer, does nothing
await wait(300);
child.say({ t: "hello", age: "18_plus", world: "hub", p: [0, 0, 0], y: 0, m: 0 });
child.say({ t: "chat", text: "hi again" });
teen.say({ t: "auth", ...signIn(5) });
teen.say({ t: "chat", text: "for the chatters" });
await wait(300);
check(child.got.filter((m) => m.t === "chat_blocked" && m.why === "age").length === 2, "13 or under: chat is refused, also after claiming to be older");
check(adult.chats().map((m) => m.text).join() === "before they joined,for the chatters", "14 to 17 can chat, and nothing from 13 or under arrives");
check(!adult.got.some((m) => m.t === "update" && m.id === teen.welcome.id && m.guest === false) && asked === askedBefore, "14 to 17: signing in later is refused too");
check([child, silent, odd].every((c) => c.chats().length === 0), "...and they receive no chat");
check(!teen.got.some((m) => m.t === "update" && m.id === child.welcome.id && m.guest === false), "...and they stay guests");

child.say({ t: "s", p: [1, 0, 1], y: 0, m: 1 });
await wait(250);
check(teen.got.some((m) => m.t === "states" && m.s.some((r) => r[0] === child.welcome.id)), "they still play: others see them move");
const shared = JSON.stringify(teen.got.filter((m) => m.t !== "welcome"));
check(!/under|age"|may|1[347]_?/.test(shared.replace(/Guest \d+/g, "").replace(/[-\d.]+[,\]]/g, "")), "nobody is told a player's age group");

for (const c of [adult, teen, child, silent, odd]) c.ws.close();
server.kill();
site.close();
console.log(failed ? `${failed} failed` : "all passed");
process.exit(failed ? 1 : 0);
