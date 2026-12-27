// Every pair is synthetic. An index and seed produce the same bytes even
// when rerunning just one case, without a stored corpus or user documents.
import { byteLimit } from "./runtime.mjs";

const breaks = ["\n", "\r\n", "\r", "\v", "\f", "\u0085", "\u2028", "\u2029"];
const spaces = [" ", "\t", "\u00a0", "\u202f", "　", "  ", ""];
const tasks = [
  "Plan", "Build", "Publish", "Audit", "Archive", "Deploy", "Check", "Review",
  "预演", "交付", "整理", "复核", "Résumé", "Réunion", "開発", "試験"
];
const forms = [
  ["e\u0301", "é"], ["A\u030A", "Å"], ["\u212B", "A\u030A"],
  ["a\u0301\u0327", "a\u0327\u0301"], ["가", "\u1100\u1161"],
  ["👩🏽‍💻", "👩🏻‍💻"], ["👨‍👩‍👧‍👦", "👩‍👩‍👧"], ["🧑‍🚀", "🧑‍🔬"],
  ["🇨🇦", "🇨🇳"], ["🇳🇱🇯🇵", "🇯🇵🇳🇱"], ["1️⃣", "2️⃣"], ["☀️", "☀︎"],
  ["क्ष", "क्‍ष"], ["نَصّ", "نَص"], ["שָׁלוֹם", "שלום"], ["ภาษาไทย", "ไทย"],
  ["𠀀汉字", "𠀁漢字"], ["𠮷\u{E0100}", "吉"], ["数字１", "数字２"],
  ["٣٫٥", "٤٫١"], ["₹१२", "₹२०"], ["𝟟", "𝟠"], ["\u{10D40}", "\u{10D41}"],
  ["\u{11F50}", "\u{11F53}"], ["\u{1E4F0}", "\u{1E4F1}"],
  ["\uFEFF", ""], ["\u0000", " "], ["\u200D", "\u200C"], ["\u202E", "\u2069"],
  ["\u0301", "\u0300"], ["\u034F", ""], ["\uFFFF", "\u{10FFFF}"]
];
const fragments = [
  "draft", "issue", "Q4", "周会", "说明", "第", "章", "件", "项", "🗓️", "✓", "東京",
  "naïve", "дата", "δείγμα", "مرحلة", "항목", "Ελλάδα", "🫶🏿", "②", "🧭",
  "a", "ab", "A", "v2", "x86", "@team", "UTC", "0", "-12.5", "12:00", "USD",
  "https://docs.example/文", "[x]", "（注）", "<b>", "&amp;", "[", "]", "_", "/",
  "。", "，", ",", "!", ":", ":", "·", "-", "…", "—", ...breaks, ...spaces, ...forms.flat()
];
const currencies = [
  "USD", "EUR", "JPY", "CNY", "TWD", "AUD", "KES", "CHF", "INR", "NOK", "NZD", "GBP",
  "ZWL", "ZWG", "XTS", "XXX", "CNH", "SLE", "VED", "BOV", "XAU", "XDR", "ZZZ", "ABC",
  "€", "$", "US$", "￥", "¥", "₽", "₹", "£", "฿", "₩"
];

function fixedByteString(size, token) {
  const width = Buffer.byteLength(token);
  return token.repeat(Math.floor(size / width)) + "x".repeat(size % width);
}

function rowText(items, separator = "\n", style = ". ", start = 1) {
  return items.map((item, index) => {
    const label = style === "time"
      ? String(index + 6).padStart(2, "0") + ":00 "
      : String(index + start) + style;
    return label + item;
  }).join(separator);
}

const fixed = [];
function add(group, pair, worker = false) {
  fixed.push({ group, pair, worker });
}

add("empty", ["", ""], true);
add("insertion", ["", "🧪 check\n第二行"], true);
add("deletion", ["\0e\u0301\r\n🦋", ""]);
add("identity", ["\uFEFFa\0\té🫐\r\n", "\uFEFFa\0\té🫐\r\n"]);
add("canonical", ["🎯\r\ncafe\u0301", "🎯\r\ncafé"], true);
add("written-clock", ["上午十一点五十九分出发", "下午两点一刻出发"], true);
add("written-clock", ["下午三点半（15:30）", "上午十一点三刻（11:45）"]);
add("written-clock", ["早上十點鐘在大廳", "晚上兩點零五分在大廳"]);
add("clock-words", ["下午三点心和四点钟表", "下午三点整理和四点分数"]);
add("flags", ["https://a.example/1", "https://b.example/2"], true);
add("flags", ["Order A-17, 25 kg, €3.90", "Order B-81, 30 kg, €4.25"]);
add("flags", ["HTTP://EXAMPLE.TEST/tag", "hTtPs://example.test/new"]);
add("flags", ["httpſ://x.example/ok", "https://x.example/ok"]);
add("list-move", [rowText(tasks.slice(0, 3)), rowText([tasks[1], tasks[2], tasks[0]])], true);
add("timed-move", [rowText(tasks.slice(0, 3), "\r\n", "time"),
  rowText([tasks[2], tasks[0], tasks[1]], "\r\n", "time")]);
add("ambiguous-move", ["1. Plan\n2. Plan\n3. Build", "1. Plan\n2. Build\n3. Plan"]);
add("ambiguous-move", ["1. Plan\n2. Build\n3. Ship", "1. Build\n2. Plan\n3. Plan"]);
add("mixed-move", ["1. Send 12\n2. Review\n3. Ship", "1. Ship\n2. Send 12\n3. Review"]);
add("repeated", ["start\nx\nx\nx\nx\nend", "start\nx\nz\nx\nx\nend"]);
add("truncated", ["📝\r\nA\nB\nC\nunfinished 🧑‍🚀", "📝\r\nA\nB\n"]);
for (const [a, b] of forms) add("unicode-pair", ["A" + a + "Z", "A" + b + "Z"]);
for (const newline of breaks) {
  for (const width of [0, 6, 7, 8, 9, 14, 15, 16]) {
    const edge = "p".repeat(width) + newline + " 🧭 " + newline;
    add("line-edge", [edge + "old" + newline + "7", edge + "new" + newline + "8"]);
  }
}

const malformed = [
  [0x80], [0xc0, 0xaf], [0xc1, 0x81], [0xe0, 0x80, 0x80], [0xed, 0xa0, 0x80],
  [0xed, 0xbf, 0xbf], [0xf4, 0x90, 0x80, 0x80], [0xf8], [0xfe], [0xff],
  [0xc3], [0xe2, 0x82], [0xf0, 0x9f, 0xa7], [0xe2, 0x41, 0xac]
].map(bytes => Buffer.from(bytes));
for (const invalid of malformed) {
  add("malformed", [invalid, "valid"], invalid === malformed[0]);
  add("malformed", ["valid", Buffer.concat([Buffer.from("ok"), invalid])]);
}
add("split-utf8", [Buffer.from([0xe2, 0x82]), Buffer.from([0xac])], true);
add("split-utf8", [Buffer.from([0xf0, 0x9f]), Buffer.from([0x8c, 0x9f])]);
add("split-utf8", [Buffer.from([0xc3]), Buffer.from([0xa9])]);

for (const n of [byteLimit - 1, byteLimit, byteLimit + 1]) {
  add("byte-boundary", () => [fixedByteString(n - 1, "🚀") + "A", fixedByteString(n - 1, "🚀") + "B"], n === byteLimit);
  add("byte-boundary", () => [fixedByteString(n, "漢"), ""]);
  add("byte-boundary", () => ["", fixedByteString(n, "ab\r\n")], n > byteLimit);
}
add("byte-boundary", () => ["z".repeat(byteLimit + 1), "z"]);
add("byte-boundary", () => ["z", "z".repeat(byteLimit + 1)]);
add("boundary-invalid", () => [Buffer.alloc(byteLimit, 65),
  Buffer.concat([Buffer.alloc(byteLimit - 1, 65), Buffer.from([0xe1])])]);
add("long-identity", () => ["\u0000".repeat(byteLimit), "\u0000".repeat(byteLimit)]);
add("long-sparse", () => {
  const body = fixedByteString(byteLimit - 16, "同一段 👩‍🔬\r\n");
  return ["log 19\n" + body + "\nrev A", "log 20\n" + body + "\nrev B"];
});
add("long-truncated", () => [fixedByteString(byteLimit, "ab \t😀\n"), fixedByteString(byteLimit / 2, "ab \t😀\n")]);
add("long-combining", () => ["x" + "\u0301".repeat(1024), "x" + "\u0301".repeat(1023) + "\u0300"]);
for (const n of [255, 256, 257, 511, 512, 513, 999, 1000, 1001]) {
  add("alignment-budget", () => ["red ".repeat(n), "blue ".repeat(n)]);
  add("group-boundary", () => ["a 1\n".repeat(n), "a 2\n".repeat(n)], n === 257);
}
for (const n of [511, 512, 513]) {
  const title = "\n".repeat(n - 3);
  add("task-line-boundary", [title + "1. A\n2. B\n3. C", title + "1. B\n2. C\n3. A"]);
}
for (const n of [16383, 16384, 16385]) {
  const suffix = "1. A\n2. B\n3. C";
  const prefix = "x".repeat(n - suffix.length - 1) + "\n";
  add("task-byte-boundary", [prefix + suffix, prefix + "1. B\n2. C\n3. A"]);
}
// More than 46,340 tokens can cross Int32.max for the LCS cell count.
for (const n of [46340, 46341, 62000]) {
  add("wide-token-grid", () => ["a ".repeat(n), "b ".repeat(n)]);
}
export const coreCount = fixed.length;

// The native build queries Foundation for currency codes. The Wasm build
// embeds a snapshot. A decimal-only revision distinguishes whole prices from
// serial-like tokens without shipping a second copy of any currency table.
const alphabet = "ABCDEFGHIJKLMNOPQRSTUVWXYZ";
for (const first of alphabet) {
  for (const second of alphabet) {
    const prices = amount => [...alphabet].map(last => first + second + last + amount + " fee").join("\n");
    add("currency-prefix", () => [prices("12.50"), prices("12.80")], first + second === "US");
  }
}

function* permutations(items) {
  if (!items.length) yield [];
  for (const item of items) {
    for (const rest of permutations(items.filter(x => x !== item))) yield [item, ...rest];
  }
}
const four = tasks.slice(0, 4);
for (const next of permutations(four)) {
  add("list-order", [rowText(four), rowText(next)]);
  add("schedule-order", [rowText(four, "\r\n", "time"), rowText(next, "\r\n", "time")]);
}
const writtenHours = ["一", "两", "三", "四", "五", "六", "七", "八", "九", "十", "十一", "十二"];
for (const period of ["上午", "下午", "中午", "晚上", "凌晨", "早上"]) {
  for (let h = 0; h < writtenHours.length; h++) {
    const times = hour => ["整", "零五分", "十分", "一刻", "二十一分", "半", "三刻", "五十九分"]
      .map(suffix => period + hour + "点" + suffix + "出发").join("\n");
    add("clock-hours", [times(writtenHours[h]), times(writtenHours[(h + 1) % 12])]);
  }
}
for (const n of [511, 512, 513, 1023, 1024, 1025]) {
  for (const separator of breaks) {
    const head = fixedByteString(n - Buffer.byteLength(separator), "天气🦊") + separator;
    const end = separator + fixedByteString(n - Buffer.byteLength(separator), "é🐈") + "\n";
    add("shared-edge", [head + "11" + end, head + "42" + end]);
    add("shared-edge", [head + "a\u0301 12点" + end, head + "á ３点" + end]);
  }
}
for (const n of [2047, 2048, 2049]) {
  const rest = "1. Plan\n2. Build\n3. Deploy";
  const fill = "z".repeat(n - rest.length);
  add("task-window", ["1. Plan\n2. Build\n3. Deploy" + fill, "1. Build\n2. Deploy" + fill + "\n3. Plan"]);
}
for (const pair of [
  ["Send the draft at 15:00.\r\n明天 15:00 发稿。", "Share the draft at 16:00.\r\n明天 16:00 交稿。"],
  ["明早 9:00 交文稿。", "明早 10:00 提交文稿。"],
  ["請在 9:05\u00a0發送文件。", "請在 10:30\u00a0分享文件。"],
  ["At 09:30\u202fsend the draft.", "At 0:30\u202fshare the draft."],
  ["明天 9:00 发送时间。", "明天 10:00 提交时间。"],
  ["At 15:00 send the draft.\n17:00 share the draft.", "At 16:00 share the draft.\n18:00 send the draft."]
]) {
  add("clock-action", pair);
  add("clock-action", [pair[1], pair[0]]);
}
// Exercise the switch between UTF-8 blocks and whole characters. A digit
// in the changed address must still be flagged, even near either end.
for (const token of ["讲义", "a\u0301", "🌿", "𝟟", "x>\u0301y", "a\u0600 b", "‰", "％", "%20"]) {
  add("link-slice", () => {
    const run = "notes/".repeat(640);
    const url = "hTTps://例子.test/" + run + token + "/" + run;
    return ["Read " + url + "draft。说明", "Open " + url + "final。说明"];
  });
}
for (const [start, end] of [["讲义/", ""], ["", "讲义/"], ["", "５/"]]) {
  add("long-link", () => {
    const url = "HTTPS://files.invalid/" + start + "hthx-".repeat(24000) + end;
    return ["Read " + url + "draft today", "Open " + url + "final tomorrow"];
  }, true);
}
export const fixedCount = fixed.length;

function generator(seed, id) {
  let state = (seed ^ Math.imul(id + 1, 0x9e3779b9)) >>> 0;
  const next = bound => {
    state = (state + 0x6d2b79f5) >>> 0;
    let x = Math.imul(state ^ (state >>> 15), 1 | state);
    x ^= x + Math.imul(x ^ (x >>> 7), x | 61);
    return ((x ^ (x >>> 14)) >>> 0) % bound;
  };
  const pick = items => items[next(items.length)];
  const text = n => Array.from({ length: n }, () => pick(fragments)).join("");
  const pair = (group, left, right) => ({ group, pair: [left, right] });
  const join = pick(breaks);
  const gap = pick(spaces);
  const n = 2 + next(10);
  const label = String(1 + next(999));
  const title = pick(["", "Notes ", "会议 ", "🧪 ", "📌 预告 ", "№ " + label + join, "§ "]);
  const tail = pick(["", "。", "!", " / page " + label, "（见附表）", join + "END", gap + "details"]);
  const prefix = text(next(5)), suffix = text(next(5));
  const choose = (id - fixedCount) % 12;
  if (choose === 0 || choose === 1) {
    const old = Array.from({ length: 4 + next(36) }, () => pick(fragments));
    const revised = [...old];
    for (let i = 0, changes = 1 + next(6); i < changes; i++) {
      revised.splice(next(revised.length + 1), next(4), text(next(4)));
    }
    if (choose === 1) revised.reverse();
    return pair(choose ? "reverse" : "splice", old.join(""), revised.join(""));
  }
  if (choose === 2) {
    const period = () => pick(["上午", "中午", "下午", "晚上", "早上", "凌晨", "傍晚", "AM", ""]);
    const hour = () => pick(["一", "两", "兩", "三", "六", "九", "十", "十一", "十二", "十三", "2", "３"]);
    const ending = () => pick(["半", "钟", "鐘", "整", "一刻", "三刻", "十分", "〇五分", "五十九分",
      "两分", "二十一分", "六十分", "（15:30）", "(09:15)", "心", "整理", "分数", ""]);
    const after = pick(["开门", "在大厅", "发车", "入場", "开始", "到岗", "，请准时", "。", join, ""]);
    const clock = () => title + period() + hour() + pick(["点", "點"]) + ending() + after + tail;
    return pair("han-clock", clock(), clock());
  }
  if (choose === 3 || choose === 4) {
    const items = tasks.slice();
    for (let i = items.length - 1; i > 0; i--) {
      const j = next(i + 1);
      [items[i], items[j]] = [items[j], items[i]];
    }
    items.length = n;
    if (choose === 4) {
      if (next(2)) items[1] = items[0];
      else items[n - 1] += pick([" USD 25", " 上午十点", " https://demo.example/", " 4%", " ５千克"]);
    }
    const shift = 1 + next(n - 1);
    const changed = items.slice(shift).concat(items.slice(0, shift));
    const style = pick([". ", ") ", "、", "．", "）", "time", "time"]);
    const start = 1 + next(19);
    const lead = title ? title + join : "";
    const rows = x => lead + rowText(x, join, style, start) + join + tail;
    return pair(choose === 3 ? "rotation" : "ambiguous-rotation", rows(items), rows(changed));
  }
  if (choose === 5) {
    const currency = () => pick(currencies);
    const amount = () => next(9000) + pick([".", ",", "٫"]) + String(next(100)).padStart(2, "0");
    const unit = () => pick([" kg", "℃", " °F", "% / year", " per day", "/月", "件", " km/h", "mm", ""]);
    const value = () => title + currency() + gap + amount() + unit() + " → " + amount() + gap + currency() + tail;
    return pair("money-unit", value(), value());
  }
  if (choose === 6) {
    const scheme = () => pick(["http://", "https://", "HTTPS://", "htTpS://", "httpſ://", ""]);
    const host = () => pick(["old.example", "new.example", "例子.example", "api.example:8443"]);
    const link = () => title + "[" + prefix + "](" + scheme() + host() + "/" + label + "/" + text(2)
      + "?v=" + next(100) + "&q=文#" + suffix + ")" + tail;
    return pair("link", link(), link());
  }
  if (choose === 7) {
    const [a, b] = pick(forms), [c, d] = pick(forms);
    const center = text(next(9));
    return pair("grapheme", prefix + a + center + c + suffix, prefix + b + center + d + suffix);
  }
  if (choose === 8) {
    const token = pick(["a ", "原文", "工具 ", "v2 ", "🎉", "x\ty ", "下一条" + join, "\t"]);
    const body = token.repeat(2 + next(50));
    const end = text(2);
    const before = prefix + body + end + body + suffix;
    const after = next(3) ? prefix + body + text(3) + body + suffix : prefix + body.slice(0, next(body.length));
    // A JS code-unit cut can bisect a surrogate. Transmit only scalar strings here.
    return pair("repetition", before, after.replace(/[\uD800-\uDBFF]$/, ""));
  }
  if (choose === 9) {
    const lines = Array.from({ length: 1 + next(16) }, () => text(1 + next(4)) + pick(breaks));
    const changed = lines.slice();
    changed[next(lines.length)] = text(2) + join;
    if (next(2)) changed.splice(next(lines.length), 0, pick(breaks));
    return pair("line-breaks", lines.join(""), changed.join(""));
  }
  if (choose === 10) {
    const stamp = () => "202" + next(10) + "-" + String(1 + next(12)).padStart(2, "0")
      + "-" + String(1 + next(28)).padStart(2, "0") + " " + next(24) + ":"
      + String(next(60)).padStart(2, "0") + pick([" UTC", " CET", " GMT+8", " PM", ""]);
    const note = () => title + "INV-" + label + pick(["A", "B", "-07", "/rev2"]) + gap + stamp() + tail;
    return pair("serial-calendar", note(), note());
  }
  const left = Buffer.from(prefix + " 🌍 会议 " + text(n) + suffix);
  const invalid = pick(malformed);
  const at = next(left.length + 1);
  const right = Buffer.concat([left.subarray(0, at), invalid, left.subarray(at)]);
  return next(2) ? pair("malformed-insertion", left, right) : pair("malformed-insertion", right, left);
}

export function sample(id, seed) {
  const entry = id < fixedCount ? fixed[id] : generator(seed, id);
  const [left, right] = typeof entry.pair === "function" ? entry.pair() : entry.pair;
  return { id, group: entry.group, worker: !!entry.worker, left: Buffer.from(left), right: Buffer.from(right) };
}
