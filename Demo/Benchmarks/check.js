// Injected by make check-demo into a fresh offscreen WebKit view. Never published on Pages.
async function checkPage(language, dark, step) {
  "use strict";
  const id = key => document.getElementById(key);
  const click = key => id(key).click();
  const active = () => document.querySelector(".choice[aria-pressed=true]");
  const press = (key, value) => {
    id(key).value = value;
    id(key).dispatchEvent(new Event(key === "query" ? "input" : "change"));
  };
  const check = (ok, note) => { if (!ok) throw new Error(note); };
  const inView = key => {
    const node = id(key), rect = node.getBoundingClientRect();
    check(document.activeElement === node && rect.top >= -1 && rect.bottom <= innerHeight + 1,
          "Focus outside the viewport " + key);
  };
  const fit = () => {
    check(document.documentElement.scrollWidth <= innerWidth + 1, "Page is wider than the viewport");
    for (const node of document.querySelectorAll("button, a[href], label, select, input, th, td, .amount, h2, svg")) {
      if (!node.getClientRects().length) continue;
      const rect = node.getBoundingClientRect();
      check(rect.left >= -1 && rect.right <= innerWidth + 1 &&
        (!node.clientWidth || node.scrollWidth <= node.clientWidth + 2),
        "Clipped " + (node.id || node.textContent.slice(0, 32)));
    }
  };
  if (document.documentElement.lang !== language) click("lang");
  check(document.documentElement.lang === language && !id("app").hidden, "Wrong language");
  check(matchMedia("(prefers-color-scheme: dark)").matches === dark, "Wrong color scheme");
  const prefix = language === "en" ? "#en/" : "#zh/";
  click("reset");
  check(active().id === "row-core-review_link_unicode_start-120045", "Initial task");
  check(id("secondary").textContent.includes("7.37×"), "Paired median");
  const links = Array.from(id("related").children, item => item.getAttribute("href"));
  const pipe = "pipe-cli_review_link_unicode_start-240100";
  check(links.includes(prefix + pipe), "Missing CLI comparison");
  fit();
  click("samples-link");
  inView("records-title");
  check(id("records").querySelectorAll("tbody tr").length === 5, "Five rounds");
  fit();
  click("close");
  check(id("readings").hidden, "Close readings");
  inView("samples-link");
  press("section", "preview");
  click("samples-link");
  inView("records-title");
  check(id("records").querySelectorAll("tbody tr").length === 18, "Two tables, nine trials each");
  fit();
  click("close");
  if (step === "large") {
    press("query", "preview-selected_middle-262144");
    active().click();
    inView("case-title");
    click("samples-link");
    inView("records-title");
    click("close");
    inView("samples-link");
    click("to-list");
    inView(active().id);
    return;
  }
  click("reset");
  press("query", "not-a-measurement");
  check(!id("empty").hidden && id("detail").hidden && !location.href.includes("not-a-measurement"),
        "Missing result or exposed query");
  for (const query of ["混合数字", "mixed-digit", "join_mixed_digits"]) {
    press("query", query);
    check(id("list").children.length === 3, "Search by name or ID");
  }
  press("query", "core-unique_500k-4000000");
  check(id("secondary").textContent.includes("24.2 → 24.2 MiB"), "Peak rounding");
  press("query", "core-clean_mixed_ready");
  const values = active().querySelectorAll(".amount");
  check(values[0].textContent !== values[1].textContent, "Distinct medians rounded to equality");
  click("reset");
  press("order", "high");
  check(active().querySelector(".slower"), "Sort by largest increase");
  click("next");
  check(document.activeElement === id("list").firstElementChild, "Move focus on pagination");
  click("prev");
  click("reset");
  location.hash = prefix + pipe;
  for (let i = 0; i < 50 && active().id !== "row-" + pipe; i++) {
    await new Promise(resolve => setTimeout(resolve, 10));
  }
  check(active().id === "row-" + pipe && id("secondary").textContent.includes("3.17×"), "Direct case link");
  click("lang");
  check(id("metric-link").getAttribute("href") === (language === "en" ? "#zh/" : "#en/") + pipe,
        "Keep the task when switching languages");
  click("lang");

  // A burst must settle on the last selection without leaking search text.
  click("reset");
  const burst = () => {
    const rows = id("list").children;
    for (let i = 0; i < 27; i++) {
      const row = rows[i % rows.length];
      row.click();
      check(id("metric-link").getAttribute("href") === prefix + row.id.slice(4), "Stale share link");
    }
    return id("metric-link").getAttribute("href");
  };
  const last = burst();
  for (let i = 0; i < 40 && location.hash !== last; i++) {
    await new Promise(resolve => setTimeout(resolve, 25));
  }
  check(location.hash === last, "Missing final address");
  burst();
  // Navigate to a different page so the fragment must change.
  const elsewhere = "preview-selected_middle-262144";
  const before = location.hash;
  location.hash = prefix + elsewhere;
  await new Promise(resolve => setTimeout(resolve, 500));
  check(location.hash === prefix + elsewhere && active().id === "row-" + elsewhere,
        "Navigation was overwritten " + [before, location.hash, active().id]);
  burst();
  press("query", "private-filter");
  await new Promise(resolve => setTimeout(resolve, 500));
  check(location.hash === prefix.slice(0, -1) && !location.href.includes("private-filter"),
        "Stale case or exposed search");
}
