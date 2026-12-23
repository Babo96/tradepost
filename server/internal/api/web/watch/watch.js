"use strict";

/* TradePost watchlist. The session is an HttpOnly cookie, so this page never
   stores a token. Prices come from /v1/items, alerts from /v1/alerts. */

const $ = (selector, root = document) => root.querySelector(selector);

const QUALITY = [
  "#9d9d9d", "#ffffff", "#1eff00", "#0070dd",
  "#a335ee", "#ff8000", "#e6cc80", "#e6cc80",
];
const QUALITY_NAMES = [
  "Poor", "Common", "Uncommon", "Rare",
  "Epic", "Legendary", "Artifact", "Heirloom",
];

const state = {
  market: localStorage.getItem("tradepost-market") || "",
  session: null,
  watchItems: [],
  prices: new Map(),
  alerts: new Map(),
  loadingWatch: false,
  loadingPrices: false,
  loadSeq: 0,
  priceSeq: 0,
};

/* ---------- Helpers ---------- */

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

function money(copper) {
  const value = Math.max(0, Math.floor(toNum(copper) ?? 0));
  const gold = Math.floor(value / 10000);
  const silver = Math.floor((value % 10000) / 100);
  const rest = value % 100;
  const parts = [];
  if (gold) parts.push(`${gold.toLocaleString("en-GB")}g`);
  if (silver) parts.push(`${silver}s`);
  if (rest || parts.length === 0) parts.push(`${rest}c`);
  return parts.join(" ");
}

function goldText(copper) {
  const value = count(copper);
  if (!value) return "";
  return String(Number((value / 10000).toFixed(4)));
}

function ageText(stamp) {
  const seconds = toNum(stamp);
  if (!seconds || seconds <= 0) return "never scanned";
  const diff = Math.max(0, Math.floor(Date.now() / 1000 - seconds));
  if (diff < 60) return "just now";
  if (diff < 3600) return `${Math.floor(diff / 60)}m ago`;
  if (diff < 86400) return `${Math.floor(diff / 3600)}h ago`;
  if (diff < 86400 * 30) return `${Math.floor(diff / 86400)}d ago`;
  return `${Math.floor(diff / (86400 * 30))}mo ago`;
}

function qualityColor(quality) {
  const index = toNum(quality);
  return index !== null && QUALITY[index] ? QUALITY[index] : "#ffffff";
}

function qualityName(quality) {
  const index = toNum(quality);
  return index !== null && QUALITY_NAMES[index] ? QUALITY_NAMES[index] : "";
}

function itemIDFromKey(key) {
  const parts = String(key || "").split(":");
  if (parts[0] !== "i" && parts[0] !== "g") return 0;
  const id = Number(parts[1]);
  return Number.isFinite(id) && id > 0 ? Math.floor(id) : 0;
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

async function api(path, params, options) {
  const url = new URL(path, window.location.origin);
  for (const [key, value] of Object.entries(params || {})) {
    if (value !== undefined && value !== null && value !== "") {
      url.searchParams.set(key, value);
    }
  }
  const init = { ...(options || {}) };
  init.headers = { Accept: "application/json", ...(init.headers || {}) };
  if (init.body && !init.headers["Content-Type"]) {
    init.headers["Content-Type"] = "application/json";
  }
  const response = await fetch(url, init);
  if (response.status === 204) return null;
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

/* ---------- Sessions ---------- */

function updateAuthUI() {
  const session = state.session;
  $("#logged-out").hidden = Boolean(session);
  $("#logged-in").hidden = !session;

  const market = state.market || "—";
  const badge = $("#watch-market");
  badge.textContent = state.market;
  $("#account-market").textContent = market;

  if (!session) {
    setState("Login required", "");
    return;
  }

  $("#account-name").textContent = session.character || "—";
  const expires = toNum(session.expires_at);
  $("#account-expiry").textContent = expires
    ? `Session until ${new Date(expires * 1000).toLocaleDateString([], {
      day: "numeric", month: "short", year: "numeric",
    })}`
    : "";
  setState("Signed in", "live");
}

async function refreshSession() {
  try {
    state.session = await api("/v1/auth/me");
  } catch (_) {
    state.session = null;
  }
  updateAuthUI();
  if (state.session) {
    await loadWatch();
  }
}

function expireSession(message) {
  state.session = null;
  state.watchItems = [];
  state.prices.clear();
  state.alerts.clear();
  state.loadSeq++;
  state.priceSeq++;
  updateAuthUI();
  showNotice(message || "Your session expired. Log in again.", true);
}

/* ---------- Watch data ---------- */

function renderWatchSkeleton() {
  const list = $("#watch-list");
  list.textContent = "";
  const wrap = el("div", "watch-skeleton");
  for (let index = 0; index < 3; index++) {
    wrap.append(el("span", "skel is-bar"));
  }
  list.append(wrap);
  $("#watch-count").textContent = "Loading watchlist…";
}

function applyAlerts(alerts) {
  const map = new Map();
  for (const alert of Array.isArray(alerts) ? alerts : []) {
    if (!alert || typeof alert.key !== "string") continue;
    map.set(alert.key, {
      key: alert.key,
      direction: alert.direction === "above" ? "above" : "below",
      threshold: count(alert.threshold),
      armed: alert.armed !== false,
      triggered_at: count(alert.triggered_at),
      price: count(alert.price),
    });
  }
  state.alerts = map;
}

async function loadAlerts() {
  const data = await api("/v1/alerts");
  if (data && data.character && state.session) {
    state.session = { ...state.session, character: data.character };
  }
  applyAlerts(data && data.alerts);
}

async function loadPrices() {
  const seq = ++state.priceSeq;
  const market = state.market;
  const keys = [...state.watchItems];
  const next = new Map();
  state.loadingPrices = true;
  if (state.session) renderWatch();

  await Promise.all(keys.map(async (key) => {
    const itemID = itemIDFromKey(key);
    if (!itemID) {
      next.set(key, { key, missing: true });
      return;
    }
    try {
      const data = await api("/v1/items", { market, q: itemID, limit: 200 });
      const items = data && Array.isArray(data.items) ? data.items : [];
      const item = items.find((entry) => entry && entry.key === key)
        || items.find((entry) => entry && itemIDFromKey(entry.key) === itemID)
        || null;
      next.set(key, { key, item });
    } catch (error) {
      next.set(key, {
        key,
        error: error && error.status === 401
          ? "session expired"
          : error && error.message ? error.message : "Price unavailable",
      });
    }
  }));

  if (seq !== state.priceSeq) return;
  state.prices = next;
  state.loadingPrices = false;
}

async function loadWatch() {
  const seq = ++state.loadSeq;
  state.loadingWatch = true;
  state.watchItems = [];
  state.prices.clear();
  state.alerts.clear();
  showNotice("");
  renderWatchSkeleton();

  try {
    const list = await api("/v1/watch");
    if (seq !== state.loadSeq) return;
    state.watchItems = Array.isArray(list && list.items)
      ? list.items.filter((item) => typeof item === "string" && item)
      : [];
    if (list && list.character && state.session) {
      state.session = { ...state.session, character: list.character };
    }
  } catch (error) {
    if (seq !== state.loadSeq) return;
    state.loadingWatch = false;
    if (error && error.status === 401) {
      expireSession("Your session expired. Log in again.");
      return;
    }
    $("#watch-count").textContent = "Watchlist unavailable";
    const list = $("#watch-list");
    list.textContent = "";
    const empty = el("div", "watch-empty");
    empty.append(
      el("strong", "", "Couldn't load your watchlist"),
      el("p", "", error && error.message ? error.message : "Try refreshing the page."),
    );
    list.append(empty);
    showNotice(error && error.message ? error.message : "Couldn't load your watchlist.", true);
    return;
  }

  const results = await Promise.allSettled([loadPrices(), loadAlerts()]);
  if (seq !== state.loadSeq) return;
  state.loadingWatch = false;

  const authFailure = results.find((result) =>
    result.status === "rejected" && result.reason && result.reason.status === 401);
  if (authFailure) {
    expireSession("Your session expired. Log in again.");
    return;
  }
  const alertsFailure = results.find((result) =>
    result.status === "rejected" && result !== results[0]);
  if (alertsFailure) {
    showNotice(alertsFailure.reason && alertsFailure.reason.message
      ? `Alerts unavailable: ${alertsFailure.reason.message}`
      : "Alerts are unavailable right now.", true);
  }
  updateAuthUI();
  renderWatch();
}

/* ---------- Render ---------- */

function alertStateText(alert, priceEntry) {
  if (!alert) return { text: "No alert set.", kind: "" };
  const current = priceEntry && priceEntry.item ? count(priceEntry.item.price) : null;
  if (alert.triggered_at > 0) {
    const currentText = current !== null ? ` Current price ${money(current)}.` : "";
    return {
      text: `Triggered ${ageText(alert.triggered_at)} at ${money(alert.price)}.${currentText}`,
      kind: "triggered",
    };
  }
  const direction = alert.direction === "above" ? "above" : "below";
  return {
    text: `Armed: fires when the price is ${direction} ${money(alert.threshold)}.`,
    kind: "armed",
  };
}

function setInlineState(article, text, kind) {
  const node = article.querySelector(".alert-state");
  if (!node) return;
  node.textContent = text;
  node.classList.toggle("is-error", kind === "error");
  node.classList.toggle("is-ok", kind === "ok");
}

function buildAlertPayload(map) {
  return [...map.values()]
    .filter((alert) => alert && alert.key)
    .map((alert) => ({
      key: alert.key,
      direction: alert.direction === "above" ? "above" : "below",
      threshold: count(alert.threshold),
    }));
}

async function putAlerts(map) {
  const payload = buildAlertPayload(map);
  const result = await api("/v1/alerts", {}, {
    method: "PUT",
    body: JSON.stringify({ alerts: payload }),
  });
  if (result && Array.isArray(result.alerts)) {
    applyAlerts(result.alerts);
  } else {
    state.alerts = map;
  }
}

function watchCard(key) {
  const entry = state.prices.get(key);
  const item = entry && entry.item ? entry.item : null;
  const itemID = itemIDFromKey(key) || count(item && item.item_id);
  const quality = item ? count(item.quality) : 0;
  const alert = state.alerts.get(key);
  const triggered = Boolean(alert && alert.triggered_at > 0);
  const armed = Boolean(alert && alert.armed && !triggered);

  const article = el("article",
    "watch-item" + (triggered ? " is-triggered" : armed ? " is-armed" : ""));
  article.dataset.key = key;

  const titleWrap = el("div", "watch-title-wrap");
  const title = el("div", "watch-title");
  let itemLabel = item ? String(item.name || "") : "";
  if (item && item.localized_name) {
    const localized = String(item.localized_name);
    itemLabel = itemLabel && itemLabel !== localized
      ? `${itemLabel} (${localized})`
      : localized;
  }
  if (!itemLabel) itemLabel = itemID ? `Item #${itemID}` : key;
  const link = el("a", "watch-name", itemLabel);
  if (itemID) {
    link.href = `/?q=${itemID}&market=${encodeURIComponent(state.market)}`;
  }
  link.style.color = qualityColor(quality);
  title.append(link);

  const qualityLabel = qualityName(quality);
  if (qualityLabel) {
    const qualityBadge = el("span", "badge", qualityLabel);
    qualityBadge.style.color = qualityColor(quality);
    qualityBadge.style.borderColor = "rgba(255,255,255,.14)";
    title.append(qualityBadge);
  }
  if (triggered) title.append(el("span", "badge red dot", "Triggered"));
  else if (armed) title.append(el("span", "badge gold dot", "Armed"));

  titleWrap.append(title, el("span", "watch-key", key));
  article.append(titleWrap);

  const price = el("div", "watch-price");
  if (state.loadingPrices && !entry) {
    price.append(el("span", "skel"), el("span", "", "loading price"));
  } else if (entry && entry.error) {
    price.classList.add("is-missing");
    price.append(el("strong", "", "Unavailable"), el("span", "", entry.error));
  } else if (item && count(item.price) > 0) {
    price.append(
      el("strong", "", money(item.price)),
      el("span", "", `scanned ${ageText(item.scanned)}`),
    );
  } else {
    price.classList.add("is-missing");
    price.append(
      el("strong", "", "No listing"),
      el("span", "", "not in this market right now"),
    );
  }
  article.append(price);

  const alertWrap = el("div", "watch-alert");
  const form = el("form", "alert-form");
  form.autocomplete = "off";

  const directionField = el("label", "alert-field");
  directionField.append(el("span", "", "Alert"));
  const direction = document.createElement("select");
  direction.className = "alert-direction";
  direction.setAttribute("aria-label", `Alert direction for ${key}`);
  for (const [value, label] of [["below", "Below"], ["above", "Above"]]) {
    const option = document.createElement("option");
    option.value = value;
    option.textContent = label;
    direction.append(option);
  }
  direction.value = alert ? alert.direction : "below";
  directionField.append(direction);

  const thresholdField = el("label", "alert-field");
  thresholdField.append(el("span", "", "Gold"));
  const threshold = document.createElement("input");
  threshold.className = "alert-threshold";
  threshold.type = "number";
  threshold.min = "0";
  threshold.step = "0.01";
  threshold.inputMode = "decimal";
  threshold.placeholder = "e.g. 10";
  threshold.value = alert ? goldText(alert.threshold) : "";
  threshold.setAttribute("aria-label", `Alert threshold in gold for ${key}`);
  thresholdField.append(threshold);

  const save = el("button", "alert-save", "Save");
  save.type = "submit";
  const clear = el("button", "alert-clear", "Clear");
  clear.type = "button";
  clear.disabled = !alert;

  form.append(directionField, thresholdField, save, clear);
  const alertState = el("p", "alert-state");
  alertState.textContent = alertStateText(alert, entry).text;
  alertWrap.append(form, alertState);
  article.append(alertWrap);

  form.addEventListener("submit", async (event) => {
    event.preventDefault();
    const value = Number(threshold.value);
    if (!Number.isFinite(value) || value <= 0) {
      setInlineState(article, "Enter a gold amount above zero.", "error");
      threshold.focus();
      return;
    }
    const copper = Math.round(value * 10000);
    if (!Number.isFinite(copper) || copper <= 0) {
      setInlineState(article, "That amount is too large.", "error");
      return;
    }
    const next = new Map(state.alerts);
    next.set(key, {
      key,
      direction: direction.value === "above" ? "above" : "below",
      threshold: copper,
      armed: true,
      triggered_at: 0,
      price: 0,
    });
    save.disabled = true;
    clear.disabled = true;
    setInlineState(article, "Saving…", "ok");
    try {
      await putAlerts(next);
      renderWatch();
    } catch (error) {
      save.disabled = false;
      clear.disabled = false;
      setInlineState(article,
        error && error.message ? error.message : "Couldn't save the alert.", "error");
    }
  });

  clear.addEventListener("click", async () => {
    if (!state.alerts.has(key)) return;
    const next = new Map(state.alerts);
    next.delete(key);
    save.disabled = true;
    clear.disabled = true;
    try {
      await putAlerts(next);
      renderWatch();
    } catch (error) {
      save.disabled = false;
      clear.disabled = false;
      setInlineState(article,
        error && error.message ? error.message : "Couldn't clear the alert.", "error");
    }
  });

  const remove = el("button", "watch-remove", "×");
  remove.type = "button";
  remove.title = "Remove from watchlist";
  remove.setAttribute("aria-label", `Remove ${key} from watchlist`);
  remove.addEventListener("click", async () => {
    remove.disabled = true;
    const remaining = state.watchItems.filter((itemKey) => itemKey !== key);
    try {
      const result = await api("/v1/watch", {}, {
        method: "PUT",
        body: JSON.stringify({ items: remaining }),
      });
      state.watchItems = Array.isArray(result && result.items)
        ? result.items
        : remaining;
      if (state.alerts.has(key)) {
        const nextAlerts = new Map(state.alerts);
        nextAlerts.delete(key);
        try { await putAlerts(nextAlerts); } catch (_) { /* alert cleanup is best-effort */ }
      }
      state.prices.delete(key);
      renderWatch();
    } catch (error) {
      remove.disabled = false;
      showNotice(error && error.message
        ? error.message
        : "Couldn't remove the item from your watchlist.", true);
    }
  });
  article.append(remove);

  return article;
}

function renderWatch() {
  if (!state.session || $("#logged-in").hidden) return;
  const list = $("#watch-list");
  list.textContent = "";

  $("#account-market").textContent = state.market || "—";
  $("#watch-market").textContent = state.market;

  if (state.loadingWatch && !state.watchItems.length) {
    renderWatchSkeleton();
    return;
  }

  if (!state.watchItems.length) {
    $("#watch-count").textContent = "Nothing watched yet";
    const empty = el("div", "watch-empty");
    empty.append(
      el("strong", "", "Your watchlist is empty"),
      el("p", "", "Open the prices page and star an item to follow its price here. " +
        "The addon and the website share the same list."),
    );
    const browse = el("a", "btn-small", "Browse prices →");
    browse.href = "/";
    empty.append(browse);
    list.append(empty);
    return;
  }

  $("#watch-count").textContent =
    `${state.watchItems.length} watched · ${state.loadingPrices ? "refreshing prices…" : `prices from ${state.market}`}`;

  const fragment = document.createDocumentFragment();
  for (const key of state.watchItems) {
    fragment.append(watchCard(key));
  }
  list.append(fragment);
}

/* ---------- Login / logout ---------- */

async function redeemCode(event) {
  event.preventDefault();
  const input = $("#login-code");
  const code = input.value.toUpperCase().replace(/[^A-Z0-9]/g, "");
  const errorNode = $("#login-error");
  errorNode.textContent = "";
  if (code.length < 6) {
    errorNode.textContent = "Enter the code shown by /tradepost login.";
    input.focus();
    return;
  }

  const button = $("#login-submit");
  button.disabled = true;
  button.textContent = "Logging in…";
  try {
    await api("/v1/auth/redeem", {}, {
      method: "POST",
      body: JSON.stringify({ code }),
    });
    state.session = await api("/v1/auth/me");
    input.value = "";
    updateAuthUI();
    await loadWatch();
  } catch (error) {
    errorNode.textContent = error && error.message
      ? error.message
      : "The code was not accepted.";
  } finally {
    button.disabled = false;
    button.textContent = "Log in";
  }
}

async function logout() {
  try {
    await api("/v1/auth/logout", {}, { method: "POST" });
  } catch (_) { /* the cookie may already be gone */ }
  state.session = null;
  state.watchItems = [];
  state.prices.clear();
  state.alerts.clear();
  state.loadSeq++;
  state.priceSeq++;
  showNotice("");
  updateAuthUI();
}

/* ---------- Market ---------- */

async function loadMeta() {
  const select = $("#market");
  let markets = [];
  try {
    const data = await api("/v1/meta");
    if (Array.isArray(data)) {
      markets = data.filter((entry) => entry && typeof entry.market === "string" && entry.market);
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
    localStorage.setItem("tradepost-market", market);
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

async function changeMarket(market) {
  state.market = market;
  localStorage.setItem("tradepost-market", market);
  updateAuthUI();
  if (!state.session) return;
  state.prices.clear();
  renderWatch();
  await loadPrices();
  renderWatch();
}

/* ---------- Boot ---------- */

function boot() {
  $("#login-form").addEventListener("submit", redeemCode);
  $("#logout").addEventListener("click", logout);
  $("#refresh-watch").addEventListener("click", () => {
    if (state.session && !state.loadingWatch) loadWatch();
  });
  $("#notice-retry").addEventListener("click", () => {
    if (state.session) loadWatch();
    else refreshSession();
  });

  $("#market").addEventListener("change", (event) => {
    const market = event.target.value;
    if (!market || market === state.market) return;
    changeMarket(market);
  });

  loadMeta()
    .catch(() => {})
    .finally(refreshSession);
}

boot();
