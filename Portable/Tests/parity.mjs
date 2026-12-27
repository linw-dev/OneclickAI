#!/usr/bin/env node
// Offline differential check. The native compiler and worker use the same
// isolated snapshot of the trusted project. The HTML supplies only Wasm data.
import { createHash } from "node:crypto";
import { execFileSync, spawnSync } from "node:child_process";
import { mkdtempSync, mkdirSync, readFileSync, readdirSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join, resolve } from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";
import { isDeepStrictEqual, parseArgs } from "node:util";
import { coreCount, fixedCount, sample } from "./samples.mjs";
import { currencyHint, digest, direct, instantiate, loadModule, rawGuards, requireCheck, validate,
  workerResult } from "./runtime.mjs";

const here = fileURLToPath(new URL(".", import.meta.url));
const usage = [
  "node parity.mjs --source PROJECT (--html REVIEW.html | --wasm ENGINE.wasm)",
  "  [--cases 20000 | --case ZERO_BASED_ID] [--seed 20261227] [--pin engine.sha256]",
  "Use " + coreCount + " to 50000 cases. The first " + fixedCount + " are fixed fixtures.",
  "Results are JSON on stdout. A failing case includes its replay ID on stderr.",
  "Use trusted local project sources and a reviewer built from that revision."
].join("\n");

function integer(raw, min, max, option) {
  const value = Number(raw);
  requireCheck(/^[0-9]+$/.test(raw) && Number.isSafeInteger(value) && min <= value && value <= max,
    option + " must be an integer in " + min + "..." + max);
  return value;
}

function argumentsForRun() {
  const text = { type: "string" };
  const { values } = parseArgs({ options: { source: text, html: text, wasm: text, cases: text,
    case: text, seed: text, pin: text, help: { type: "boolean" } } });
  if (values.help) {
    console.log(usage);
    return null;
  }
  requireCheck(values.source && !!values.html !== !!values.wasm, usage);
  requireCheck(values.case === undefined || values.cases === undefined, usage);
  const single = values.case !== undefined;
  const start = single ? integer(values.case, 0, 49999, "--case") : 0;
  const count = single ? 1 : integer(values.cases ?? "20000", coreCount, 50000, "--cases");
  const seed = integer(values.seed ?? "20261227", 0, 0xffffffff, "--seed");
  return { ...values, single, start, count, seed };
}

function projectFiles(root) {
  const dir = "Sources/OneclickReview";
  const swift = readdirSync(join(root, dir)).filter(name => name.endsWith(".swift")).sort();
  requireCheck(swift.length && swift.every(name => /^[A-Za-z0-9_]+\.swift$/.test(name)),
    "Unexpected review source filenames");
  return [...swift.map(name => dir + "/" + name), "Portable/Engine.swift", "Portable/engine.js"];
}

function snapshot(root, scratch) {
  const names = projectFiles(root);
  const inputs = names.map(name => [name, readFileSync(join(root, name))]);
  requireCheck(isDeepStrictEqual(names, projectFiles(root))
    && inputs.every(([name, bytes]) => bytes.equals(readFileSync(join(root, name)))),
    "Sources changed during snapshot");
  const nativeSources = [];
  for (const [name, bytes] of inputs) {
    if (!name.startsWith("Sources/")) continue;
    const output = join(scratch, name.split("/").at(-1));
    writeFileSync(output, bytes, { flag: "wx" });
    nativeSources.push(output);
  }
  const sourceSHA256 = digest(JSON.stringify(inputs.map(([name, bytes]) => [name, digest(bytes)])));
  const bridge = inputs.at(-1)[1].toString("utf8");
  const wrapper = join(scratch, "worker.mjs");
  writeFileSync(wrapper, bridge + "\nexport { offlineEngine };\n", { flag: "wx" });
  return { nativeSources, sourceSHA256, bridge, wrapper };
}

function nativeCompiler(build, scratch) {
  const env = { ...process.env, HOME: scratch, CFFIXED_USER_HOME: scratch, TMPDIR: scratch + "/",
    XDG_CACHE_HOME: join(scratch, "cache"), CLANG_MODULE_CACHE_PATH: join(scratch, "clang"),
    SWIFT_MODULE_CACHE_PATH: join(scratch, "swift") };
  mkdirSync(env.XDG_CACHE_HOME);
  const compiler = process.env.SWIFTC || "swiftc";
  // Some swiftc versions write a second version string without a newline
  // on stderr. Keep it separate from a failing case's JSON replay record.
  const swiftVersion = execFileSync(compiler, ["--version"], { encoding: "utf8", env, stdio: "pipe" })
    .trim().split("\n").filter(s => s.includes("Swift version") || s.startsWith("Target:")).join(" ");
  const exe = join(scratch, "native");
  const flags = ["-swift-version", "6", "-O", "-whole-module-optimization", "-num-threads", "1",
    "-parse-as-library", "-module-cache-path", env.SWIFT_MODULE_CACHE_PATH];
  execFileSync(compiler, [...flags, ...build.nativeSources, join(here, "Native.swift"), "-o", exe],
    { env, timeout: 300000, stdio: ["ignore", "ignore", "inherit"] });
  return { exe, swiftVersion, env };
}

function nativeBatch(native, batch) {
  const input = batch.map(s => s.left.toString("base64") + "\t" + s.right.toString("base64") + "\n").join("");
  const child = spawnSync(native.exe, [], { input, encoding: "utf8", env: native.env,
    maxBuffer: 12 * 1024 * 1024, timeout: 60000 });
  if (child.status !== 0) {
    const first = batch[0].id, last = batch.at(-1).id;
    throw new Error("Native process failed for cases " + first + "..." + last
      + " (" + (child.error?.code ?? child.signal ?? child.status) + ")");
  }
  const lines = child.stdout.trimEnd().split("\n");
  requireCheck(lines.length === batch.length, "Native batch returned an incorrect record count");
  return lines;
}

function mismatch(a, b, path = "result") {
  if (isDeepStrictEqual(a, b)) return null;
  if (a && b && typeof a === "object" && typeof b === "object") {
    for (const key of new Set([...Object.keys(a), ...Object.keys(b)])) {
      const diff = mismatch(a[key], b[key], path + "." + key);
      if (diff) return diff;
    }
  }
  const short = x => String(JSON.stringify(x)).slice(0, 140);
  return path + " expected " + short(a) + ", received " + short(b);
}

function compareOutput(a, b, label, entry) {
  const diff = mismatch(a, b);
  if (diff) throw new Error(label + " differs at " + diff + currencyHint(entry, a, b));
}

async function transportGuards(worker, payload) {
  const left = Uint8Array.of(65), right = Uint8Array.of(66);
  const invalid = [
    [{ ...payload, byteLength: payload.byteLength - 1 }, left],
    [{ ...payload, byteLength: payload.byteLength + 1 }, left],
    [{ ...payload, encoded: payload.encoded.slice(0, -12) }, left],
    [{ ...payload, encoded: "AAAA" }, left],
    [payload, "not bytes"]
  ];
  for (const [data, value] of invalid) {
    for (const mode of ["prepare", "recover"]) {
      requireCheck(await workerResult(worker, data, value, right, mode) === null,
        "Worker accepted invalid transport data");
    }
  }
  return invalid.length * 2;
}

function* batches({ start, count, seed }) {
  let next = start;
  while (next < start + count) {
    const group = [];
    let bytes = 0;
    while (next < start + count && group.length < 128 && bytes < 384 * 1024) {
      const entry = sample(next++, seed);
      group.push(entry);
      bytes += entry.left.length + entry.right.length;
    }
    yield group;
  }
}

function witness(entry) {
  const side = data => data.length <= 512 ? { base64: data.toString("base64") }
    : { length: data.length, sha256: digest(data) };
  return { id: entry.id, group: entry.group, left: side(entry.left), right: side(entry.right) };
}

function record(stats, entry, result, rejection) {
  stats.cases++;
  stats.groups[entry.group] = (stats.groups[entry.group] ?? 0) + 1;
  stats.largestInputBytes = Math.max(stats.largestInputBytes, entry.left.length, entry.right.length);
  if (rejection) {
    stats[rejection]++;
    return;
  }
  stats.accepted++;
  const size = Math.max(entry.left.length, entry.right.length);
  stats.largestAcceptedBytes = Math.max(stats.largestAcceptedBytes, size);
  stats.largeAcceptedCases += Number(size >= 8192);
  const { edits, flagged, grouped } = result.report;
  if (entry.group === "currency-prefix") {
    stats.currencyPrefixes += edits.length;
    stats.wholePricePrefixes += edits.filter(e => e.original.length === 8).length;
  }
  stats.groupedCases += Number(grouped);
  stats.edits += edits.length;
  stats.flaggedEdits += flagged;
  stats.maxEdits = Math.max(stats.maxEdits, edits.length);
  stats.movedCases += Number(result.moves.length > 0);
  stats.moves += result.moves.length;
  for (const edit of edits) {
    stats.numberFlags += Number(edit.flags.includes("number"));
    stats.linkFlags += Number(edit.flags.includes("link"));
    stats.combinedFlags += Number(edit.flags.length === 2);
  }
}

async function check(options, scratch) {
  const start = performance.now();
  const build = snapshot(resolve(options.source), scratch);
  const module = loadModule(options, build.bridge);
  const native = nativeCompiler(build, scratch);
  const { offlineEngine } = await import(pathToFileURL(build.wrapper));
  const comparisonsStart = performance.now();
  const stats = { cases: 0, accepted: 0, oversize: 0, invalidUTF8: 0, groupedCases: 0, edits: 0,
    maxEdits: 0, flaggedEdits: 0, numberFlags: 0, linkFlags: 0, combinedFlags: 0, movedCases: 0,
    moves: 0, largestInputBytes: 0, largestAcceptedBytes: 0, largeAcceptedCases: 0,
    currencyPrefixes: 0, wholePricePrefixes: 0, workerSamples: 0, rawGuardChecks: 0, transportGuardChecks: 0,
    peakLinearMemoryBytes: 0, groups: {} };
  const corpus = createHash("sha256"), results = createHash("sha256"), unique = new Set();
  stats.rawGuardChecks = rawGuards(instantiate(module.compiled));
  for (const batch of batches(options)) {
    requireCheck(performance.now() - start < 45 * 60 * 1000, "Run exceeded the time budget");
    const refs = nativeBatch(native, batch);
    // Keep one instance per bounded batch. drafts() clears the exchange
    // before each comparison. Worker samples use fresh instances as shipped.
    const wasm = instantiate(module.compiled);
    for (const [i, entry] of batch.entries()) {
      try {
        const expected = JSON.parse(refs[i]);
        if (expected?.fault) throw new Error("Native invariant failed " + expected.fault);
        const actual = direct(wasm, entry.left, entry.right);
        compareOutput(expected, actual, "WebAssembly", entry);
        const rejection = validate(entry, actual);
        if (entry.worker || options.single) {
          for (const mode of ["prepare", "reuse", "blocked", "recover"]) {
            const program = mode === "reuse" ? module.compiled : module.payload;
            const result = await workerResult(offlineEngine, program, entry.left, entry.right, mode);
            compareOutput(expected, result, "Worker (" + mode + ")");
          }
          stats.workerSamples++;
        }
        corpus.update(JSON.stringify([entry.id, entry.left.length, entry.right.length])).update(entry.left).update(entry.right);
        unique.add(createHash("sha256").update(String(entry.left.length) + "\n")
          .update(entry.left).update(entry.right).digest("hex"));
        results.update(JSON.stringify([entry.id, actual]) + "\n");
        record(stats, entry, actual, rejection);
        stats.peakLinearMemoryBytes = Math.max(stats.peakLinearMemoryBytes, wasm.memory.buffer.byteLength);
      } catch (error) {
        console.error(JSON.stringify({ status: "fail", seed: options.seed, sample: witness(entry),
          replay: "--case " + entry.id + " --seed " + options.seed, reason: error.message }));
        throw error;
      }
    }
  }
  if (!options.single) {
    requireCheck(stats.maxEdits && stats.groupedCases && stats.combinedFlags && stats.moves
      && stats.invalidUTF8 && stats.oversize, "Missing coverage of a required feature");
    stats.transportGuardChecks = await transportGuards(offlineEngine, module.payload);
  }
  requireCheck(stats.cases === options.count && stats.accepted + stats.oversize + stats.invalidUTF8 === stats.cases,
    "Incorrect case accounting");
  return {
    status: "pass", seed: options.seed, firstCase: options.start, fixedCasesInSuite: fixedCount,
    ...module.identity, sourceSHA256: build.sourceSHA256, bridgeSHA256: digest(build.bridge),
    corpusSHA256: corpus.digest("hex"), resultsSHA256: results.digest("hex"),
    node: process.version, swift: native.swiftVersion, distinctPairs: unique.size, ...stats,
    runSeconds: +((performance.now() - comparisonsStart) / 1000).toFixed(3),
    totalSeconds: +((performance.now() - start) / 1000).toFixed(3),
    nodePeakRSSKiB: process.resourceUsage().maxRSS
  };
}

async function main() {
  const options = argumentsForRun();
  if (!options) return;
  const scratch = mkdtempSync(join(tmpdir(), "review-parity-"));
  try {
    console.log(JSON.stringify(await check(options, scratch), null, 2));
  } finally {
    // Only this invocation's newly created compiler scratch space.
    rmSync(scratch, { recursive: true, force: true });
  }
}

main().catch(error => {
  console.error(error.message);
  process.exitCode = 1;
});
