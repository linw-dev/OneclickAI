// A byte-level client of the exported ABI, independent of Portable/engine.js.
import { createHash, randomFillSync } from "node:crypto";
import { readFileSync, statSync } from "node:fs";
import { gzipSync, gunzipSync } from "node:zlib";
import { isDeepStrictEqual } from "node:util";

export const byteLimit = 128 * 1024;
export const groupLimit = 256;
const maxWasm = 8 * 1024 * 1024;
const maxEncoded = 6 * 1024 * 1024;
const decoder = new TextDecoder("utf-8", { fatal: true, ignoreBOM: true });
const calls = new Set([
  "args_get", "args_sizes_get", "environ_get", "environ_sizes_get",
  "clock_res_get", "clock_time_get", "fd_close", "fd_fdstat_get",
  "fd_prestat_get", "fd_prestat_dir_name", "fd_read", "fd_seek",
  "fd_write", "path_open", "poll_oneoff", "proc_exit", "random_get"
]);

export function requireCheck(ok, message) {
  if (!ok) throw new Error(message);
}

export function digest(data) {
  return createHash("sha256").update(data).digest("hex");
}

function boundedRead(file, limit) {
  const stat = statSync(file);
  requireCheck(stat.isFile() && stat.size > 0 && stat.size <= limit, "Unexpected input file size");
  const data = readFileSync(file);
  requireCheck(data.length === stat.size, "Input changed while reading");
  return data;
}

export function extract(html, bridge) {
  // Read a single inert data element. No script or URL from the page runs.
  const page = decoder.decode(html);
  const opening = /<template id="engine" data-size="([1-9][0-9]{0,6})">/g;
  const header = opening.exec(page);
  requireCheck(header && !opening.exec(page), "Expected one engine template");
  const start = header.index + header[0].length;
  const end = page.indexOf("</template>", start);
  const byteLength = Number(header[1]);
  requireCheck(end > start && end - start < maxEncoded && byteLength <= maxWasm,
    "Invalid module size or missing template end");
  const encoded = page.slice(start, end);
  const packed = Buffer.from(encoded, "base64");
  requireCheck(packed.toString("base64") === encoded, "Noncanonical base64");
  const bytes = gunzipSync(packed, { maxOutputLength: byteLength });
  requireCheck(bytes.length === byteLength, "Unexpected module length");
  requireCheck(bridge.trim().length && page.includes(bridge.trim()),
    "HTML does not contain the supplied Portable/engine.js verbatim");
  return { encoded, byteLength, bytes };
}

export function loadModule({ html, wasm, pin }, bridge) {
  let payload, pageSHA256;
  if (html) {
    const page = boundedRead(html, 16 * 1024 * 1024);
    payload = extract(page, bridge);
    pageSHA256 = digest(page);
  } else {
    const bytes = boundedRead(wasm, maxWasm);
    const encoded = gzipSync(bytes).toString("base64");
    requireCheck(encoded.length < maxEncoded, "Raw Wasm exceeds the worker transport budget");
    payload = { bytes, encoded, byteLength: bytes.length };
  }
  const moduleSHA256 = digest(payload.bytes);
  if (pin !== undefined) {
    // Check the same bytes that are compiled, even if the HTML changed
    // between the separate source comparison and this run.
    requireCheck(boundedRead(pin, 128).equals(Buffer.from(moduleSHA256 + "  engine.wasm\n")),
      "The embedded module differs from the expected engine");
  }
  const compiled = new WebAssembly.Module(payload.bytes);
  for (const item of WebAssembly.Module.imports(compiled)) {
    requireCheck(item.kind === "function" && item.module === "wasi_snapshot_preview1"
      && calls.has(item.name), "Unexpected WebAssembly import");
  }
  const names = WebAssembly.Module.exports(compiled).map(item => item.name).sort();
  requireCheck(isDeepStrictEqual(names, ["_initialize", "compare", "drafts", "memory"]),
    "Unexpected WebAssembly exports");
  return {
    compiled,
    payload: { encoded: payload.encoded, byteLength: payload.byteLength },
    identity: { pageSHA256, moduleSHA256, moduleBytes: payload.byteLength }
  };
}

export function instantiate(compiled) {
  let wasm;
  const system = Object.create(null);
  for (const name of calls) {
    system[name] = () => { throw new Error("Unexpected WASI call " + name); };
  }
  system.environ_sizes_get = (count, size) => {
    const view = new DataView(wasm.memory.buffer);
    view.setUint32(count, 0, true);
    view.setUint32(size, 0, true);
    return 0;
  };
  system.random_get = (address, length) => {
    requireCheck(length >= 0 && length <= 65536, "Unexpected random byte request");
    randomFillSync(new Uint8Array(wasm.memory.buffer, address, length));
    return 0;
  };
  wasm = new WebAssembly.Instance(compiled, { wasi_snapshot_preview1: system }).exports;
  wasm._initialize();
  return wasm;
}

export function rawGuards(wasm) {
  const lengths = [
    [-1, 0], [0, -1], [-2147483648, 1], [1, -2147483648],
    [2147483647, 0], [0, 2147483647], [byteLimit + 1, 0],
    [0, byteLimit + 1], [byteLimit + 1, byteLimit + 1]
  ];
  for (const [a, b] of lengths) {
    wasm.drafts();
    requireCheck(wasm.compare(a, b) === -1, "Invalid signed byte count accepted");
  }
  return lengths.length;
}

export function direct(wasm, left, right) {
  const pointer = wasm.drafts() >>> 0;
  requireCheck(pointer > 0 && pointer + 2 * byteLimit <= wasm.memory.buffer.byteLength,
    "Exchange area is out of bounds");
  if (left.length <= byteLimit && right.length <= byteLimit) {
    const bytes = new Uint8Array(wasm.memory.buffer, pointer, left.length + right.length);
    bytes.set(left);
    bytes.set(right, left.length);
  }
  // Deliberately pass oversized lengths to the Wasm guard without copying
  // any oversized draft into the fixed exchange area.
  const size = wasm.compare(left.length, right.length);
  if (size === -1) return null;
  requireCheck(size >= 2 && size <= 2 + 8 * groupLimit, "Invalid response size");
  // compare() may grow linear memory. Always acquire a fresh view.
  const view = new DataView(wasm.memory.buffer, pointer, 4 * size);
  const word = index => view.getUint32(index * 4, true);
  const count = word(1), end = 2 + count * 6;
  requireCheck(word(0) <= 1 && count <= groupLimit && end <= size
    && size <= end + 2 * count && (size - end) % 2 === 0, "Malformed response header");
  const report = { unit: "utf16", grouped: word(0) === 1, flagged: 0, edits: [] };
  const names = [[], ["number"], ["link"], ["number", "link"]];
  const span = i => ({ offset: word(i), length: word(i + 1) });
  for (let i = 2; i < end; i += 6) {
    const flags = names[word(i + 5)];
    requireCheck(flags, "Unknown flag bit");
    if (flags.length) report.flagged++;
    report.edits.push({ line: word(i), original: span(i + 1), revision: span(i + 3), flags });
  }
  const moves = [];
  for (let i = end; i < size; i += 2) moves.push([word(i), word(i + 1)]);
  return { report, moves };
}

function lineBreaks(text) {
  return text.match(/\r\n|[\n\v\f\r\u0085\u2028\u2029]/g)?.length ?? 0;
}

function spanEnd(text, start, { offset, length }) {
  const end = offset + length;
  requireCheck(start <= offset && end <= text.length, "Overlapping or oversized UTF-16 range");
  for (const index of [offset, end]) {
    const code = text.charCodeAt(index);
    requireCheck(!(code >= 0xdc00 && code <= 0xdfff), "Range splits a surrogate pair");
    requireCheck(!(code === 10 && text.charCodeAt(index - 1) === 13), "Range splits CRLF");
  }
  return end;
}

export function validate(sample, result) {
  const { left, right } = sample;
  let a, b, rejection;
  if (left.length > byteLimit || right.length > byteLimit) {
    rejection = "oversize";
  } else {
    try {
      a = decoder.decode(left);
      b = decoder.decode(right);
    } catch {
      rejection = "invalidUTF8";
    }
  }
  if (rejection) {
    requireCheck(result === null, "Invalid input accepted");
    return rejection;
  }
  requireCheck(result !== null, "Valid input rejected");
  const { edits, grouped } = result.report;
  let x = 0, y = 0, line = 1;
  for (const edit of edits) {
    const endX = spanEnd(a, x, edit.original);
    const endY = spanEnd(b, y, edit.revision);
    const common = a.slice(x, edit.original.offset);
    requireCheck(common === b.slice(y, edit.revision.offset), "Different untouched text before edit");
    requireCheck(edit.original.length || edit.revision.length, "Empty edit");
    line += lineBreaks(common);
    requireCheck(edit.line === line, "Starting line does not match the original text");
    line += lineBreaks(a.slice(edit.original.offset, endX));
    x = endX;
    y = endY;
  }
  requireCheck(a.slice(x) === b.slice(y), "Different untouched tail");
  requireCheck(a !== b || !edits.length, "Identical input produced edits");
  const destinations = new Set();
  let previous = -1;
  for (const [from, to] of result.moves) {
    const flags = edits[from]?.flags;
    requireCheck(!grouped && from !== to && from > previous && !destinations.has(to)
      && (flags?.length === 0 || isDeepStrictEqual(flags, ["number"]))
      && isDeepStrictEqual(flags, edits[to]?.flags), "Invalid move IDs");
    previous = from;
    destinations.add(to);
  }
  for (const [from] of result.moves) requireCheck(destinations.has(from), "Incomplete move IDs");
  // Small semantic controls catch a shared regression in both Swift builds.
  if (sample.group === "written-clock") {
    requireCheck(edits.some(e => e.flags.includes("number")), "Written time lost its number cue");
  } else if (sample.group === "clock-words") {
    requireCheck(!result.report.flagged, "Ordinary words became clock values");
  } else if (sample.group === "list-move") {
    requireCheck(isDeepStrictEqual(result.moves, [[0, 2], [1, 0], [2, 1]]), "List permutation changed");
  } else if (sample.group === "timed-move") {
    requireCheck(isDeepStrictEqual(result.moves, [[0, 1], [1, 2], [2, 0]]), "Schedule permutation changed");
  } else if (sample.group === "mixed-move") {
    requireCheck(isDeepStrictEqual(result.moves, [[0, 1], [1, 2], [2, 0]]) &&
      result.report.flagged === 3 && edits.every(edit => isDeepStrictEqual(edit.flags, ["number"])),
      "The complete cycle must follow the numbered task");
  } else if (sample.group === "ambiguous-move") {
    requireCheck(!result.moves.length, "Ambiguous tasks produced a confident move");
  } else if (sample.group === "link-slice" || sample.group === "long-link") {
    // Each fixed pair has one changed HTTPS address. All digits are in
    // that address, including escaped spaces and non-ASCII numerals.
    const expected = /\p{Decimal_Number}/u.test(a) ? ["number", "link"] : ["link"];
    const marked = edits.filter(edit => edit.flags.length);
    // These fixtures have known tails. Splitting on whitespace would
    // lose the space joined to a prepending character inside one URL.
    const [leftTail, rightTail] = sample.group === "link-slice" ? ["。说明", "。说明"] : [" today", " tomorrow"];
    const entire = (text, range, tail) => range.offset === text.search(/https:\/\//i)
      && text.slice(range.offset + range.length) === tail;
    requireCheck(marked.length === 1 && isDeepStrictEqual(marked[0].flags, expected)
      && entire(a, marked[0].original, leftTail) && entire(b, marked[0].revision, rightTail),
      "Changed address has the wrong link cue");
  } else if (sample.group === "currency-prefix") {
    requireCheck(edits.length === 26 && edits.every((edit, i) => edit.line === i + 1
      && edit.flags.includes("number")), "Currency probe skipped a price");
  }
  return null;
}

// These fixtures can group all eight price characters or just the two
// changed cents, depending on the build host's currency list.
export function currencyHint(entry, native, embedded) {
  if (entry?.group !== "currency-prefix") return "";
  const a = native?.report?.edits, b = embedded?.report?.edits;
  if (!Array.isArray(a) || !Array.isArray(b) || a.length !== b.length) return "";
  const row = a.findIndex((edit, i) => !isDeepStrictEqual(edit, b[i]));
  if (row < 0 || a[row]?.line !== row + 1 || b[row]?.line !== row + 1) return "";
  const lengths = [a[row].original?.length, b[row].original?.length];
  if (!lengths.includes(2) || !lengths.includes(8)) return "";
  const code = entry.left.toString("utf8").split("\n")[row]?.slice(0, 3);
  return /^[A-Z]{3}$/.test(code)
    ? ". Check whether Locale.Currency.isoCurrencies includes " + code + " on both build hosts." : "";
}

// The small worker sample calls only the trusted project source. The HTML
// contributes its compressed payload and expected length, never JavaScript.
export async function workerResult(offlineEngine, payload, left, right, mode) {
  let attempts = 0;
  const messages = [];
  const worker = {
    postMessage(value) {
      if (value instanceof WebAssembly.Module) {
        attempts++;
        if (mode === "blocked") throw new DOMException("Unavailable", "DataCloneError");
      }
      messages.push(structuredClone(value));
    }
  };
  offlineEngine(worker);
  if (mode !== "recover") {
    const data = mode === "reuse" ? structuredClone(payload) : { ...payload, prepare: true };
    await worker.onmessage({ data });
    requireCheck(!messages.length && typeof worker.onmessage === "function", "Preparation consumed a job");
  }
  const share = mode === "prepare" || mode === "blocked";
  const job = worker.onmessage({ data: { left, right, share } });
  if (mode === "recover") {
    // The browser dropped a module in transit. No second copy of the drafts.
    requireCheck(messages.length === 1 && messages.pop() === "bundle", "Missing fallback request");
    await worker.onmessage({ data: payload });
  }
  await job;
  const result = messages.pop();
  requireCheck(result !== undefined && worker.onmessage == null, "Unexpected worker lifecycle");
  requireCheck(attempts === Number(share && result !== null), "Unexpected code handoff");
  if (attempts && mode === "prepare") {
    requireCheck(messages.shift() instanceof WebAssembly.Module, "Expected a compiled program");
  }
  requireCheck(!messages.length, "Unexpected worker messages");
  return result;
}
