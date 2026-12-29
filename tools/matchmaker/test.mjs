// Tests worker.js: node tools/matchmaker/test.mjs [another worker.js]
// In-memory stand-ins for the Durable Objects, a fake clock, no network.
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";

const path = process.argv[2] || new URL("./worker.js", import.meta.url);
// As a data: URL, so Node takes a .js file as a module without a package.json.
const source = await readFile(path);
const { default: worker, Game, Directory } =
  await import("data:text/javascript;base64," + source.toString("base64"));

let now = 1_800_000_000_000;
Date.now = () => now;
const wait = (seconds) => { now += seconds * 1000; };
globalThis.fetch = () => { throw new Error("the worker went to the network"); };

class Storage {
  constructor() { this.data = new Map(); }
  async get(key) { return structuredClone(this.data.get(key)); }
  async put(key, value) { this.data.set(key, structuredClone(value)); }
  async delete(key) { return this.data.delete(key); }
  async deleteAll() { this.data.clear(); }
  async list({ prefix = "" } = {}) {
    return new Map([...this.data].filter(([key]) => key.startsWith(prefix)).map(([k, v]) => [k, structuredClone(v)]));
  }
  async setAlarm() {}
}

class Namespace {
  constructor(Type, env) { this.Type = Type; this.env = env; this.objects = new Map(); }
  idFromName(name) { return name; }
  get(id) {
    if (!this.objects.has(id)) this.objects.set(id, new this.Type({ storage: new Storage() }, this.env));
    const object = this.objects.get(id);
    return { fetch: (url) => object.fetch(new Request(url)) };
  }
}

// A server of its own for each test.
function server() {
  const env = {};
  env.GAMES = new Namespace(Game, env);
  env.LOBBIES = new Namespace(Directory, env);
  const call = async (ip, route, params = {}) => {
    const url = "https://match.test" + route + "?" + new URLSearchParams(params);
    const answer = await worker.fetch(new Request(url, { headers: { "cf-connecting-ip": ip } }), env);
    return { status: answer.status, body: await answer.text() };
  };
  const host = async (ip, params = {}) => {
    const answer = await call(ip, "/host", { addr: "-", local: "-", v: "build1", vn: "0.1.0", ...params });
    assert.equal(answer.status, 200, answer.body);
    const [code, token] = answer.body.split(" ");
    assert.match(code, /^[A-HJKMNP-Z2-9]{6}$/);
    return { code, token };
  };
  const join = (ip, code, params = {}) => call(ip, "/join", { code, addr: "-", local: "-", v: "build1", ...params });
  const list = async (v = "build1") => {
    const { status, body } = await call("9.9.9.9", "/list", { v });
    assert.equal(status, 200);
    return body ? body.split("\n").map((line) => line.split("\t")) : [];
  };
  // How many of a public game from each address end up in the list.
  const listed = async (ips) => {
    for (const ip of ips) await host(ip, { public: "1", name: "Game" });
    return (await list()).length;
  };
  return { call, host, join, list, listed };
}

const HOST = "1.2.3.4", JOINER = "5.6.7.8";
const ten = [0, 1, 2, 3, 4, 5, 6, 7, 8, 9];

const tests = {
  "host, list, poll, join and close": async () => {
    const s = server();
    const { code, token } = await s.host(HOST, {
      addr: HOST + ":40000", local: "192.168.1.2:2626", public: "1", name: "My <game>",
    });
    assert.deepEqual(await s.list(), [[code, "1", "My game"]]);
    assert.deepEqual(await s.list("build2"), []);
    assert.deepEqual(await s.call(HOST, "/poll", { code, token }), { status: 200, body: "waiting" });
    assert.deepEqual(await s.join(JOINER, code.toLowerCase(), { addr: JOINER + ":50000", local: "10.0.0.5:2626" }),
      { status: 200, body: "1.2.3.4:40000 192.168.1.2:2626 1.2.3.4:2626" });
    assert.deepEqual(await s.call(HOST, "/poll", { code, token, players: "2" }),
      { status: 200, body: "5.6.7.8:50000 10.0.0.5:2626 5.6.7.8:2626" });
    assert.deepEqual(await s.list(), [[code, "2", "My game"]]);
    assert.deepEqual(await s.call(HOST, "/close", { code, token }), { status: 200, body: "closed" });
    assert.deepEqual(await s.list(), []);
    assert.equal((await s.join(JOINER, code)).status, 404);
  },
  "a wrong token gets 404": async () => {
    const s = server();
    const { code, token } = await s.host(HOST);
    assert.equal((await s.call(HOST, "/poll", { code, token: "WRONG" })).status, 404);
    assert.equal((await s.call(HOST, "/close", { code, token: "WRONG" })).status, 404);
    assert.equal((await s.call(HOST, "/poll", { code })).status, 404);
    assert.equal((await s.call(HOST, "/poll", { code, token })).status, 200);
  },
  "a different build gets 409 with the host's version": async () => {
    const s = server();
    const { code } = await s.host(HOST);
    assert.deepEqual(await s.join(JOINER, code, { v: "build2" }), { status: 409, body: "version 0.1.0" });
  },
  "a full game gets 409, and one already in can ask again": async () => {
    const s = server();
    const { code } = await s.host(HOST);
    for (const n of [1, 2, 3]) {
      assert.equal((await s.join("5.6.7." + n, code, { addr: `5.6.7.${n}:50000` })).status, 200);
    }
    assert.deepEqual(await s.join("5.6.7.4", code, { addr: "5.6.7.4:50000" }), { status: 409, body: "full" });
    assert.equal((await s.join("5.6.7.1", code, { addr: "5.6.7.1:50000" })).status, 200);
  },
  "someone who left can come back, and slots of joiners long gone are reused": async () => {
    const s = server();
    const { code, token } = await s.host(HOST);
    for (const port of [50000, 50001, 50002, 50003, 50004]) {
      assert.equal((await s.join(JOINER, code, { addr: `${JOINER}:${port}`, local: "10.0.0.5:2626" })).status, 200);
    }
    assert.equal((await s.call(HOST, "/poll", { code, token })).body, "5.6.7.8:50004 10.0.0.5:2626 5.6.7.8:2626");
    for (const n of [1, 2]) assert.equal((await s.join("5.6.7." + n, code, { addr: `5.6.7.${n}:50000` })).status, 200);
    assert.equal((await s.join("5.6.7.4", code, { addr: "5.6.7.4:50000" })).status, 409);
    wait(61);
    assert.equal((await s.join("5.6.7.4", code, { addr: "5.6.7.4:50000" })).status, 200);
    assert.equal((await s.call(HOST, "/poll", { code, token })).body.split("\n").length, 3);
  },
  "old codes and unrefreshed listings go": async () => {
    const s = server();
    const { code, token } = await s.host(HOST, { public: "1" });
    wait(20);
    await s.call(HOST, "/poll", { code, token, players: "1" });
    wait(20);
    assert.equal((await s.list()).length, 1);
    wait(31);
    assert.equal((await s.list()).length, 0);
    for (let i = 0; i < 40; i++) { // a host still polling keeps its code
      wait(60);
      assert.equal((await s.call(HOST, "/poll", { code, token, players: "1" })).status, 200);
    }
    assert.equal((await s.join(JOINER, code)).status, 200);
    wait(16 * 60);
    assert.equal((await s.join(JOINER, code)).status, 404);
  },
  "IPv4: a claimed address that isn't the caller's is dropped": async () => {
    const s = server();
    const { code, token } = await s.host(HOST, { addr: "5.5.5.5:40000", local: "8.8.8.8:2626" });
    assert.equal((await s.join(JOINER, code, { addr: "5.5.5.5:40000" })).body, "- - 1.2.3.4:2626");
    assert.equal((await s.call(HOST, "/poll", { code, token })).body, "- - -");
  },
  "10 public games from one IPv4 address: 8 listed, more after 10 minutes": async () => {
    const s = server();
    assert.equal(await s.listed(Array(10).fill(HOST)), 8);
    assert.equal(await s.listed([JOINER]), 9);
    wait(10 * 60 + 1);
    assert.equal(await s.listed([HOST]), 1);
  },
  "10 public games from 10 IPv6 networks: all listed": async () => {
    assert.equal(await server().listed(ten.map((n) => `2001:db8:0:${n}::1`)), 10);
  },
  "10 public games from one IPv6 network: 8 listed": async () => {
    assert.equal(await server().listed(ten.map((n) => `2001:db8:1:2:aaaa::${n}`)), 8);
  },
  "one IPv6 network, however it is written: 8 listed": async () => {
    assert.equal(await server().listed([
      "2001:db8::1", "2001:0DB8:0000:0000:1:2:3:4", "2001:db8:0:0:5::", "2001:db8::6:0:0:7", "2001:db8:0:0:1:2:3:9",
      ...ten.map((n) => "2001:db8::" + n),
    ]), 8);
  },
  "IPv6: only addresses a player could have are passed on": async () => {
    const s = server();
    const { code, token } = await s.host("2001:db8::1", { addr: "5.5.5.5:40000" });
    const claims = {
      "5.5.5.5:40000": "5.5.5.5:40000", "5.5.5.5:53": "-", "127.0.0.1:40000": "-", "10.0.0.1:40000": "-",
      "169.254.1.1:40000": "-", "224.0.0.1:40000": "-", "0.0.0.0:40000": "-",
    };
    assert.equal((await s.join("2001:db8:5::1", code)).body, "5.5.5.5:40000 - -");
    await s.call("2001:db8::1", "/close", { code, token });
    for (const [claim, passed] of Object.entries(claims)) {
      // As the host's address and as a joiner's.
      const game = await s.host("2001:db8::1", { addr: claim });
      assert.equal((await s.join("2001:db8:5::1", game.code, { addr: claim })).body, passed + " - -", claim);
      assert.equal((await s.call("2001:db8::1", "/poll", game)).body, passed + " - -", claim);
    }
  },
};

let failed = 0;
for (const [name, test] of Object.entries(tests)) {
  try {
    await test();
    console.log("ok    " + name);
  } catch (error) {
    failed++;
    console.log("FAIL  " + name + "\n      " + String(error.message).trim().replaceAll("\n", "\n      "));
  }
}
console.log(failed ? `${failed} of ${Object.keys(tests).length} failed` : `all ${Object.keys(tests).length} passed`);
process.exitCode = failed ? 1 : 0;
