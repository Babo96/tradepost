"use strict";

/* TradePost coverage. Reads /v1/coverage and explains how much of the market
   has a recent scan. All timestamps are Unix seconds. */

const $ = (selector, root = document) => root.querySelector(selector);

const FRESH_HOURS = 24;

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
  market: localStorage.getItem("tradepost-market") || "",
  data: null,
  loading: false,
  request: 0,
  lastError: "",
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

function percent(part, whole) {
  if (!whole) return null;
  return (Math.max(0, part) / whole) * 100;
}

function pctText(value) {
  if (value === null) return "—";
  if (value > 0 && value < 1) return "<1%";
  return `${Math.round(value)}%`;
}

function ageText(stamp) {
  const seconds = toNum(stamp);
  if (!seconds || seconds <= 0) return "Never";
  const diff = Math.max(0, Math.floor(Date.now() / 1000 - seconds));
  if (diff < 60) return "just now";
  if (diff < 3600) return `${Math.floor(diff / 60)}m ago`;
  if (diff < 86400) return `${Math.floor(diff / 3600)}h ago`;
  if (diff < 86400 * 30) return `${Math.floor(diff / 86400)}d ago`;
  return `${Math.floor(diff / (86400 * 30))}mo ago`;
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

async function api(path, params) {
  const url = new URL(path, window.location.origin);
  for (const [key, value] of Object.entries(params || {})) {
    if (value !== undefined && value !== null && value !== "") {
      url.searchParams.set(key, value);
    }
  }
  const response = await fetch(url, { headers: { Accept: "application/json" } });
  if (!response.ok) {
    let message = `Request failed (${response.status}).`;
    try {
      const body = await response.json();
      if (body && body.error) message = String(body.error);
    } catch (_) { /* keep the status message */ }
    throw new Error(message);
  }
  return response.json();
}

function setText(id, text) {
  const node = $(id);
  if (node) node.textContent = text;
}

function renderLoading() {
  for (const id of [
    "#total-items", "#total-offers", "#total-fresh",
    "#total-stale", "#total-details", "#total-stats",
  ]) {
    const node = $(id);
    node.textContent = "";
    node.append(el("span", "skel is-lg"));
  }
  setText("#total-fresh-sub", "scanned in 24h");
  setText("#total-stale-sub", "older than 24h");
  setText("#total-details-sub", "items with metadata");
  setText("#total-stats-sub", "items with stats");

  const ring = $("#fresh-ring");
  ring.style.setProperty("--pct", "0");
  ring.classList.remove("is-low", "is-poor");
  setText("#fresh-pct", "—");
  setText("#ring-fresh", "—");
  setText("#ring-stale", "—");
  setText("#ring-note", "Loading coverage…");

  const body = $("#coverage-body");
  body.textContent = "";
  const row = el("tr");
  const cell = el("td", "empty-row", "Loading coverage…");
  cell.colSpan = 6;
  row.append(cell);
  body.append(row);

  for (const id of ["#meta-details-value", "#meta-details-pct", "#meta-stats-value", "#meta-stats-pct"]) {
    setText(id, "—");
  }
  $("#meta-details-bar").style.width = "0%";
  $("#meta-stats-bar").style.width = "0%";
  setText("#metadata-note", "Loading metadata…");
  setText("#metadata-gaps", "Item details are name, quality and item level. Stats power the stat filters.");
}

function paintTotals(data) {
  const totals = data.totals || {};
  const metadata = data.metadata || {};
  const fresh = count(totals.fresh);
  const stale = count(totals.stale);
  const keys = fresh + stale;
  const items = count(totals.items);
  const freshPct = percent(fresh, keys);
  const stalePct = percent(stale, keys);

  setText("#total-items", fmt(items));
  setText("#total-offers", fmt(totals.offers));
  setText("#total-fresh", fmt(fresh));
  setText("#total-stale", fmt(stale));
  setText("#total-details", fmt(metadata.details));
  setText("#total-stats", fmt(metadata.with_stats));

  setText("#total-fresh-sub", freshPct === null ? "no price keys" : `${pctText(freshPct)} of keys`);
  setText("#total-stale-sub", stalePct === null ? "no price keys" : `${pctText(stalePct)} of keys`);

  const detailsPct = percent(count(metadata.details), items);
  const statsPct = percent(count(metadata.with_stats), items);
  setText("#total-details-sub", detailsPct === null ? "no items yet" : `${pctText(detailsPct)} of items`);
  setText("#total-stats-sub", statsPct === null ? "no items yet" : `${pctText(statsPct)} of items`);

  const ring = $("#fresh-ring");
  const value = freshPct === null ? 0 : Math.min(100, Math.max(0, freshPct));
  ring.style.setProperty("--pct", value.toFixed(1));
  ring.classList.toggle("is-low", freshPct !== null && freshPct < 60);
  ring.classList.toggle("is-poor", freshPct !== null && freshPct < 25);
  setText("#fresh-pct", freshPct === null ? "—" : `${Math.round(freshPct)}%`);
  setText("#ring-fresh", `${fmt(fresh)} keys`);
  setText("#ring-stale", `${fmt(stale)} keys`);
  setText("#ring-note", keys === 0
    ? "No price keys for this market yet."
    : `${fmt(keys)} price keys · 24-hour freshness window`);

  return { items, detailsPct, statsPct, metadata };
}

function paintMetadata(totals, metadata) {
  const items = totals.items;
  const details = count(metadata.details);
  const withStats = count(metadata.with_stats);
  const missingDetails = count(metadata.missing_details);
  const missingStats = count(metadata.missing_stats);
  const detailsPct = totals.detailsPct;
  const statsPct = totals.statsPct;

  setText("#meta-details-value", `${fmt(details)} / ${fmt(items)}`);
  setText("#meta-stats-value", `${fmt(withStats)} / ${fmt(items)}`);
  setText("#meta-details-pct", pctText(detailsPct));
  setText("#meta-stats-pct", pctText(statsPct));
  $("#meta-details-bar").style.width = `${detailsPct === null ? 0 : Math.min(100, detailsPct).toFixed(1)}%`;
  $("#meta-stats-bar").style.width = `${statsPct === null ? 0 : Math.min(100, statsPct).toFixed(1)}%`;

  setText("#metadata-note",
    `${pctText(detailsPct)} details · ${pctText(statsPct)} stats`);

  const gaps = [];
  if (missingDetails > 0) gaps.push(`${fmt(missingDetails)} missing details`);
  if (missingStats > 0) gaps.push(`${fmt(missingStats)} missing stats`);
  setText("#metadata-gaps", gaps.length
    ? `${gaps.join(" · ")}. Details are name, quality and item level; stats power the stat filters.`
    : "All listed items have details and stats metadata.");
}

function paintUnits(data) {
  const body = $("#coverage-body");
  body.textContent = "";
  const units = (Array.isArray(data.units) ? data.units : [])
    .filter((unit) => unit && typeof unit === "object")
    .sort((a, b) => count(b.items) - count(a.items) ||
      count(a.class_id) - count(b.class_id) || count(a.subclass_id) - count(b.subclass_id));

  const totals = data.totals || {};
  if (!units.length || (count(totals.items) === 0 && count(totals.offers) === 0)) {
    const row = el("tr");
    const cell = document.createElement("td");
    cell.className = "empty-row";
    cell.colSpan = 6;
    const wrap = el("div", "empty-state");
    wrap.append(
      el("strong", "", "No coverage for this market yet"),
      el("p", "", "Coverage appears after the first companion scan of this auction house."),
    );
    cell.append(wrap);
    row.append(cell);
    body.append(row);
    return;
  }

  const fragment = document.createDocumentFragment();
  for (const unit of units) {
    const classID = count(unit.class_id);
    const subclassID = count(unit.subclass_id);
    const items = count(unit.items);
    const offers = count(unit.offers);
    const fresh = count(unit.fresh);
    const stale = count(unit.stale);
    const keys = fresh + stale;
    const freshPct = percent(fresh, keys);
    const stalePct = percent(stale, keys);

    const row = el("tr");

    const unitCell = document.createElement("td");
    const unitWrap = el("div", "unit");
    unitWrap.append(
      el("span", "unit-class", className(classID)),
      el("span", "unit-sub", subclassName(classID, subclassID)),
    );
    unitCell.append(unitWrap);
    row.append(unitCell);

    const itemsCell = el("td", "num mono num-tab", fmt(items));
    const offersCell = el("td", "num mono num-tab", fmt(offers));
    row.append(itemsCell, offersCell);

    const freshCell = document.createElement("td");
    const freshWrap = el("div", "fresh-cell");
    const bar = el("span", "coverage-bar");
    bar.setAttribute("role", "img");
    bar.setAttribute("aria-label",
      freshPct === null ? "No keys" : `${Math.round(freshPct)}% fresh`);
    const fill = document.createElement("i");
    fill.style.width = `${freshPct === null ? 0 : Math.min(100, freshPct).toFixed(1)}%`;
    bar.append(fill);
    freshWrap.append(bar, el("span", "fresh-caption",
      freshPct === null ? "—" : `${Math.round(freshPct)}% fresh`));
    freshCell.append(freshWrap);
    row.append(freshCell);

    const staleClass = stalePct === null
      ? "pct-stale is-low"
      : stalePct >= 50 ? "pct-stale is-high"
        : stalePct >= 20 ? "pct-stale is-mid" : "pct-stale is-low";
    row.append(el("td", `num ${staleClass}`, pctText(stalePct)));

    const scanCell = el("td", "num age-cell", ageText(unit.last_scan));
    if (unit.last_scan) {
      scanCell.title = new Date(count(unit.last_scan) * 1000).toLocaleString();
    }
    row.append(scanCell);

    fragment.append(row);
  }
  body.append(fragment);
}

function normalize(data) {
  if (!data || typeof data !== "object") return {};
  return {
    ...data,
    units: Array.isArray(data.units) ? data.units : [],
    totals: data.totals && typeof data.totals === "object" ? data.totals : {},
    metadata: data.metadata && typeof data.metadata === "object" ? data.metadata : {},
  };
}

function render(data) {
  const clean = normalize(data);
  const totals = paintTotals(clean);
  paintMetadata(totals, totals.metadata);
  paintUnits(clean);

  const market = clean.market || state.market;
  setText("#coverage-market", market);
  const generated = toNum(clean.generated_at);
  setState(generated ? `Updated ${ageText(generated)}` : "Live", "live");
}

async function loadMeta() {
  const select = $("#market");
  let markets = [];
  try {
    const data = await api("/v1/meta");
    if (Array.isArray(data)) {
      markets = data.filter((entry) => entry && typeof entry.market === "string" && entry.market);
    }
  } catch (_) { /* fall back to the stored market */ }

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

async function loadCoverage() {
  if (!state.market) {
    state.market = "eu:pve:horde";
  }
  const request = ++state.request;
  state.loading = true;
  state.lastError = "";
  showNotice("");
  setState("Loading coverage", "");
  renderLoading();

  try {
    const data = await api("/v1/coverage", {
      market: state.market,
      hours: String(FRESH_HOURS),
    });
    if (request !== state.request) return;
    state.data = normalize(data);
    state.loading = false;
    render(state.data);
  } catch (error) {
    if (request !== state.request) return;
    state.loading = false;
    state.lastError = error && error.message ? error.message : "Couldn't load coverage.";
    if (state.data) {
      render(state.data);
      setState("Refresh failed", "error");
    } else {
      setState("Unavailable", "error");
      setText("#fresh-pct", "—");
      setText("#ring-note", "Coverage unavailable.");
      const body = $("#coverage-body");
      body.textContent = "";
      const row = el("tr");
      const cell = document.createElement("td");
      cell.className = "empty-row";
      cell.colSpan = 6;
      const wrap = el("div", "empty-state");
      wrap.append(
        el("strong", "", "Couldn't load coverage"),
        el("p", "", "Check the connection and try again."),
      );
      cell.append(wrap);
      row.append(cell);
      body.append(row);
      for (const id of [
        "#total-items", "#total-offers", "#total-fresh",
        "#total-stale", "#total-details", "#total-stats",
      ]) {
        setText(id, "—");
      }
      for (const id of ["#meta-details-value", "#meta-details-pct", "#meta-stats-value", "#meta-stats-pct"]) {
        setText(id, "—");
      }
      $("#meta-details-bar").style.width = "0%";
      $("#meta-stats-bar").style.width = "0%";
      setText("#metadata-note", "Metadata unavailable");
      setText("#metadata-gaps", "Coverage data is unavailable right now.");
    }
    showNotice(`${state.lastError}`, true);
  }
}

function boot() {
  $("#market").addEventListener("change", (event) => {
    const market = event.target.value;
    if (!market || market === state.market) return;
    state.market = market;
    localStorage.setItem("tradepost-market", market);
    state.data = null;
    loadCoverage();
  });

  $("#retry").addEventListener("click", () => {
    if (state.loading) return;
    loadMeta()
      .catch(() => {})
      .finally(loadCoverage);
  });

  loadMeta()
    .catch(() => {})
    .finally(loadCoverage);
}

boot();
