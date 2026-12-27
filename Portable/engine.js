// Serialized verbatim into a blob worker. This function has no dependencies on
// page variables. Prepare with this file's program bytes or its compiled module.
function offlineEngine(worker) {
  "use strict";
  const limit = 128 * 1024;

  function require(ok) {
    if (!ok) throw new Error("Invalid comparison");
  }

  async function unpack(encoded, byteLength) {
    require(encoded.length < 6 * 1024 * 1024 && byteLength > 0 && byteLength <= 8 * 1024 * 1024);
    let packed;
    if (Uint8Array.fromBase64) {
      packed = Uint8Array.fromBase64(encoded);
    } else {
      const binary = atob(encoded);
      packed = new Uint8Array(binary.length);
      for (let i = 0; i < binary.length; i++) packed[i] = binary.charCodeAt(i);
    }

    // Stop at the compiled size even if the file was truncated or damaged.
    // WebKit restricts reading a worker Blob in some local file contexts.
    // Feed the in-memory bytes directly into the platform decompressor.
    const compressed = new ReadableStream({
      start(stream) {
        stream.enqueue(packed);
        stream.close();
      }
    });
    const reader = compressed.pipeThrough(new DecompressionStream("gzip")).getReader();
    const bytes = new Uint8Array(byteLength);
    let used = 0;
    for (;;) {
      const { done, value } = await reader.read();
      if (done) break;
      bytes.set(value, used);
      used += value.byteLength;
    }
    require(used === byteLength);
    return bytes;
  }

  function instantiate(module) {
    let wasm;
    // The Swift runtime links these functions even though comparison only
    // needs an empty environment and randomness for native hash tables.
    const denied = () => { throw new Error("Unavailable system call"); };
    const imports = Object.assign(Object.create(null), {
      args_get: denied, args_sizes_get: denied, environ_get: denied,
      clock_res_get: denied, clock_time_get: denied, fd_close: denied,
      fd_fdstat_get: denied, fd_prestat_get: denied, fd_prestat_dir_name: denied,
      fd_read: denied, fd_seek: denied, fd_write: denied, path_open: denied,
      poll_oneoff: denied, proc_exit: denied,
      environ_sizes_get(count, size) {
        const memory = new DataView(wasm.memory.buffer);
        memory.setUint32(count, 0, true);
        memory.setUint32(size, 0, true);
        return 0;
      },
      random_get(address, size) {
        crypto.getRandomValues(new Uint8Array(wasm.memory.buffer, address, size));
        return 0;
      }
    });
    const system = "wasi_snapshot_preview1";
    for (const dependency of WebAssembly.Module.imports(module)) {
      require(dependency.module === system && dependency.kind === "function" && dependency.name in imports);
    }
    wasm = new WebAssembly.Instance(module, { [system]: imports }).exports;
    wasm._initialize();
    return wasm;
  }

  function compare(wasm, left, right) {
    require(left instanceof Uint8Array && right instanceof Uint8Array);
    require(left.length <= limit && right.length <= limit);
    const base = wasm.drafts();
    const buffer = new Uint8Array(wasm.memory.buffer, base, left.length + right.length);
    buffer.set(left);
    buffer.set(right, left.length);

    // Engine.swift may have grown the heap, invalidating the previous view.
    const words = wasm.compare(left.length, right.length);
    require(words >= 2 && words <= 2 + 8 * 256);
    const memory = new DataView(wasm.memory.buffer, base, 4 * words);
    const get = i => memory.getUint32(4 * i, true);
    const grouped = get(0), count = get(1), end = 2 + 6 * count;
    require(grouped <= 1 && count <= 256 && end <= words && (words - end) % 2 === 0 && words <= end + 2 * count);
    const edits = [], moves = [];
    let flagged = 0;
    for (let i = 2; i < end; i += 6) {
      const mask = get(i + 5);
      require(mask <= 3);
      const flags = [];
      if (mask & 1) flags.push("number");
      if (mask & 2) flags.push("link");
      if (mask) flagged++;
      edits.push({
        line: get(i), flags,
        original: { offset: get(i + 1), length: get(i + 2) },
        revision: { offset: get(i + 3), length: get(i + 4) }
      });
    }
    for (let i = end; i < words; i += 2) moves.push([get(i), get(i + 1)]);
    return { report: { unit: "utf16", grouped: !!grouped, flagged, edits }, moves };
  }

  async function compile({ encoded, byteLength }) {
    return WebAssembly.compile(await unpack(encoded, byteLength));
  }

  // An optional module can fail to deserialize after postMessage succeeded.
  // Ask for this file's own bytes without sending the drafts a second time.
  function recover() {
    return new Promise(resolve => {
      worker.onmessage = ({ data }) => {
        worker.onmessage = null;
        resolve(compile(data));
      };
      worker.postMessage("bundle");
    });
  }

  // A compiled module has seen no text. Each worker accepts exactly one
  // comparison request and can never reuse memory from an earlier pair.
  let prepared;
  worker.onmessage = async ({ data }) => {
    if (data instanceof WebAssembly.Module) {
      prepared ??= data;
      return;
    }
    if (data?.prepare === true) {
      prepared ??= compile(data).catch(() => null);
      return;
    }
    worker.onmessage = null;
    try {
      const module = await (prepared ?? recover());
      const result = compare(instantiate(module), data.left, data.right);
      if (data.share === true) {
        // Keep this optional message separate. Browsers can reject module cloning.
        try { worker.postMessage(module); } catch {}
      }
      worker.postMessage(result);
    } catch {
      // Errors may include private file paths on some engines.
      worker.postMessage(null);
    }
  };
}
