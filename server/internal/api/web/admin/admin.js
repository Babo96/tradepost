"use strict";

/* TradePost admin console. Read-only endpoints behind a bearer token.
   The token is kept in localStorage because this page is served statically. */

const $ = (selector, root = document) => root.querySelector(selector);

const TOKEN_KEY = "tradepost-admin-token";

const CLASS_NAMES = {
  0: "Consumable", 1: "Container", 2: "Weapon", 3: "Gem",
  4: "Armor", 5: "Reagent", 6: "Projectile", 7: "Trade Goods",
  8: "Generic", 9: "Recipe", 11: "Quiver", 12: "Quest",
  13: "Key", 15: "Miscellaneous", 16: "Glyph", 17: "Battle Pet",
  18: "WoW Token",
};

const SUBCLASSES = {
  0: {
    0: "Explosives", 1: "Potions", 2: "Elixirs", 3: "Flasks",
    4: "Scrolls", 5: "Food & Drink", 6: "Permanent", 7: "Bandages",
    8: "Other", 14: "Device", 15: "Temporary",
  },
  1: {
    0: "Bag", 1: "Soul Bag", 2: "Herb Bag", 3: "Enchanting Bag",
    4: "Engineering Bag", 5: "Gem Bag", 6: "Mining Bag",
    7: "Leatherworking Bag", 8: "Inscription Bag", 9: "Tackle Box",
    10: "Cooking Bag", 11: "Reagent Bag",
  },
  2: {
    0: "One-Hand Axe", 1: "Two-Hand Axe", 2: "Bow", 3: "Gun",
    4: "One-Hand Mace", 5: "Two-Hand Mace", 6: "Polearm",
    7: "One-Hand Sword", 8: "Two-Hand Sword", 10: "Staff",
    13: "Fist Weapon", 14: "Miscellaneous", 15: "Dagger",
    16: "Thrown", 17: "Spear", 18: "Crossbow", 19: "Wand",
    20: "Fishing Pole",
  },
  4: {
    0: "Miscellaneous", 1: "Cloth", 2: "Leather", 3: "Mail",
    4: "Plate", 5: "Buckler", 6: "Shield", 7: "Libram",
    8: "Idol", 9: "Totem", 10: "Sigil",
  },
  5: { 0: "Reagent" },
  6: { 2: "Arrow", 3: "Bullet" },
  7: {
    0: "Trade Goods", 1: "Parts", 2: "Explosives", 3: "Devices",
    4: "Jewelcrafting", 5: "Cloth", 6: "Leather", 7: "Metal & Stone",
    8: "Cooking", 9: "Herb", 10: "Elemental", 11: "Other",
    12: "Enchanting", 16: "Inscription",
  },
  9: {
    0: "Book", 1: "Leatherworking", 2: "Tailoring", 3: "Engineering",
    4: "Blacksmithing", 5: "Cooking", 6: "Alchemy", 7: "First Aid",
    8: "Enchanting", 9: "Fishing", 10: "Jewelcrafting", 11: "Inscription",
  },
  11: { 2: "Quiver", 3: "Ammo Pouch" },
  12: { 0: "Quest" },
  13: { 0: "Key", 1: "Lockpick" },
  15: {
    0: "Junk", 1: "Reagent", 2: "Pet", 3: "Holiday", 4: "Other",
    5: "Mount", 6: "Mount Equipment",
  },
};

const state = {
  token: localStorage.getItem(TOKEN_KEY) || "",
  market: localStorage.getItem("tradepost-market") || "",
  loading: false,
  request: 0,
};

function el(tag, className, text) {
  const node = document.createElement(tag);
  if (className) node.className = className;
  if (text !== undefined && text !== null) node.textContent = text;
  return node;
}

function toNum(value) {
  if (value === null || value === undefined || value === "") return null;
  const number = typeof value === "number" ? value : Number(value);
  return Number.isFinite(number) ? number : null;
}

function count(value) {
  const number = toNum(value);
  return number === null ? 0 : Math.max(0, Math.floor(number));
}

function fmt(value) {
  return count(value).toLocaleString("en-GB");
}

function stringList(value) {
  if (!Array.isArray(value)) return [];
  return value
    .map((item) => (item === null || item === undefined ? "" : String(item).trim()))
    .filter(Boolean);
}

function fmtStamp(seconds) {
  const stamp = toNum(seconds);
  if (!stamp || stamp <= 0) return "—";
  const date = new Date(stamp * 1000);
  if (Number.isNaN(date.getTime())) return "—";
  return date.toLocaleString([], {
    month: "short", day: "numeric", hour: "2-digit", minute: "2-digit",
  });
}

function fmtFull(seconds) {
  const stamp = toNum(seconds);
  if (!stamp || stamp <= 0) return "";
  const date = new Date(stamp * 1000);
  return Number.isNaN(date.getTime()) ? "" : date.toLocaleString();
}

function ageText(stamp) {
  const seconds = toNum(stamp);
  if (!seconds || seconds <= 0) return "Never";
  const diff = Math.max(0, Math.floor(Date.now() / 1000 - seconds));
  if (diff < 60) return "just now";
  if (diff < 3600) return `${Math.floor(diff / 60)}m ago`;
  if (diff < 86400) return `${Math.floor(diff / 3600)}h ago`;
  return `${Math.floor(diff / 86400)}d ago`;
}

function className(classID) {
  return CLASS_NAMES[String(classID)] || `Class ${count(classID)}`;
}

function subclassName(classID, subclassID) {
  const map = SUBCLASSES[String(classID)];
  if (map && map[String(subclassID)]) return map[String(subclassID)];
  return count(subclassID) === 0 ? "General" : `Subclass ${count(subclassID)}`;
}

function setState(text, kind) {
  const node = $("#page-state");
  node.textContent = text || "";
  node.hidden = !text;
  node.className = "page-state" + (kind ? ` is-${kind}` : "");
}

function showNotice(text, isError) {
  const notice = $("#notice");
  $("#notice-text").textContent = text || "";
  notice.hidden = !text;
  notice.classList.toggle("is-error", Boolean(isError));
}

function renderTokenState(kind, text) {
  const node = $("#token-state");
  node.className = "badge" + (kind ? ` ${kind}` : "");
  node.textContent = text;
}

async function adminFetch(path) {
  const response = await fetch(path, {
    headers: {
      Accept: "application/json",
      Authorization: `Bearer ${state.token}`,
    },
  });
  if (!response.ok) {
    let message = `Request failed (${response.status}).`;
    try {
      const body = await response.json();
      if (body && body.error) message = String(body.error);
    } catch (_) { /* keep the status message */ }
    const error = new Error(message);
    error.status = response.status;
    throw error;
  }
  return response.json();
}

function emptyRow(tbody, colSpan, text) {
  tbody.textContent = "";
  const row = el("tr");
  const cell = el("td", "empty-row", text);
  cell.colSpan = colSpan;
  row.append(cell);
  tbody.append(row);
}

function renderLoading(message) {
  emptyRow($("#admin-users-body"), 5, message);
  emptyRow($("#admin-coverage-body"), 6, message);
  emptyRow($("#admin-scans-body"), 5, message);
  emptyRow($("#admin-jobs-body"), 7, message);
  $("#admin-missing-ids").textContent = message;
  for (const id of [
    "#admin-items", "#admin-offers", "#admin-fresh", "#admin-stale", "#admin-units",
    "#admin-meta-items", "#admin-meta-details", "#admin-meta-stats",
    "#admin-meta-missing-details", "#admin-meta-missing-stats", "#admin-missing-count",
  ]) {
    $(id).textContent = "…";
  }
  $("#admin-users-note").textContent = "Loading…";
  $("#admin-coverage-note").textContent = "Loading…";
  $("#admin-metadata-note").textContent = "Loading…";
}

function restorePlaceholders() {
  emptyRow($("#admin-users-body"), 5, "Enter a token to load users.");
  emptyRow($("#admin-coverage-body"), 6, "Enter a token to load coverage.");
  emptyRow($("#admin-scans-body"), 5, "Enter a token to load scans.");
  emptyRow($("#admin-jobs-body"), 7, "Enter a token to load jobs.");
  $("#admin-missing-ids").textContent = "No ids loaded.";
  for (const id of [
    "#admin-items", "#admin-offers", "#admin-fresh", "#admin-stale", "#admin-units",
    "#admin-meta-items", "#admin-meta-details", "#admin-meta-stats",
    "#admin-meta-missing-details", "#admin-meta-missing-stats", "#admin-missing-count",
  ]) {
    $(id).textContent = "—";
  }
  $("#admin-users-note").textContent = "Waiting for token…";
  $("#admin-coverage-note").textContent = "Waiting for token…";
  $("#admin-metadata-note").textContent = "Waiting for token…";
  setState("", "");
  renderTokenState("", state.token ? "Stored" : "No token");
}

function renderCoverage(data) {
  const body = $("#admin-coverage-body");
  body.textContent = "";
  const totals = data && data.totals ? data.totals : {};
  const units = data && Array.isArray(data.units) ? data.units.filter(Boolean) : [];

  $("#admin-items").textContent = fmt(totals.items);
  $("#admin-offers").textContent = fmt(totals.offers);
  $("#admin-fresh").textContent = fmt(totals.fresh);
  $("#admin-stale").textContent = fmt(totals.stale);
  $("#admin-units").textContent = fmt(units.length);
  $("#admin-coverage-note").textContent =
    `${units.length} units · ${count(data && data.fresh_hours) || 24}h freshness`;

  if (!units.length) {
    emptyRow(body, 6, "No coverage units for this market.");
    return;
  }

  const fragment = document.createDocumentFragment();
  for (const unit of units) {
    const row = el("tr");
    const unitCell = document.createElement("td");
    const wrap = el("div", "unit-name");
    wrap.append(
      el("strong", "", className(unit.class_id)),
      el("span", "", subclassName(unit.class_id, unit.subclass_id)),
    );
    unitCell.append(wrap);
    row.append(unitCell);

    row.append(el("td", "num", fmt(unit.items)));
    row.append(el("td", "num", fmt(unit.offers)));
    row.append(el("td", "num", fmt(unit.fresh)));
    row.append(el("td", "num", fmt(unit.stale)));

    const scanned = el("td", "num", fmtStamp(unit.last_scan));
    const full = fmtFull(unit.last_scan);
    if (full) scanned.title = `${full} · ${ageText(unit.last_scan)}`;
    row.append(scanned);
    fragment.append(row);
  }
  body.append(fragment);
}

function renderMetadata(data) {
  const meta = data && typeof data === "object" ? data : {};
  $("#admin-meta-items").textContent = fmt(meta.items);
  $("#admin-meta-details").textContent = fmt(meta.details);
  $("#admin-meta-stats").textContent = fmt(meta.with_stats);
  $("#admin-meta-missing-details").textContent = fmt(meta.missing_details);
  $("#admin-meta-missing-stats").textContent = fmt(meta.missing_stats);

  const ids = Array.isArray(meta.missing_detail_ids)
    ? meta.missing_detail_ids.map(count).filter((id) => id > 0)
    : [];
  $("#admin-missing-count").textContent =
    ids.length ? `${ids.length} shown` : "none";
  $("#admin-metadata-note").textContent =
    `${fmt(meta.details)} details · ${fmt(meta.with_stats)} with stats`;

  const list = $("#admin-missing-ids");
  list.textContent = "";
  if (!ids.length) {
    list.textContent = "No missing detail ids.";
    return;
  }
  const fragment = document.createDocumentFragment();
  for (const id of ids) {
    fragment.append(el("span", "id-chip", String(id)));
  }
  list.append(fragment);
}

function renderScans(rows) {
  const body = $("#admin-scans-body");
  body.textContent = "";
  const scans = Array.isArray(rows) ? rows.filter(Boolean) : [];
  if (!scans.length) {
    emptyRow(body, 5, "No scans yet.");
    return;
  }
  const fragment = document.createDocumentFragment();
  for (const scan of scans) {
    const row = el("tr");
    const scanned = el("td", "mono", fmtStamp(scan.scanned_at));
    const full = fmtFull(scan.scanned_at);
    if (full) scanned.title = `${full} · ${ageText(scan.scanned_at)}`;
    row.append(scanned);
    row.append(el("td", "mono", scan.market || "—"));
    const client = el("td", "client", scan.client_id || "—");
    if (scan.client_id) client.title = String(scan.client_id);
    row.append(client);
    row.append(el("td", "num", fmt(scan.items)));
    row.append(el("td", "mono", scan.client_version || "—"));
    fragment.append(row);
  }
  body.append(fragment);
}

function usersNote(total) {
  return `${fmt(total)} user${total === 1 ? "" : "s"} · newest scan first`;
}

function renderUsers(rows) {
  const body = $("#admin-users-body");
  body.textContent = "";
  const users = Array.isArray(rows) ? rows.filter(Boolean) : [];
  users.sort((a, b) => {
    const scanDiff = count(b && b.last_scan) - count(a && a.last_scan);
    if (scanDiff) return scanDiff;
    const seenDiff = count(b && b.last_seen) - count(a && a.last_seen);
    if (seenDiff) return seenDiff;
    return String((a && a.id) || "").localeCompare(String((b && b.id) || ""));
  });
  $("#admin-users-note").textContent = usersNote(users.length);
  if (!users.length) {
    emptyRow(body, 5, "No users yet.");
    return;
  }

  const fragment = document.createDocumentFragment();
  for (const user of users) {
    const row = el("tr");

    const id = user.id === null || user.id === undefined ? "" : String(user.id);
    const idCell = el("td", "user-id" + (id ? "" : " is-empty"), id || "—");
    if (id) idCell.title = id;
    row.append(idCell);

    const characters = stringList(user.characters);
    const charsCell = el("td");
    if (characters.length) {
      const list = el("div", "char-list");
      for (const name of characters) {
        const chip = el("span", "char-chip", name);
        chip.title = name;
        list.append(chip);
      }
      charsCell.append(list);
    } else {
      charsCell.append(el("span", "is-empty", "—"));
    }
    row.append(charsCell);

    const servers = stringList(user.servers);
    const markets = stringList(user.markets);
    const serverCell = el("td");
    if (servers.length || markets.length) {
      const stack = el("div", "server-stack");
      if (servers.length) {
        const serverList = el("div", "server-list");
        for (const server of servers) serverList.append(el("span", "server-chip", server));
        stack.append(serverList);
      }
      if (markets.length) {
        const marketList = el("div", "market-list" + (servers.length ? " is-secondary" : ""));
        marketList.title = "Scan market";
        for (const market of markets) marketList.append(el("span", "market-chip", market));
        stack.append(marketList);
      }
      serverCell.append(stack);
    } else {
      serverCell.append(el("span", "is-empty", "—"));
    }
    row.append(serverCell);

    const scans = count(user.scans);
    const scansCell = el("td", "num user-scans" + (scans === 0 ? " is-empty" : ""), fmt(scans));
    row.append(scansCell);

    const last = el("td", "user-last-scan", fmtStamp(user.last_scan));
    const full = fmtFull(user.last_scan);
    if (full) {
      last.title = `${full} · ${ageText(user.last_scan)}`;
    } else {
      last.classList.add("is-empty");
      last.title = "Never";
    }
    row.append(last);

    fragment.append(row);
  }
  body.append(fragment);
}

function jobStatusClass(status) {
  const value = String(status || "").toLowerCase();
  if (value === "done" || value === "complete" || value === "succeeded" || value === "ok") {
    return "status-done";
  }
  if (value === "failed" || value === "error") return "status-failed";
  return "status-wait";
}

function renderJobs(rows) {
  const body = $("#admin-jobs-body");
  body.textContent = "";
  const jobs = Array.isArray(rows) ? rows.filter(Boolean) : [];
  if (!jobs.length) {
    emptyRow(body, 7, "No ingest jobs yet.");
    return;
  }
  const fragment = document.createDocumentFragment();
  for (const job of jobs) {
    const row = el("tr");
    row.append(el("td", "num", fmt(job.id)));
    row.append(el("td", jobStatusClass(job.status), job.status || "—"));
    row.append(el("td", "mono", job.market || "—"));
    const client = el("td", "client", job.client_id || "—");
    if (job.client_id) client.title = String(job.client_id);
    row.append(client);
    row.append(el("td", "num", fmt(job.attempts)));
    const created = el("td", "mono", fmtStamp(job.created_at));
    const full = fmtFull(job.created_at);
    if (full) created.title = full;
    row.append(created);
    const error = el("td", "error-cell" + (job.error ? "" : " is-empty"),
      job.error ? String(job.error) : "—");
    if (job.error) error.title = String(job.error);
    row.append(error);
    fragment.append(row);
  }
  body.append(fragment);
}

function renderSectionError(kind, message) {
  if (kind === "coverage") {
    emptyRow($("#admin-coverage-body"), 6, message);
    for (const id of ["#admin-items", "#admin-offers", "#admin-fresh", "#admin-stale", "#admin-units"]) {
      $(id).textContent = "—";
    }
    $("#admin-coverage-note").textContent = "Failed";
  } else if (kind === "metadata") {
    $("#admin-missing-ids").textContent = message;
    for (const id of [
      "#admin-meta-items", "#admin-meta-details", "#admin-meta-stats",
      "#admin-meta-missing-details", "#admin-meta-missing-stats", "#admin-missing-count",
    ]) {
      $(id).textContent = "—";
    }
    $("#admin-metadata-note").textContent = "Failed";
  } else if (kind === "scans") {
    emptyRow($("#admin-scans-body"), 5, message);
  } else if (kind === "jobs") {
    emptyRow($("#admin-jobs-body"), 7, message);
  } else {
    emptyRow($("#admin-users-body"), 5, message);
    $("#admin-users-note").textContent = "Failed";
  }
}

function renderUnauthorized() {
  const message = "Token rejected (401). Enter a valid admin token.";
  emptyRow($("#admin-users-body"), 5, message);
  emptyRow($("#admin-coverage-body"), 6, message);
  emptyRow($("#admin-scans-body"), 5, message);
  emptyRow($("#admin-jobs-body"), 7, message);
  $("#admin-missing-ids").textContent = message;
  for (const id of [
    "#admin-items", "#admin-offers", "#admin-fresh", "#admin-stale", "#admin-units",
    "#admin-meta-items", "#admin-meta-details", "#admin-meta-stats",
    "#admin-meta-missing-details", "#admin-meta-missing-stats", "#admin-missing-count",
  ]) {
    $(id).textContent = "—";
  }
  $("#admin-users-note").textContent = "Unauthorized";
  $("#admin-coverage-note").textContent = "Unauthorized";
  $("#admin-metadata-note").textContent = "Unauthorized";
}

async function loadAll() {
  if (!state.token) {
    showNotice("Paste an admin token to load the read-only views.", false);
    renderTokenState("", "No token");
    return;
  }
  const market = state.market || "eu:pve:horde";
  const request = ++state.request;
  state.loading = true;
  showNotice("");
  setState("Loading", "");
  renderLoading("Loading…");

  const query = `market=${encodeURIComponent(market)}`;
  const results = await Promise.allSettled([
    adminFetch(`/v1/admin/coverage?${query}`),
    adminFetch(`/v1/admin/metadata?${query}`),
    adminFetch(`/v1/admin/scans?${query}&limit=20`),
    adminFetch("/v1/admin/jobs?limit=20"),
    adminFetch("/v1/admin/users"),
  ]);
  if (request !== state.request) return;
  state.loading = false;

  const unauthorized = results.find((result) =>
    result.status === "rejected" && result.reason && result.reason.status === 401);
  if (unauthorized) {
    renderUnauthorized();
    renderTokenState("is-bad", "Rejected");
    setState("Token rejected", "error");
    showNotice("Token rejected (401). Check the value of TRADEPOST_ADMIN_TOKEN or clear the stored token.", true);
    return;
  }

  renderTokenState("is-ok", "Active");
  setState("Read only", "live");

  const [coverage, metadata, scans, jobs, users] = results;
  let failures = 0;
  if (coverage.status === "fulfilled") renderCoverage(coverage.value);
  else { failures++; renderSectionError("coverage", coverage.reason.message || "Couldn't load coverage."); }

  if (metadata.status === "fulfilled") renderMetadata(metadata.value);
  else { failures++; renderSectionError("metadata", metadata.reason.message || "Couldn't load metadata."); }

  if (scans.status === "fulfilled") renderScans(scans.value);
  else { failures++; renderSectionError("scans", scans.reason.message || "Couldn't load scans."); }

  if (jobs.status === "fulfilled") renderJobs(jobs.value);
  else { failures++; renderSectionError("jobs", jobs.reason.message || "Couldn't load jobs."); }

  if (users.status === "fulfilled") renderUsers(users.value);
  else { failures++; renderSectionError("users", users.reason.message || "Couldn't load users."); }

  if (failures) {
    setState("Load failed", "error");
    showNotice(`${failures} admin view${failures === 1 ? "" : "s"} failed to load. Some tables may be incomplete.`, true);
  } else {
    showNotice("");
  }
}

async function loadMeta() {
  const select = $("#market");
  let markets = [];
  try {
    const response = await fetch("/v1/meta", { headers: { Accept: "application/json" } });
    if (response.ok) {
      const data = await response.json();
      if (Array.isArray(data)) {
        markets = data.filter((entry) => entry && typeof entry.market === "string" && entry.market);
      }
    }
  } catch (_) { /* keep the stored market */ }

  select.textContent = "";
  if (!markets.length) {
    const market = state.market || "eu:pve:horde";
    state.market = market;
    const option = document.createElement("option");
    option.value = market;
    option.textContent = market;
    select.append(option);
    select.value = market;
    return;
  }
  for (const entry of markets) {
    const option = document.createElement("option");
    option.value = entry.market;
    option.textContent = entry.market;
    select.append(option);
  }
  if (!markets.some((entry) => entry.market === state.market)) {
    const preferred = markets.find((entry) => entry.market === "eu:pve:horde")
      || markets[0];
    state.market = preferred.market;
  }
  select.value = state.market;
  localStorage.setItem("tradepost-market", state.market);
}

function boot() {
  const input = $("#admin-token");
  input.value = state.token;
  renderTokenState("", state.token ? "Stored" : "No token");

  $("#token-toggle").addEventListener("click", () => {
    const show = input.type === "password";
    input.type = show ? "text" : "password";
    $("#token-toggle").textContent = show ? "Hide" : "Show";
    input.focus();
  });

  const saveToken = () => {
    const value = input.value.trim();
    if (!value) {
      showNotice("Paste an admin token first.", true);
      renderTokenState("is-bad", "Empty");
      return;
    }
    state.token = value;
    localStorage.setItem(TOKEN_KEY, value);
    renderTokenState("", "Stored");
    loadAll();
  };

  $("#token-save").addEventListener("click", saveToken);
  input.addEventListener("keydown", (event) => {
    if (event.key !== "Enter") return;
    event.preventDefault();
    saveToken();
  });

  $("#token-clear").addEventListener("click", () => {
    state.token = "";
    input.value = "";
    input.type = "password";
    $("#token-toggle").textContent = "Show";
    localStorage.removeItem(TOKEN_KEY);
    showNotice("");
    restorePlaceholders();
  });

  $("#notice-retry").addEventListener("click", () => {
    if (!state.loading) loadAll();
  });

  $("#market").addEventListener("change", (event) => {
    const market = event.target.value;
    if (!market || market === state.market) return;
    state.market = market;
    localStorage.setItem("tradepost-market", market);
    if (state.token && !state.loading) loadAll();
  });

  loadMeta()
    .catch(() => {})
    .finally(() => {
      if (state.token) loadAll();
      else setState("", "");
    });
}

boot();
