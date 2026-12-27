// Fast checks for the differential tool itself. No project or Wasm required.
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";
import { runInNewContext } from "node:vm";
import { gzipSync } from "node:zlib";
import { byteLimit, currencyHint, direct, extract, loadModule, validate, workerResult } from "./runtime.mjs";
import { fixedCount, sample } from "./samples.mjs";

const bridge = "function offlineEngine() {}";
const binary = Buffer.from([0, 97, 115, 109, 1, 0, 0, 0]);
const encoded = gzipSync(binary).toString("base64");
function page(size = binary.length, content = encoded) {
  const tag = '<template id="engine" data-size="' + size + '">' + content + "</template>";
  return Buffer.from("<script>" + bridge + '; throw Error("must not run")</script>' + tag);
}

test("read compressed inert data without executing a page script", () => {
  assert.deepEqual(extract(page(), bridge).bytes, binary);
  assert.throws(() => extract(page(), bridge + "// changed"), /verbatim/);
});

test("a mismatched release pin fails before WebAssembly compilation", () => {
  // This source is deliberately not a Wasm module.
  const wasm = new URL(import.meta.url);
  const pin = new URL("../engine.sha256", import.meta.url);
  assert.throws(() => loadModule({ wasm, pin }, bridge), /differs from the expected engine/);
});

test("ambiguous or malformed embedded payloads fail closed", () => {
  assert.throws(() => extract(Buffer.concat([page(), page()]), bridge), /one engine/);
  assert.throws(() => extract(page(0), bridge));
  assert.throws(() => extract(page(8 * 1024 * 1024 + 1), bridge));
  assert.throws(() => extract(page(7), bridge));
  assert.throws(() => extract(page(9), bridge));
  assert.throws(() => extract(page(8, encoded.slice(0, -12)), bridge));
  assert.throws(() => extract(page(8, encoded + " "), bridge), /base64/);
});

function mockWasm(words, status = words.length) {
  const memory = new WebAssembly.Memory({ initial: 5, maximum: 6 });
  const start = 64;
  return {
    memory,
    drafts: () => start,
    compare() {
      memory.grow(1);
      const view = new DataView(memory.buffer);
      words.forEach((value, i) => view.setUint32(start + i * 4, value, true));
      return status;
    }
  };
}
const pair = (a, b) => ({ left: Buffer.from(a), right: Buffer.from(b) });
const empty = Buffer.alloc(0);

test("one comparison per worker even if a module cannot be cloned", async () => {
  // Use our bridge, an empty compiled program and a test instance with a
  // known report. The fast suite does not need the Swift SDK or a download.
  const source = readFileSync(new URL("../engine.js", import.meta.url), "utf8");
  const memories = new Set();
  class Instance {
    constructor() {
      this.exports = { ...mockWasm([0, 0]), _initialize() {} };
      memories.add(this.exports.memory);
    }
  }
  const engine = runInNewContext(source + "\nofflineEngine", {
    WebAssembly: { Module: WebAssembly.Module, compile: WebAssembly.compile, Instance },
    Uint8Array, DataView, ReadableStream, DecompressionStream, atob
  });
  const payload = { encoded, byteLength: binary.length };
  for (const mode of ["prepare", "reuse", "blocked", "recover"]) {
    const data = mode === "reuse" ? new WebAssembly.Module(binary) : payload;
    const result = await workerResult(engine, data, empty, empty, mode);
    assert.deepEqual(result, { report: { unit: "utf16", grouped: false, flagged: 0, edits: [] }, moves: [] });
  }
  assert.equal(memories.size, 4);
  for (const mode of ["prepare", "recover"]) {
    assert.equal(await workerResult(engine, { ...payload, byteLength: 1 }, empty, empty, mode), null);
  }
  assert.equal(memories.size, 4);
});

test("fresh views decode both flag bits after linear memory growth", () => {
  const output = direct(mockWasm([0, 1, 2, 4, 1, 4, 1, 3]), empty, empty);
  assert.deepEqual(output.report.edits[0].flags, ["number", "link"]);
  assert.equal(output.report.flagged, 1);
  assert.equal(validate(pair("😀\r\nA", "😀\r\nB"), output), null);
});

test("only the full address carries the link and any numeric cue", () => {
  const result = (...edits) => direct(mockWasm([0, edits.length, ...edits.flat()]), empty, empty);
  for (const group of ["link-slice", "long-link"]) {
    for (const token of ["notes", "a\u0600 b", "%20", "５", "𝟟"]) {
      const url = "https://例子.test/" + token + "/";
      const [a, b] = group === "long-link" ? [" today", " tomorrow"] : ["。说明", "。说明"];
      const input = { ...pair("Read " + url + "draft" + a, "Open " + url + "final" + b), group };
      const n = url.length + 5;
      const action = flags => [1, 0, 4, 0, 4, flags];
      const address = flags => [1, 5, n, 5, n, flags];
      const suffix = a === b ? [] : [[1, 6 + n, a.length - 1, 6 + n, b.length - 1, 0]];
      const expected = ["notes", "a\u0600 b"].includes(token) ? 2 : 3;
      assert.equal(validate(input, result(action(0), address(expected), ...suffix)), null);
      for (const flags of [expected ^ 1, expected ^ 2]) {
        assert.throws(() => validate(input, result(action(0), address(flags), ...suffix)), /link cue/);
      }
      const wrongWord = result(action(expected), address(0), ...suffix);
      assert.throws(() => validate(input, wrongWord), /link cue/);
      const swallowedTail = result(action(0), [1, 5, n + a.length, 5, n + b.length, expected]);
      assert.throws(() => validate(input, swallowedTail), /link cue/);
      const splitAddress = result(action(0), [1, 5, n - 4, 5, n - 4, expected],
        [1, n + 1, 4, n + 1, 4, 0], ...suffix);
      assert.throws(() => validate(input, splitAddress), /link cue/);
    }
  }
});

test("invalid response sizes, groups, flags and edit counts fail", () => {
  for (const words of [[], [0], [2, 0], [0, 257], [0, 1], [0, 0, 0], [0, 1, 1, 0, 1, 0, 1, 4]]) {
    assert.throws(() => direct(mockWasm(words), empty, empty));
  }
  assert.throws(() => direct(mockWasm([], -2), empty, empty));
  assert.equal(direct(mockWasm([], -1), empty, empty), null);
});

test("UTF-16 ranges cannot split surrogate pairs, CRLF or skip changed bytes", () => {
  const position = (offset, line = 1) => direct(mockWasm([0, 1, line, offset, 1, offset, 1, 0]), empty, empty);
  assert.throws(() => validate(pair("😀A", "😀B"), position(1)), /surrogate/);
  assert.throws(() => validate(pair("\r\nA", "\r\nB"), position(1)), /CRLF/);
  assert.throws(() => validate(pair("\r\nA", "\r\nB"), position(2)), /Starting line/);
  assert.throws(() => validate(pair("aa", "bb"), position(1)), /untouched text/);
  assert.throws(() => validate(pair("aa", "bb"), position(0)), /untouched tail/);
  assert.equal(validate(pair("\uFEFFA", "\uFEFFB"), position(1)), null);
});

test("validation preserves UTF-8 draft boundaries and rejects excess bytes", () => {
  assert.equal(validate(pair([0xe2, 0x82], [0xac]), null), "invalidUTF8");
  assert.equal(validate(pair("a", Buffer.alloc(byteLimit + 1)), null), "oversize");
  assert.throws(() => validate(pair("a", "b"), null), /Valid input rejected/);
  assert.throws(() => validate(pair([0xff], []), {}), /Invalid input accepted/);
});

test("invalid move IDs, duplicate destinations and grouped moves fail", () => {
  const edits = [1, 0, 1, 0, 1, 0, 2, 2, 1, 2, 1, 0];
  const changes = pair("a\nb", "b\na");
  for (const [grouped, moves] of [[0, [0, 2]], [0, [0, 1, 0, 1]], [1, [0, 1]]]) {
    const result = direct(mockWasm([grouped, 2, ...edits, ...moves]), empty, empty);
    assert.throws(() => validate(changes, result), /move IDs/);
  }
});

test("numbered tasks move in complete cycles with matching cues", () => {
  const changes = pair("a\nb", "b\na");
  const moved = (x, y, ids = [0, 1, 1, 0]) => direct(mockWasm([
    0, 2, 1, 0, 1, 0, 1, x, 2, 2, 1, 2, 1, y, ...ids
  ]), empty, empty);
  for (const f of [0, 1]) assert.equal(validate(changes, moved(f, f)), null);
  for (const [x, y] of [[1, 0], [0, 1], [2, 2], [3, 3]]) {
    assert.throws(() => validate(changes, moved(x, y)), /move IDs/);
  }
  assert.throws(() => validate(changes, moved(1, 1, [0, 1])), /move IDs/);
});

test("only a currency price split suggests checking the build hosts", () => {
  const input = { ...pair("USD12.50 fee\nZWG12.50 fee", "USD12.80 fee\nZWG12.80 fee"), group: "currency-prefix" };
  const result = length => ({ report: { edits: [
    { line: 1, original: { length: 8 } }, { line: 2, original: { length } }
  ] } });
  for (const [a, b] of [[2, 8], [8, 2]]) {
    assert.match(currencyHint(input, result(a), result(b)), /isoCurrencies includes ZWG/);
  }
  assert.equal(currencyHint(input, result(8), result(8)), "");
  assert.equal(currencyHint(input, result(8), result(3)), "");
  assert.equal(currencyHint(input, result(8), null), "");
  assert.equal(currencyHint(input, result(8), { report: { edits: [null, null] } }), "");
  assert.equal(currencyHint({ ...input, group: "flags" }, result(2), result(8)), "");
});

test("fixtures cover every three-letter uppercase prefix exactly once", () => {
  const prefixes = new Set();
  for (let i = 0; i < fixedCount; i++) {
    const entry = sample(i, 41);
    if (entry.group !== "currency-prefix") continue;
    for (const row of entry.left.toString().split("\n")) {
      assert.match(row, /^[A-Z]{3}12\.50 fee$/);
      assert.ok(!prefixes.has(row.slice(0, 3)));
      prefixes.add(row.slice(0, 3));
    }
  }
  assert.equal(prefixes.size, 26 ** 3);
});

test("random cases replay independently by ID and seed", () => {
  const first = sample(fixedCount + 1, 41);
  sample(fixedCount + 99, 42);
  assert.deepEqual(sample(fixedCount + 1, 41), first);
  assert.notDeepEqual(sample(fixedCount + 1, 42), first);
});
