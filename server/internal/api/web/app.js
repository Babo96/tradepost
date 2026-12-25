"use strict";

const $ = (selector) => document.querySelector(selector);

const QUALITY = [
  "#9d9d9d", "#ffffff", "#1eff00", "#0070dd",
  "#a335ee", "#ff8000", "#e6cc80", "#e6cc80",
];
const QUALITY_NAMES = [
  "Poor", "Common", "Uncommon", "Rare",
  "Epic", "Legendary", "Artifact", "Heirloom",
];

const PAGE_SIZE = 50;

// Starting direction for each sort key. The user can flip it afterwards.
const DEFAULT_SORT_DIR = {
  price: "asc",
  name: "asc",
  ilvl: "desc",
  quality: "desc",
  scanned: "desc",
};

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

const INVENTORY_NAMES = {
  0: "Non-equippable", 1: "Head", 2: "Neck", 3: "Shoulder",
  4: "Shirt", 5: "Chest", 6: "Waist", 7: "Legs", 8: "Feet",
  9: "Wrist", 10: "Hands", 11: "Finger", 12: "Trinket",
  13: "One-Hand", 14: "Shield", 15: "Ranged", 16: "Back",
  17: "Two-Hand", 18: "Bag", 19: "Tabard", 20: "Chest",
  21: "Main Hand", 22: "Off Hand", 23: "Held in Off-hand",
  24: "Ammo", 25: "Thrown", 26: "Ranged", 27: "Relic",
};

const EQUIP_LOCATIONS = {
  INVTYPE_HEAD: "Head", INVTYPE_NECK: "Neck", INVTYPE_SHOULDER: "Shoulder",
  INVTYPE_BODY: "Shirt", INVTYPE_CHEST: "Chest", INVTYPE_ROBE: "Chest",
  INVTYPE_WAIST: "Waist", INVTYPE_LEGS: "Legs", INVTYPE_FEET: "Feet",
  INVTYPE_WRIST: "Wrist", INVTYPE_HAND: "Hands", INVTYPE_FINGER: "Finger",
  INVTYPE_TRINKET: "Trinket", INVTYPE_WEAPON: "One-Hand",
  INVTYPE_SHIELD: "Shield", INVTYPE_RANGED: "Ranged", INVTYPE_CLOAK: "Back",
  INVTYPE_2HWEAPON: "Two-Hand", INVTYPE_BAG: "Bag", INVTYPE_TABARD: "Tabard",
  INVTYPE_WEAPONMAINHAND: "Main Hand", INVTYPE_WEAPONOFFHAND: "Off Hand",
  INVTYPE_HOLDABLE: "Held in Off-hand", INVTYPE_AMMO: "Ammo",
  INVTYPE_THROWN: "Thrown", INVTYPE_RANGEDRIGHT: "Ranged",
  INVTYPE_RELIC: "Relic", INVTYPE_PROFESSION_TOOL: "Profession Tool",
  INVTYPE_PROFESSION_GEAR: "Profession Gear",
};

const BIND_TYPES = {
  1: "Binds when picked up",
  2: "Binds when equipped",
  3: "Binds when used",
  4: "Quest item",
  5: "Binds to account",
  6: "Binds to account until equipped",
  7: "Binds to account",
  8: "Binds to account until equipped",
  9: "Binds to account",
};

const STAT_LABELS = {
  stamina: "Stamina", strength: "Strength", agility: "Agility",
  intellect: "Intellect", spirit: "Spirit", armor: "Armor",
  attack_power: "Attack Power", ranged_attack_power: "Ranged Attack Power",
  spell_power: "Spell Power", crit_rating: "Critical Strike",
  haste_rating: "Haste", mastery_rating: "Mastery",
  versatility: "Versatility", hit_rating: "Hit", defense_rating: "Defense",
  mana: "Mana", health: "Health", block_rating: "Block",
  dodge_rating: "Dodge", parry_rating: "Parry",
  expertise_rating: "Expertise", resilience_rating: "Resilience",
  spell_penetration: "Spell Penetration", mp5: "Mana per 5 sec",
  hp5: "Health per 5 sec", pvp_power: "PvP Power",
  pvp_resilience: "PvP Resilience",
};

const DETAIL_KNOWN_KEYS = new Set([
  "description", "flavor", "flavor_text", "lines", "tooltip", "text",
  "equip", "equip_text", "use", "use_text", "spells", "set", "set_bonus",
  "requirements", "note", "stats",
]);

const state = {
  market: localStorage.getItem("tradepost-market") || "",
  results: [],
  selected: null,
  session: null,
  range: localStorage.getItem("tradepost-range") || "all",
  watch: new Set(JSON.parse(localStorage.getItem("tradepost-watch") || "[]")),
  page: 1,
  total: 0,
  classID: "",
  subclassID: "",
  facets: null,
  facetsMarket: "",
  dungeons: [],
  dungeonsMarket: "",
};

const detailCache = new Map();
const variantCache = new Map();
let detailRenderToken = 0;
const cardState = {
  el: null, timer: 0, pinned: false, key: "", token: 0, x: 0, y: 0,
  restoreScroll: null,
};
// Keeps keyboard focus on the variant list that was just used, even though
// selecting a variant rebuilds the card and the detail panel.
const variantFocus = { surface: "", level: -1, itemID: 0, expires: 0 };

function saveWatch() {
  localStorage.setItem("tradepost-watch", JSON.stringify([...state.watch]));
}

function money(copper) {
  copper = Math.max(0, Math.floor(copper || 0));
  const gold = Math.floor(copper / 10000);
  const silver = Math.floor((copper % 10000) / 100);
  const rest = copper % 100;
  const parts = [];
  if (gold) parts.push(`${gold.toLocaleString()}g`);
  if (silver) parts.push(`${silver}s`);
  if (rest || parts.length === 0) parts.push(`${rest}c`);
  return parts.join(" ");
}

function ageText(seconds) {
  const diff = Math.max(0, Math.floor(Date.now() / 1000 - (seconds || 0)));
  if (diff < 60) return "just now";
  if (diff < 3600) return `${Math.floor(diff / 60)}m ago`;
  if (diff < 86400) return `${Math.floor(diff / 3600)}h ago`;
  return `${Math.floor(diff / 86400)}d ago`;
}

const CONFIDENCE_LEVELS = new Set(["high", "medium", "low", "stale", "unknown"]);

function confidenceLevel(info, item) {
  const raw = String(
    (info && info.confidence) ?? (item && item.confidence) ?? "",
  ).toLowerCase();
  return CONFIDENCE_LEVELS.has(raw) ? raw : "";
}

function confidenceLabel(level) {
  switch (level) {
    case "high": return "High confidence";
    case "medium": return "Medium confidence";
    case "low": return "Low confidence";
    case "stale": return "Stale price";
    case "unknown": return "No price data";
    default: return "";
  }
}

function confidenceTitle(level) {
  switch (level) {
    case "high": return "Fresh price supported by multiple listings or recent scans.";
    case "medium": return "Fresh price with limited listing evidence.";
    case "low": return "Price is older than 24 hours or based on sparse data.";
    case "stale": return "Price is older than 7 days.";
    default: return "No auction house price has been recorded yet.";
  }
}

function confidenceBadge(level, className) {
  if (!level) return null;
  const badge = el("span", `confidence-badge confidence-${level}${className ? ` ${className}` : ""}`,
    confidenceLabel(level));
  badge.title = confidenceTitle(level);
  return badge;
}

// Item names are returned already localized to the user's browser locale
// (falling back to English server-side when no translation exists).
function userLocale() {
  return window.TP_WOW_LOCALE || "";
}

function itemName(item) {
  return (item && item.name) || `Item #${item && item.item_id}`;
}

function itemLevel(item) {
  const level = Number(item && item.item_level) || levelFromKey(item && item.key);
  return level > 0 ? `ilvl ${level}` : "";
}

function levelFromKey(key) {
  const parts = String(key || "").split(":");
  if (parts[0] === "g" && parts.length > 2) {
    const level = Number(parts[2]);
    return level > 0 ? level : 0;
  }
  return 0;
}

// Only an explicit false marks an item as off the auction house. Older servers
// omit the field entirely and should keep the priced-row behaviour.
function isNonAuction(item) {
  return Boolean(item) && item.on_auction === false;
}

function detailOnAuction(detail, fallbackItem) {
  if (detail && detail.on_auction !== undefined && detail.on_auction !== null) {
    return detail.on_auction !== false;
  }
  if (fallbackItem && fallbackItem.on_auction !== undefined &&
      fallbackItem.on_auction !== null) {
    return fallbackItem.on_auction !== false;
  }
  return true;
}

function cleanSourceText(value) {
  return typeof value === "string" ? value.trim() : "";
}

function firstPositivePrice(...values) {
  for (const value of values) {
    const number = Number(value);
    if (Number.isFinite(number) && number > 0) return Math.floor(number);
  }
  return 0;
}

function sourcePrice(source) {
  return firstPositivePrice(source && source.price);
}

function vendorSources(sources) {
  if (!Array.isArray(sources)) return [];
  return sources.filter((source) =>
    source && typeof source === "object" &&
    cleanSourceText(source.kind).toLowerCase() === "vendor");
}

function vendorBuyEntries(sources) {
  return vendorSources(sources)
    .map((source) => ({ source, price: sourcePrice(source) }))
    .sort((a, b) => {
      if (a.price && b.price) return a.price - b.price;
      if (a.price) return -1;
      if (b.price) return 1;
      return 0;
    });
}

function vendorBuyPrice(sources) {
  const entries = vendorBuyEntries(sources).filter((entry) => entry.price > 0);
  return entries.length ? entries[0].price : 0;
}

function vendorSourceLabel(source) {
  const name = cleanSourceText(source && source.name);
  const zone = cleanSourceText(source && source.zone);
  return [name || "Vendor", zone].filter(Boolean).join(" — ");
}

function vendorBuyTitle(sources) {
  const entries = vendorBuyEntries(sources);
  if (!entries.length) return "Vendor buy price not known";
  if (entries.length === 1) {
    const entry = entries[0];
    const price = entry.price > 0 ? money(entry.price) : "price unknown";
    return `Vendor buy: ${price} — ${vendorSourceLabel(entry.source)}`;
  }
  const lines = entries.map((entry) => {
    const price = entry.price > 0 ? money(entry.price) : "price unknown";
    return `• ${price} — ${vendorSourceLabel(entry.source)}`;
  });
  return `Vendor buy prices:\n${lines.join("\n")}`;
}

function rowSourceHint(source) {
  if (!source || typeof source !== "object") return "";
  const kind = cleanSourceText(source.kind).toLowerCase();
  const name = cleanSourceText(source.name);
  const zone = cleanSourceText(source.zone);
  const note = cleanSourceText(source.note);
  if (kind === "vendor") {
    const price = sourcePrice(source);
    const detail = [
      name, zone, price > 0 ? money(price) : "",
    ].filter(Boolean).join(" · ");
    return detail ? `Vendor: ${detail}` : "Vendor";
  }
  if (kind === "quest") {
    const detail = name || note || zone;
    return detail ? `Quest: ${detail}` : "Quest";
  }
  if (kind === "craft") {
    const detail = [name, note].filter(Boolean).join(" · ");
    return detail ? `Crafted: ${detail}` : "Crafted";
  }
  if (kind === "loot") {
    const detail = [name, zone].filter(Boolean).join(" · ");
    return detail ? `Loot: ${detail}` : "Loot";
  }
  return [name, zone, note].filter(Boolean).join(" · ");
}

function cardSourceLine(source) {
  if (!source || typeof source !== "object") return "";
  const kind = cleanSourceText(source.kind).toLowerCase();
  const name = cleanSourceText(source.name);
  const zone = cleanSourceText(source.zone);
  const note = cleanSourceText(source.note);
  if (kind === "vendor") {
    let line = name ? `Sold by ${name}` : "Sold by a vendor";
    const price = sourcePrice(source);
    if (price > 0) line += ` — ${money(price)}`;
    if (note) line += ` — ${note}`;
    if (zone) line += ` — ${zone}`;
    return line;
  }
  if (kind === "quest") {
    let line = name ? `Quest: ${name}` : "Quest reward";
    if (note) {
      const lowered = note.toLowerCase();
      line += lowered === "reward" || lowered === "choice" ? ` — ${lowered}` : ` — ${note}`;
    }
    if (zone) line += ` — ${zone}`;
    return line;
  }
  if (kind === "craft") {
    let line = name ? `Crafted: ${name}` : "Crafted";
    if (note) line += ` — ${note}`;
    return line;
  }
  if (kind === "loot") {
    let line = name ? `Drops from ${name}` : "Dropped loot";
    if (note && note.toLowerCase() !== "dungeon") line += ` — ${note}`;
    if (zone) line += ` — ${zone}`;
    return line;
  }
  const rest = [zone, note].filter(Boolean).join(" — ");
  if (name && rest) return `${name} — ${rest}`;
  return name || rest;
}

function sourcesBlock(sources) {
  if (!Array.isArray(sources) || !sources.length) return null;
  const block = el("div", "card-sources");
  block.append(el("div", "card-sources-head", "Where to get it"));
  let lines = 0;
  for (const source of sources) {
    const line = cardSourceLine(source);
    if (!line) continue;
    block.append(el("div", "card-source-line", line));
    lines++;
  }
  return lines ? block : null;
}

function craftCostBlock(costs) {
  if (!Array.isArray(costs) || !costs.length) return null;
  const block = el("div", "craft-cost");
  for (const cost of costs) {
    if (!cost || !Array.isArray(cost.reagents) || !cost.reagents.length) continue;
    const entry = el("div", "craft-entry");
    const head = el("div", "craft-head");
    head.append(el("span", "craft-title", "Craft cost"));
    const recipeParts = [
      cleanSourceText(cost.profession), cleanSourceText(cost.recipe_name),
    ].filter(Boolean);
    if (recipeParts.length) {
      head.append(el("span", "craft-recipe", recipeParts.join(" · ")));
    }
    head.append(el("strong", "craft-total-value", money(cost.total || 0)));
    entry.append(head);
    const list = el("div", "craft-reagents");
    for (const reagent of cost.reagents) {
      const row = el("div", "craft-reagent");
      const name = el("span", "craft-reagent-name");
      name.append(el("span", "craft-qty", `${Number(reagent.quantity) || 0} × `));
      const label = el("span", "item-name", reagent.name || `Item #${reagent.item_id}`);
      label.dataset.noI18n = "1";
      name.append(label);
      row.append(name);
      if (reagent.price_known && Number(reagent.unit_price) > 0) {
        const value = el("strong", "craft-line-total", money(reagent.total));
        value.title = `${money(reagent.unit_price)} each`;
        row.append(value);
      } else {
        row.append(el("span", "craft-missing", "no price"));
      }
      list.append(row);
    }
    entry.append(list);
    if (!cost.complete) {
      const missing = Number(cost.missing) || cost.reagents.length;
      entry.append(el("div", "craft-note", `missing prices: ${missing}`));
    }
    block.append(entry);
  }
  return block.children.length ? block : null;
}

function renderCraftCosts(host, costs) {
  if (!host) return;
  host.textContent = "";
  const block = craftCostBlock(costs);
  if (block) host.append(block);
}

function el(tag, className, text) {
  const node = document.createElement(tag);
  if (className) node.className = className;
  if (text !== undefined && text !== null) node.textContent = text;
  return node;
}

function qualityColor(quality) {
  return QUALITY[Number(quality)] || "#ffffff";
}

function subclassName(classID, subclassID) {
  const map = SUBCLASSES[String(classID)];
  return (map && map[String(subclassID)]) || "";
}

function slotName(info) {
  const inventoryType = Number(info.inventory_type);
  if (inventoryType > 0) return INVENTORY_NAMES[inventoryType] || "";
  const location = info.equip_loc;
  if (typeof location === "string" && location && location !== "INVTYPE_NON_EQUIP") {
    return EQUIP_LOCATIONS[location] || "";
  }
  return "";
}

function typeLine(info) {
  const classID = info.class_id;
  const parts = [];
  const className = CLASS_NAMES[String(classID)];
  if (className) parts.push(className);
  const subclass = subclassName(classID, info.subclass_id);
  if (subclass && !parts.includes(subclass)) parts.push(subclass);
  // Weapon subclasses already describe the hand/slot; avoid "One-Hand Sword · One-Hand".
  if (Number(classID) !== 2) {
    const slot = slotName(info);
    if (slot && !parts.includes(slot)) parts.push(slot);
  }
  return parts.join(" · ");
}

function statLabel(key) {
  const normalized = String(key)
    .replace(/^ITEM_MOD_/i, "")
    .toLowerCase()
    .replace(/_short$/, "");
  if (normalized === "resistance0_name" || normalized === "resistance0") return "Armor";
  if (STAT_LABELS[normalized]) return STAT_LABELS[normalized];
  return normalized
    .replace(/[_-]+/g, " ")
    .replace(/\b[a-z]/g, (letter) => letter.toUpperCase());
}

function statValueText(label, value) {
  if (typeof value === "number" && Number.isFinite(value)) {
    const suffix = /(pct|percent|%)/i.test(label) ? "%" : "";
    const prefix = value > 0 && !suffix ? "+" : "";
    return `${prefix}${value.toLocaleString()}${suffix}`;
  }
  if (typeof value === "string") return value.trim() || null;
  if (typeof value === "boolean") return value ? "Yes" : null;
  if (value === null || value === undefined) return null;
  return String(value);
}

function normalizeStats(raw) {
  if (raw === null || raw === undefined || raw === "") return [];
  let data = raw;
  if (typeof data === "string") {
    try {
      data = JSON.parse(data);
    } catch (_) {
      return [{ label: "", value: data }];
    }
  }
  const lines = [];
  const push = (key, value) => {
    const text = statValueText(String(key), value);
    if (text !== null) lines.push({ label: statLabel(key), value: text });
  };
  if (Array.isArray(data)) {
    for (const entry of data) {
      if (typeof entry === "string") {
        if (entry.trim()) lines.push({ label: "", value: entry.trim() });
      } else if (entry && typeof entry === "object") {
        const key = entry.key ?? entry.stat ?? entry.name ?? entry.label;
        if (key !== undefined && key !== null && key !== "") {
          push(key, entry.value ?? entry.amount ?? entry.rating ?? "");
        } else if (typeof entry.text === "string" && entry.text.trim()) {
          lines.push({ label: "", value: entry.text.trim() });
        }
      }
    }
    return lines;
  }
  if (data && typeof data === "object") {
    for (const [key, value] of Object.entries(data)) {
      if (value === null || value === undefined || value === "") continue;
      if (typeof value === "object" && !Array.isArray(value)) {
        push(key, value.value ?? value.amount ?? value.rating ?? "");
      } else {
        push(key, value);
      }
    }
  }
  return lines;
}

function humanizeTraitKey(key) {
  const text = String(key ?? "")
    .replace(/([a-z0-9])([A-Z])/g, "$1 $2")
    .replace(/[_-]+/g, " ")
    .trim()
    .replace(/\b[a-z]/g, (letter) => letter.toUpperCase());
  return text || "Trait";
}

// Non-equipment traits arrive as an object (or JSON string on older rows):
// {bag_slots, mana_restore, health_restore, duration_sec}. Unknown numeric
// keys still render with a humanised label.
function normalizeTraits(raw) {
  if (raw === null || raw === undefined || raw === "") return [];
  let data = raw;
  if (typeof data === "string") {
    try {
      data = JSON.parse(data);
    } catch (_) {
      return [];
    }
  }
  if (!data || typeof data !== "object" || Array.isArray(data)) return [];
  const traits = [];
  const push = (label, value, colon) => traits.push({ label, value, colon });
  const amount = (value) => {
    const number = Number(value);
    return Number.isFinite(number) && number > 0 ? number : 0;
  };
  for (const [key, rawValue] of Object.entries(data)) {
    if (rawValue === null || rawValue === undefined || rawValue === "") continue;
    const value = rawValue && typeof rawValue === "object" && !Array.isArray(rawValue)
      ? (rawValue.value ?? rawValue.amount)
      : rawValue;
    if (value === null || value === undefined || value === "" || typeof value === "boolean") continue;
    switch (key) {
      case "bag_slots": {
        const slots = amount(value);
        if (slots === 0) continue;
        push("Bag slots", `${Math.round(slots).toLocaleString()}`, true);
        break;
      }
      case "mana_restore": {
        const mana = amount(value);
        if (mana === 0) continue;
        push("Restores", `${Math.round(mana).toLocaleString()} mana`, false);
        break;
      }
      case "health_restore": {
        const health = amount(value);
        if (health === 0) continue;
        push("Restores", `${Math.round(health).toLocaleString()} health`, false);
        break;
      }
      case "duration_sec": {
        const duration = amount(value);
        if (duration === 0) continue;
        push("Duration", `${Math.round(duration).toLocaleString()} sec`, true);
        break;
      }
      default: {
        const text = typeof value === "number" && Number.isFinite(value)
          ? Math.round(value).toLocaleString()
          : String(value).trim();
        if (!text) continue;
        push(humanizeTraitKey(key), text, true);
      }
    }
  }
  return traits;
}

function traitsFor(data, fallback) {
  const primary = normalizeTraits(data && data.traits);
  return primary.length ? primary : normalizeTraits(fallback && fallback.traits);
}

function traitsBlock(traits) {
  if (!traits || !traits.length) return null;
  const block = el("div", "card-traits");
  for (const trait of traits) {
    const chip = el("span", "trait-chip");
    chip.append(
      el("span", "trait-key", `${trait.label}${trait.colon ? ":" : ""}`),
      " ",
      el("strong", "trait-value", trait.value),
    );
    block.append(chip);
  }
  return block;
}

function safeColor(value) {
  if (typeof value !== "string") return "";
  const color = value.trim();
  if (/^#[0-9a-f]{3,8}$/i.test(color)) return color;
  if (/^[a-z]{3,20}$/i.test(color)) return color;
  return "";
}

function detailEntries(details) {
  const lines = [];
  if (!details) return lines;

  if (typeof details === "string") {
    const trimmed = details.trim();
    if (trimmed.startsWith("{") || trimmed.startsWith("[")) {
      try {
        return detailEntries(JSON.parse(trimmed));
      } catch (_) { /* plain text below */ }
    }
    if (trimmed) lines.push({ text: details });
    return lines;
  }
  if (typeof details === "number" || typeof details === "boolean") {
    lines.push({ text: String(details) });
    return lines;
  }

  let list = null;
  if (Array.isArray(details)) {
    list = details;
  } else if (typeof details === "object") {
    if (Array.isArray(details.lines)) list = details.lines;
    else if (typeof details.lines === "string") list = [details.lines];
    else if (Array.isArray(details.tooltip)) list = details.tooltip;
    else if (typeof details.tooltip === "string") list = [details.tooltip];
    else if (Array.isArray(details.text)) list = details.text;
    else if (typeof details.text === "string") list = [details.text];
  }

  for (const entry of list || []) {
    if (typeof entry === "string") {
      const text = entry.trim();
      if (text && !/retrieving item information/i.test(text)) lines.push({ text });
      continue;
    }
    if (typeof entry === "number" || typeof entry === "boolean") {
      lines.push({ text: String(entry) });
      continue;
    }
    if (!entry || typeof entry !== "object") continue;
    if (Number(entry.type) === 41) continue;
    if (typeof entry.left === "string" && /retrieving item information/i.test(entry.left)) continue;
    if (typeof entry.text === "string" && /retrieving item information/i.test(entry.text)) continue;
    if (typeof entry.text === "string" || typeof entry.color === "string") {
      const label = entry.label ?? entry.left ?? entry.name;
      const value = entry.value ?? entry.right ?? entry.amount;
      if (label !== undefined && label !== null && label !== "") {
        lines.push({
          label: String(label),
          value: value === undefined || value === null ? "" : String(value),
          color: entry.color,
        });
      } else if (typeof entry.text === "string") {
        lines.push({ text: entry.text, color: entry.color });
      } else if (value !== undefined && value !== null) {
        lines.push({ text: String(value), color: entry.color });
      }
      continue;
    }
    const label = entry.label ?? entry.left ?? entry.name ?? entry.key;
    const value = entry.value ?? entry.right ?? entry.amount ?? entry.rating;
    if (label === undefined || label === null || label === "") {
      if (value !== undefined && value !== null) {
        lines.push({ text: String(value), color: entry.color });
      }
      continue;
    }
    lines.push({
      label: String(label),
      value: value === undefined || value === null ? "" : String(value),
      color: entry.color,
    });
  }

  if (details && typeof details === "object" && !Array.isArray(details)) {
    const extras = [
      "equip", "equip_text", "use", "use_text", "spells", "set",
      "set_bonus", "requirements", "note",
    ];
    for (const key of extras) {
      const value = details[key];
      const values = Array.isArray(value) ? value : [value];
      for (const entry of values) {
        if (typeof entry === "string" && entry.trim()) {
          lines.push({ text: entry.trim() });
        }
      }
    }
  }

  return lines;
}

function unknownDetailJSON(details) {
  if (!details || typeof details !== "object" || Array.isArray(details)) return "";
  const rest = {};
  for (const [key, value] of Object.entries(details)) {
    if (!DETAIL_KNOWN_KEYS.has(key) && value !== null && value !== undefined) {
      rest[key] = value;
    }
  }
  if (!Object.keys(rest).length) return "";
  try {
    return JSON.stringify(rest, null, 2);
  } catch (_) {
    return "";
  }
}

function detailDescription(details) {
  if (!details || typeof details !== "object" || Array.isArray(details)) return "";
  for (const key of ["description", "flavor", "flavor_text"]) {
    if (typeof details[key] === "string" && details[key].trim()) {
      return details[key].trim();
    }
  }
  return "";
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
  if (response.status === 204) {
    return null;
  }
  if (!response.ok) {
    let message = response.statusText;
    try {
      const body = await response.json();
      if (body.error) message = body.error;
    } catch (_) { /* keep status text */ }
    throw new Error(message);
  }
  return response.json();
}

async function loadLive() {
  try {
    const data = await api("/v1/live");
    const count = Number(data.live_clients) || 0;
    const el = $("#live");
    el.textContent = `${count} live`;
    el.title = `${count} companion${count === 1 ? "" : "s"} requested a login code in the last 10 minutes`;
    el.hidden = false;
  } catch (_) {
    $("#live").hidden = true;
  }
}

async function loadMeta() {
  const markets = await api("/v1/meta");
  const select = $("#market");
  select.innerHTML = "";
  if (!markets.length) {
    $("#meta").textContent = "No snapshots yet";
    loadFacets();
    return;
  }
  for (const market of markets) {
    const option = document.createElement("option");
    option.value = market.market;
    option.textContent = market.market;
    select.append(option);
  }
  if (!markets.some((market) => market.market === state.market)) {
    const preferred = markets.find((market) => market.market === "eu:pve:horde");
    state.market = (preferred || markets[0]).market;
  }
  select.value = state.market;

  const selected = markets.find((market) => market.market === state.market);
  if (selected) {
    const meta = $("#meta");
    meta.textContent =
      `${selected.items.toLocaleString()} items · ${ageText(selected.last_scan)}`;
    meta.title =
      `${selected.market} · snapshot v${selected.version} · last scan ${ageText(selected.last_scan)}`;
  }
  loadFacets();
}

function starButton(item) {
  const button = document.createElement("button");
  button.type = "button";
  button.className = "star" + (state.watch.has(item.key) ? " on" : "");
  button.textContent = state.watch.has(item.key) ? "★" : "☆";
  button.title = state.watch.has(item.key) ? "Remove from watchlist" : "Add to watchlist";
  button.addEventListener("click", (event) => {
    event.stopPropagation();
    toggleWatch(item.key);
  });
  return button;
}

function renderPager() {
  const pager = $("#pager");
  const total = state.total;
  if (!total) {
    pager.hidden = true;
    return;
  }
  const pages = Math.max(1, Math.ceil(total / PAGE_SIZE));
  const page = Math.min(state.page, pages);
  const start = (page - 1) * PAGE_SIZE + 1;
  const end = Math.min(total, page * PAGE_SIZE);
  $("#page-label").textContent =
    `${start.toLocaleString()}–${end.toLocaleString()} of ${total.toLocaleString()}`;
  $("#page-of").textContent = `page ${page} / ${pages}`;
  $("#prev-page").disabled = page <= 1;
  $("#next-page").disabled = page >= pages;
  pager.hidden = false;
}

function renderResults() {
  const container = $("#results");
  if (!cardState.pinned) hideCard();
  const watchOnly = $("#watch-only").checked;
  const rows = state.results.filter((item) => !watchOnly || state.watch.has(item.key));
  const totalLabel = state.total.toLocaleString();
  $("#status").textContent = watchOnly
    ? `${rows.length} watched on this page · ${totalLabel} match${state.total === 1 ? "" : "es"}`
    : `${totalLabel} match${state.total === 1 ? "" : "es"} · showing ${rows.length}`;

  renderPager();

  if (!rows.length) {
    container.innerHTML = "";
    const empty = document.createElement("p");
    empty.className = "empty";
    empty.textContent = watchOnly
      ? "No watched items on this page."
      : "No items found. Try loosening the filters.";
    container.append(empty);
    return;
  }

  const table = document.createElement("table");
  table.className = "items-table";
  const head = document.createElement("thead");
  const headRow = document.createElement("tr");
  const columnLabels = ["", "Item", "AH buy", "Vendor sell", "Vendor buy", "Qty", "Age"];
  columnLabels.forEach((label, index) => {
    const th = document.createElement("th");
    th.textContent = label;
    if (index > 1) th.className = "num";
    headRow.append(th);
  });
  head.append(headRow);
  table.append(head);

  const body = document.createElement("tbody");
  for (const item of rows) {
    const nonAuction = isNonAuction(item);
    const row = document.createElement("tr");
    row.className = "row" + (nonAuction ? " non-auction" : "") +
      (state.selected && state.selected.key === item.key ? " active" : "");
    row.tabIndex = 0;
    row.addEventListener("click", (event) => selectItem(item, event.clientX, event.clientY));
    row.addEventListener("keydown", (event) => {
      if (event.key !== "Enter" && event.key !== " ") return;
      event.preventDefault();
      const rect = row.getBoundingClientRect();
      selectItem(item, rect.left + 28, Math.min(rect.top + rect.height, window.innerHeight - 24));
    });
    row.addEventListener("mouseenter", (event) => {
      scheduleHover(item, event.clientX, event.clientY);
    });
    row.addEventListener("mouseleave", cancelHover);
    row.addEventListener("focus", () => {
      if (cardState.pinned) return;
      const rect = row.getBoundingClientRect();
      scheduleHover(item, rect.left + 28, Math.min(rect.bottom, window.innerHeight - 24), 0);
    });
    row.addEventListener("blur", () => {
      if (!cardState.pinned) hideCard();
    });

    const starCell = document.createElement("td");
    starCell.append(starButton(item));
    row.append(starCell);

    const itemCell = document.createElement("td");
    const name = document.createElement("div");
    name.className = "item-name";
    name.textContent = itemName(item);
    name.style.color = qualityColor(item.quality);
    const sub = document.createElement("div");
    sub.className = "item-sub";
    const subBase = [
      itemLevel(item), `#${item.item_id}`, nonAuction ? "Not on AH" : "",
    ].filter(Boolean).join(" · ");
    sub.textContent = subBase;
    if (nonAuction && Array.isArray(item.sources) && item.sources.length) {
      const hint = rowSourceHint(item.sources[0]);
      if (hint) {
        sub.append(el("span", "item-sub-hint", ` · ${hint}`));
        sub.title = `${subBase} · ${hint}`;
      }
    }
    itemCell.append(name, sub);
    row.append(itemCell);

    const price = document.createElement("td");
    const ahPrice = nonAuction ? 0
      : firstPositivePrice(item.price);
    price.className = "price num" + (ahPrice ? "" : " price-dash") +
      (nonAuction ? " not-auction" : "");
    price.textContent = ahPrice ? money(ahPrice) : "—";
    price.title = nonAuction
      ? "Not on AH — not sold on the auction house"
      : "Current lowest auction house price";
    if (!nonAuction) {
      const rowConfidence = confidenceBadge(confidenceLevel(null, item), "row-confidence");
      if (rowConfidence) price.append(rowConfidence);
    }
    row.append(price);

    const vendorSell = document.createElement("td");
    const sellPrice = firstPositivePrice(item.vendor_price);
    vendorSell.className = "price num" +
      (sellPrice ? " vendor-sell" : " price-dash");
    vendorSell.textContent = sellPrice ? money(sellPrice) : "—";
    vendorSell.title = "Gold you receive selling to a vendor";
    row.append(vendorSell);

    const sources = Array.isArray(item.sources) ? item.sources : [];
    const vendorBuy = document.createElement("td");
    const buyPrice = vendorBuyPrice(sources);
    vendorBuy.className = "price num" +
      (buyPrice ? " vendor-buy" : " price-dash");
    vendorBuy.textContent = buyPrice ? money(buyPrice) : "—";
    vendorBuy.title = vendorBuyTitle(sources);
    row.append(vendorBuy);

    const qty = document.createElement("td");
    qty.className = "qty num";
    qty.textContent = nonAuction ? "—" : (item.quantity || 0).toLocaleString();
    row.append(qty);

    const scanned = document.createElement("td");
    scanned.className = "age num";
    scanned.textContent = nonAuction ? "—" : ageText(item.scanned);
    row.append(scanned);

    body.append(row);
  }
  table.append(body);
  container.innerHTML = "";
  container.append(table);
}

function getDetail(item) {
  const cacheKey = `${state.market}|${item.key}`;
  const cached = detailCache.get(cacheKey);
  if (cached) return cached;
  const request = api("/v1/item/detail", { market: state.market, key: item.key, locale: userLocale() })
    .catch((error) => {
      detailCache.delete(cacheKey);
      throw error;
    });
  detailCache.set(cacheKey, request);
  return request;
}

// ---------- Variant selector ----------

function keyItemID(key) {
  const parts = String(key || "").split(":");
  if (parts[0] !== "i" && parts[0] !== "g") return 0;
  const id = Number(parts[1]);
  return Number.isFinite(id) && id > 0 ? id : 0;
}

// One item ID can have several price keys (i:<id>, g:<id>:0, g:<id>:<level>).
// They are grouped by effective level: an explicit level in the key wins,
// then the item's metadata level, and 0 means the base variant.
function effectiveLevel(item, fallbackLevel) {
  const fromKey = levelFromKey(item && item.key);
  if (fromKey > 0) return fromKey;
  const meta = Number(item && item.item_level) || Number(fallbackLevel) || 0;
  return meta > 0 ? Math.floor(meta) : 0;
}

function variantLabel(level) {
  return level > 0 ? `ilvl ${level}` : "Base";
}

// When two keys resolve to the same level, prefer the explicit level key,
// then the level-0 key, then a plain item key.
function variantRank(key) {
  const parts = String(key || "").split(":");
  if (parts[0] === "g") return Number(parts[2]) > 0 ? 0 : 1;
  return 2;
}

function preferredVariant(candidate, current) {
  if (candidate.rank !== current.rank) return candidate.rank < current.rank;
  if (candidate.price !== current.price) return candidate.price < current.price;
  return candidate.quantity > current.quantity;
}

function buildVariants(items, itemID) {
  const byLevel = new Map();
  for (const raw of items || []) {
    if (!raw || !raw.key) continue;
    if (itemID && keyItemID(raw.key) !== itemID) continue;
    const level = effectiveLevel(raw);
    const entry = {
      ...raw,
      level,
      label: variantLabel(level),
      rank: variantRank(raw.key),
      price: Number(raw.price) || 0,
      quantity: Number(raw.quantity) || 0,
    };
    const current = byLevel.get(level);
    if (!current || preferredVariant(entry, current)) byLevel.set(level, entry);
  }
  return [...byLevel.values()].sort((a, b) => a.level - b.level);
}

function getVariants(item) {
  const itemID = Number(item && item.item_id) || keyItemID(item && item.key);
  if (!itemID) return Promise.resolve([]);
  const cacheKey = `${state.market}|${itemID}`;
  const cached = variantCache.get(cacheKey);
  if (cached) return cached;
  const request = api("/v1/items", { market: state.market, q: itemID, limit: 200, locale: userLocale() })
    .then((data) => buildVariants(data && data.items, itemID))
    .catch((error) => {
      variantCache.delete(cacheKey);
      throw error;
    });
  variantCache.set(cacheKey, request);
  return request;
}

function selectVariant(item, surface) {
  if (!item || !item.key) return;
  if (state.selected && state.selected.key === item.key) return;
  const card = cardElement();
  if (card && !card.hidden) cardState.restoreScroll = card.scrollTop;
  variantFocus.surface = surface || "detail";
  variantFocus.level = effectiveLevel(item);
  variantFocus.itemID = Number(item.item_id) || keyItemID(item.key);
  variantFocus.expires = Date.now() + 2500;
  selectItem(item, cardState.x, cardState.y);
}

function variantSection(options) {
  const interactive = Boolean(options.interactive);
  const surface = options.surface;
  const activeLevel = Number(options.activeLevel) || 0;
  const itemID = Number(options.item && options.item.item_id) ||
    keyItemID(options.item && options.item.key);

  const box = el("div", "variants");
  box.hidden = true;
  const head = el("div", "variants-head");
  const count = el("span", "variants-count");
  head.append(el("span", "", "Variants"), count);
  const list = el("div", "variant-list");
  if (interactive) {
    list.setAttribute("role", "group");
    list.setAttribute("aria-label", "Item variants");
  }
  box.append(head, list);

  getVariants(options.item).then((variants) => {
    if (!variants.length || variants.length < 2 || !box.isConnected) return;
    count.textContent = `${variants.length} levels`;
    let activeEntry = null;
    for (const variant of variants) {
      const active = variant.level === activeLevel;
      const entry = document.createElement(interactive ? "button" : "div");
      entry.className = "variant" + (active ? " is-active" : "");
      const quantity = (variant.quantity || 0).toLocaleString();
      entry.append(
        el("span", "variant-level", variant.label),
        el("span", "variant-price", money(variant.price)),
        el("span", "variant-qty", quantity),
      );
      entry.title = `${variant.label} · ${money(variant.price)} · ${quantity} available`;
      if (interactive) {
        entry.type = "button";
        entry.setAttribute("aria-pressed", String(active));
        entry.setAttribute("aria-label",
          `${variant.label}, ${money(variant.price)}, ${quantity} in stock`);
        entry.addEventListener("click", (event) => {
          // Keep the document click handler from closing the pinned card when
          // the click target is replaced by the re-render.
          event.preventDefault();
          event.stopPropagation();
          selectVariant(variant, surface);
        });
      }
      if (active) activeEntry = entry;
      list.append(entry);
    }
    box.hidden = false;
    if (activeEntry && list.scrollHeight > list.clientHeight) {
      list.scrollTop = Math.max(0,
        activeEntry.offsetTop - (list.clientHeight - activeEntry.offsetHeight) / 2);
    }
    if (list.scrollHeight > list.clientHeight) {
      const syncMore = () => {
        const remaining = list.scrollHeight - list.clientHeight - list.scrollTop;
        list.classList.toggle("has-more", remaining > 2);
      };
      list.addEventListener("scroll", syncMore, { passive: true });
      syncMore();
    }
    if (interactive && variantFocus.surface === surface &&
        variantFocus.itemID === itemID && variantFocus.level === activeLevel &&
        Date.now() < variantFocus.expires) {
      variantFocus.surface = "";
      const target = activeEntry || list.querySelector(".variant");
      if (target) target.focus({ preventScroll: true });
    }
    if (typeof options.onGrow === "function") options.onGrow();
  }).catch(() => { /* variants are a bonus; leave the rest of the card intact */ });

  return box;
}

function cardElement() {
  if (!cardState.el) cardState.el = $("#item-card");
  return cardState.el;
}

function scheduleHover(item, x, y, delay = 140) {
  clearTimeout(cardState.timer);
  if (cardState.pinned) return;
  cardState.timer = setTimeout(() => {
    if (cardState.pinned) return;
    showCard(item, x, y, false);
  }, delay);
}

function cancelHover() {
  clearTimeout(cardState.timer);
  if (cardState.pinned) return;
  hideCard();
}

function hideCard() {
  clearTimeout(cardState.timer);
  cardState.token++;
  cardState.pinned = false;
  cardState.restoreScroll = null;
  const card = cardElement();
  if (!card) return;
  card.hidden = true;
  card.classList.remove("pinned");
}

function showCard(item, x, y, pinned) {
  const card = cardElement();
  if (!card) return;
  clearTimeout(cardState.timer);
  cardState.pinned = Boolean(pinned);
  cardState.key = item.key;
  cardState.x = Number(x) || window.innerWidth / 2;
  cardState.y = Number(y) || window.innerHeight / 3;
  const token = ++cardState.token;

  card.hidden = false;
  card.classList.toggle("pinned", cardState.pinned);
  card.textContent = "";

  const head = el("div", "card-head");
  const name = el("div", "card-name", itemName(item));
  name.style.color = qualityColor(item.quality);
  head.append(name);
  if (cardState.pinned) {
    const close = el("button", "card-close", "×");
    close.type = "button";
    close.setAttribute("aria-label", "Close item details");
    close.addEventListener("click", hideCard);
    head.append(close);
  }
  card.append(head, el("div", "card-loading", "Loading item details…"));
  placeCard(cardState.x, cardState.y);

  getDetail(item).then((detail) => {
    if (token !== cardState.token) return;
    paintCard(detail, item);
    placeCard(cardState.x, cardState.y);
  }).catch((error) => {
    if (token !== cardState.token) return;
    card.textContent = "";
    card.append(el("p", "error", error.message || "Item details unavailable."));
    placeCard(cardState.x, cardState.y);
  });
}

function placeCard(x, y) {
  const card = cardElement();
  if (!card || card.hidden) return;
  const pad = 12;
  const gap = 16;
  const width = card.offsetWidth;
  const height = card.offsetHeight;
  let left = x + gap;
  let top = y + gap;
  if (left + width > window.innerWidth - pad) left = x - width - gap;
  if (top + height > window.innerHeight - pad) top = y - height - gap;
  left = Math.min(Math.max(pad, left), Math.max(pad, window.innerWidth - width - pad));
  top = Math.min(Math.max(pad, top), Math.max(pad, window.innerHeight - height - pad));
  card.style.left = `${left}px`;
  card.style.top = `${top}px`;
}

function priceGridCell(label, value, options) {
  const opts = options || {};
  const className = [
    opts.main ? "card-price-main" : "",
    opts.className || "",
  ].filter(Boolean).join(" ");
  const wrap = el("div", className);
  wrap.append(el("span", "", label), el("strong", "", value));
  if (opts.title) wrap.title = opts.title;
  return wrap;
}

function currentCell(label, value, className, title) {
  const cell = el("div", className || "");
  cell.append(el("strong", "", value), el("span", "", label));
  if (title) cell.title = title;
  return cell;
}

// Shared item metadata block for the hover card and the detail pane. Every
// field is optional so older snapshots and partial search rows still render.
function metadataNodes(info, fallbackItem) {
  const data = info || {};
  const fallback = fallbackItem || {};
  const read = (key) => (
    data[key] !== undefined && data[key] !== null ? data[key] : fallback[key]
  );
  const nodes = [];

  const qualityValue = read("quality");
  const qualityKnown = qualityValue !== undefined && qualityValue !== null &&
    qualityValue !== "" && Number.isFinite(Number(qualityValue));
  const quality = qualityKnown ? Number(qualityValue) : -1;
  const subParts = [];
  if (qualityKnown && QUALITY_NAMES[quality]) subParts.push(QUALITY_NAMES[quality]);
  const type = typeLine({
    class_id: read("class_id"),
    subclass_id: read("subclass_id"),
    inventory_type: read("inventory_type"),
    equip_loc: read("equip_loc"),
  });
  if (type) subParts.push(type);
  if (subParts.length) nodes.push(el("div", "card-sub", subParts.join(" · ")));

  const itemLevelValue = Number(read("item_level")) ||
    levelFromKey(fallback.key);
  if (itemLevelValue > 0) {
    nodes.push(el("div", "card-line gold", `Item Level ${itemLevelValue}`));
  }

  const bindType = read("bind_type");
  if (bindType !== undefined && bindType !== null && Number(bindType) > 0) {
    nodes.push(el("div", "card-line muted",
      BIND_TYPES[bindType] || `Bind type ${bindType}`));
  }
  if (read("unique_item")) nodes.push(el("div", "card-line muted", "Unique"));

  const armor = Number(read("armor")) || 0;
  if (armor > 0) {
    nodes.push(el("div", "card-line", `${armor.toLocaleString()} Armor`));
  }

  const damageMin = Number(read("damage_min")) || 0;
  const damageMax = Number(read("damage_max")) || 0;
  if (damageMin || damageMax) {
    nodes.push(el("div", "card-line",
      `${damageMin.toLocaleString()}–${damageMax.toLocaleString()} Damage`));
    const delay = Number(read("delay")) || 0;
    if (delay > 0) {
      const speed = delay / 1000;
      const dps = ((damageMin + damageMax) / 2) / speed;
      nodes.push(el("div", "card-line muted",
        `Speed ${speed.toFixed(2)} · (${dps.toFixed(1)} damage per second)`));
    }
  }

  const stats = normalizeStats(read("stats"));
  if (stats.length) {
    const block = el("div", "card-stats");
    for (const stat of stats) {
      const row = el("div", "card-stat");
      row.append(el("span", "stat-label", stat.label),
        el("span", "stat-value", stat.value));
      block.append(row);
    }
    nodes.push(block);
  }

  const traitBlock = traitsBlock(traitsFor(data, fallback));
  if (traitBlock) nodes.push(traitBlock);

  const detailsValue = read("details");
  const entries = detailEntries(detailsValue);
  if (entries.length) {
    const block = el("div", "card-details");
    for (const entry of entries) {
      const line = el("div", "card-detail-line");
      const color = safeColor(entry.color);
      if (color) line.style.color = color;
      if (entry.label) {
        line.append(el("span", "detail-left", entry.label),
          el("span", "detail-right", entry.value));
      } else {
        line.textContent = entry.text || "";
      }
      block.append(line);
    }
    nodes.push(block);
  }

  const description = detailDescription(detailsValue);
  if (description) nodes.push(el("div", "card-description", description));

  const fallbackJSON = unknownDetailJSON(detailsValue);
  if (fallbackJSON) {
    const pre = el("pre", "card-pre");
    pre.textContent = fallbackJSON;
    nodes.push(pre);
  }

  const requiredLevel = Number(read("required_level")) || 0;
  if (requiredLevel > 0) {
    nodes.push(el("div", "card-line muted", `Requires level ${requiredLevel}`));
  }
  const maxStack = Number(read("max_stack")) || 0;
  if (maxStack > 1) {
    nodes.push(el("div", "card-line muted",
      `Max stack: ${maxStack.toLocaleString()}`));
  }
  return nodes;
}

function paintCard(detail, fallbackItem) {
  const card = cardElement();
  if (!card) return;
  const info = detail || {};
  const name = info.name || (fallbackItem && fallbackItem.name) ||
    itemName(fallbackItem);
  const quality = typeof info.quality === "number" ? info.quality : Number(fallbackItem.quality) || 0;
  const itemLevelValue = Number(info.item_level) || Number(fallbackItem.item_level) ||
    levelFromKey(fallbackItem.key);

  card.textContent = "";

  const head = el("div", "card-head");
  const nameEl = el("div", "card-name", name);
  nameEl.style.color = qualityColor(quality);
  head.append(nameEl);
  if (cardState.pinned) {
    const close = el("button", "card-close", "×");
    close.type = "button";
    close.setAttribute("aria-label", "Close item details");
    close.addEventListener("click", hideCard);
    head.append(close);
  }
  card.append(head);

  for (const node of metadataNodes(info, fallbackItem)) card.append(node);

  const detailSources = Array.isArray(info.sources) ? info.sources : [];
  const fallbackSources = Array.isArray(fallbackItem.sources) ? fallbackItem.sources : [];
  const sources = detailSources.length ? detailSources : fallbackSources;
  const sourcesEl = sourcesBlock(sources);
  if (sourcesEl) card.append(sourcesEl);

  const price = firstPositivePrice(info.price, fallbackItem.price);
  const quantity = Number(info.quantity ?? fallbackItem.quantity) || 0;
  const listings = Number(info.listings ?? fallbackItem.listings) || 0;
  const scanned = Number(info.scanned ?? fallbackItem.scanned) || 0;
  const vendorPrice = firstPositivePrice(info.vendor_price, fallbackItem.vendor_price);
  const vendorBuy = vendorBuyPrice(sources);
  card.append(variantSection({
    item: fallbackItem,
    activeLevel: effectiveLevel({ key: fallbackItem.key, item_level: itemLevelValue }),
    interactive: cardState.pinned,
    surface: "card",
    onGrow: () => {
      if (cardState.el && !cardState.el.hidden) placeCard(cardState.x, cardState.y);
    },
  }));
  const vendorSellCell = () => priceGridCell("Vendor sell", money(vendorPrice), {
    className: "vendor-sell",
    title: "Gold you receive selling to a vendor",
  });
  const vendorBuyCell = () => priceGridCell("Vendor buy", money(vendorBuy), {
    className: "vendor-buy",
    title: vendorBuyTitle(sources),
  });
  if (detailOnAuction(info, fallbackItem)) {
    const grid = el("div", "card-price");
    grid.append(priceGridCell("AH buy", price > 0 ? money(price) : "—", {
      main: true,
      className: price > 0 ? "" : "price-dash",
      title: "Current lowest auction house price",
    }));
    if (vendorPrice > 0) grid.append(vendorSellCell());
    if (vendorBuy > 0) grid.append(vendorBuyCell());
    grid.append(
      priceGridCell("Quantity", quantity.toLocaleString()),
      priceGridCell("Listings", listings.toLocaleString()),
      priceGridCell("Scanned", ageText(scanned)),
    );
    const cardConfidence = confidenceLevel(info, fallbackItem);
    if (cardConfidence) {
      grid.append(priceGridCell("Confidence", confidenceLabel(cardConfidence), {
        className: `confidence-cell confidence-${cardConfidence}`,
        title: confidenceTitle(cardConfidence),
      }));
    }
    card.append(grid);
  } else if (vendorPrice > 0 || vendorBuy > 0) {
    const grid = el("div", "card-price card-price-non-auction");
    grid.append(priceGridCell("AH buy", "Not on AH", {
      main: true,
      className: "price-na",
      title: "Not sold on the auction house",
    }));
    if (vendorPrice > 0) grid.append(vendorSellCell());
    if (vendorBuy > 0) grid.append(vendorBuyCell());
    card.append(grid);
  } else {
    card.append(el("div", "card-not-auction", "Not sold on the auction house"));
  }

  const craftEl = craftCostBlock(info.craft_costs);
  if (craftEl) card.append(craftEl);

  if (cardState.restoreScroll != null) {
    card.scrollTop = cardState.restoreScroll;
    cardState.restoreScroll = null;
  }
}

function selectItem(item, x, y) {
  state.selected = item;
  renderResults();
  renderDetail(item);
  const anchorX = typeof x === "number" ? x : Math.max(24, Math.min(window.innerWidth - 40, window.innerWidth / 2));
  const anchorY = typeof y === "number" ? y : 120;
  showCard(item, anchorX, anchorY, true);
}

function detailSourcesFor(info, item) {
  const detailSources = info && Array.isArray(info.sources) ? info.sources : [];
  const itemSources = item && Array.isArray(item.sources) ? item.sources : [];
  return detailSources.length ? detailSources : itemSources;
}

function renderSourcesHost(host, sources) {
  host.textContent = "";
  const block = sourcesBlock(sources);
  if (block) host.append(block);
}

function renderDetailPrices(host, item, info, nonAuction) {
  host.textContent = "";
  const data = info || {};
  const sources = detailSourcesFor(data, item);
  const vendorPrice = firstPositivePrice(data.vendor_price, item && item.vendor_price);
  const vendorBuy = vendorBuyPrice(sources);
  const current = el("div", "current");

  if (nonAuction) {
    current.append(currentCell("AH buy", "Not on AH", "price-na",
      "Not sold on the auction house"));
    if (vendorPrice > 0) {
      current.append(currentCell("Vendor sell", money(vendorPrice), "vendor-sell",
        "Gold you receive selling to a vendor"));
    }
    if (vendorBuy > 0) {
      current.append(currentCell("Vendor buy", money(vendorBuy), "vendor-buy",
        vendorBuyTitle(sources)));
    }
    host.append(current);
    return;
  }

  const price = firstPositivePrice(data.price, item && item.price);
  current.append(currentCell("AH buy", price > 0 ? money(price) : "—",
    price > 0 ? "" : "price-dash", "Current lowest auction house price"));
  if (vendorPrice > 0) {
    current.append(currentCell("Vendor sell", money(vendorPrice), "vendor-sell",
      "Gold you receive selling to a vendor"));
  }
  if (vendorBuy > 0) {
    current.append(currentCell("Vendor buy", money(vendorBuy), "vendor-buy",
      vendorBuyTitle(sources)));
  }
  const quantity = Number(data.quantity ?? (item && item.quantity)) || 0;
  const listings = Number(data.listings ?? (item && item.listings)) || 0;
  const scanned = Number(data.scanned ?? (item && item.scanned)) || 0;
  current.append(
    currentCell("Quantity", quantity.toLocaleString()),
    currentCell("Listings", listings.toLocaleString()),
    currentCell("Scanned", ageText(scanned)),
  );
  const detailConfidence = confidenceLevel(data, item);
  if (detailConfidence) {
    current.append(currentCell(confidenceLabel(detailConfidence), "Confidence",
      `confidence-cell confidence-${detailConfidence}`, confidenceTitle(detailConfidence)));
  }
  host.append(current);
}

function renderDetail(item) {
  const detail = $("#detail");
  detail.innerHTML = "";
  const token = ++detailRenderToken;

  const heading = document.createElement("h2");
  heading.className = "detail-heading";
  heading.dataset.noI18n = "1";
  heading.textContent = itemName(item);
  heading.style.color = QUALITY[item.quality] || "#ffffff";

  const key = document.createElement("div");
  key.className = "key";
  key.textContent = item.key;

  const nonAuction = isNonAuction(item);
  const watch = document.createElement("button");
  watch.type = "button";
  watch.textContent = state.watch.has(item.key) ? "★ Watching" : "☆ Watch";
  watch.addEventListener("click", () => toggleWatch(item.key));

  detail.append(heading, key);
  const priceHost = el("div", "detail-prices");
  const sourcesHost = el("div", "detail-sources");
  const craftHost = el("div", "detail-craft");
  if (nonAuction) {
    const metaHost = el("div", "detail-meta");
    metaHost.append(el("div", "card-loading", "Loading item details…"));
    detail.append(priceHost, metaHost, sourcesHost, craftHost);
    renderDetailPrices(priceHost, item, null, true);
    renderSourcesHost(sourcesHost, item.sources);
    detail.append(variantSection({
      item,
      activeLevel: effectiveLevel(item),
      interactive: true,
      surface: "detail",
    }));
    detail.append(watch);

    // Off-auction items still have full item metadata and vendor sources;
    // fetch the detail once (cached by market/key) without touching history
    // or cross-market listings.
    getDetail(item).then((info) => {
      if (token !== detailRenderToken || !state.selected ||
          state.selected.key !== item.key) return;
      const data = info || {};
      const detailName = data.name || item.name;
      if (detailName) heading.textContent = detailName;
      if (typeof data.quality === "number" && QUALITY[data.quality]) {
        heading.style.color = qualityColor(data.quality);
      }
      metaHost.textContent = "";
      const nodes = metadataNodes(data, item);
      if (nodes.length) {
        metaHost.append(...nodes);
      } else {
        metaHost.append(el("div", "card-line muted", "No extra item details yet."));
      }
      renderDetailPrices(priceHost, item, data, true);
      renderSourcesHost(sourcesHost, detailSourcesFor(data, item));
      renderCraftCosts(craftHost, data.craft_costs);
    }).catch((error) => {
      if (token !== detailRenderToken || !state.selected ||
          state.selected.key !== item.key) return;
      metaHost.textContent = "";
      metaHost.append(el("p", "error", error.message || "Item details unavailable."));
    });
    return;
  }

  const traitsHost = el("div", "detail-traits");
  detail.append(traitsHost, priceHost);
  renderDetailPrices(priceHost, item, null, false);
  renderSourcesHost(sourcesHost, item.sources);
  detail.append(sourcesHost, craftHost);
  const currentTraits = traitsFor(item, item);
  const initialTraits = traitsBlock(currentTraits);
  if (initialTraits) traitsHost.append(initialTraits);
  getDetail(item).then((info) => {
    if (token !== detailRenderToken || !state.selected ||
        state.selected.key !== item.key) return;
    const block = traitsBlock(traitsFor(info, item));
    if (block) {
      traitsHost.textContent = "";
      traitsHost.append(block);
    }
    renderSourcesHost(sourcesHost, detailSourcesFor(info, item));
    renderCraftCosts(craftHost, info.craft_costs);
  }).catch(() => { /* traits are optional; the card shows fetch errors */ });
  detail.append(variantSection({
    item,
    activeLevel: effectiveLevel(item),
    interactive: true,
    surface: "detail",
  }));
  detail.append(watch);
  const chartTitle = document.createElement("h3");
  const rangeLabel = state.range === "12h" ? "12h · 1-minute buckets"
    : state.range === "7d" ? "7d · 15-minute buckets"
    : "all · hourly buckets";
  chartTitle.textContent = "Price history · " + rangeLabel;
  const ranges = document.createElement("div");
  ranges.className = "range-tabs";
  for (const [value, label] of [["12h", "12h"], ["7d", "7d"], ["all", "All"]]) {
    const button = document.createElement("button");
    button.type = "button";
    button.textContent = label;
    if (state.range === value) button.classList.add("active");
    button.addEventListener("click", () => {
      state.range = value;
      localStorage.setItem("tradepost-range", value);
      if (state.selected) renderDetail(state.selected);
    });
    ranges.append(button);
  }
  const chart = document.createElement("div");
  chart.className = "chart-wrap";
  chart.textContent = "Loading history…";
  const marketsTitle = document.createElement("h3");
  marketsTitle.textContent = "Markets";
  const markets = document.createElement("div");
  markets.textContent = "Loading markets…";
  detail.append(chartTitle, ranges, chart, marketsTitle, markets);

  const requested = item.key;
  Promise.all([
    api("/v1/item/history", { market: state.market, key: item.key, range: state.range, locale: userLocale() }),
    api("/v1/item/markets", { key: item.key }),
  ]).then(([history, comparison]) => {
    if (token !== detailRenderToken || !state.selected ||
        state.selected.key !== requested) return;
    const points = history.points || [];
    chart.innerHTML = renderChart(points, history);
    wireChart(chart, points);
    const marketView = renderMarkets(comparison.markets || []);
    markets.textContent = "";
    if (typeof marketView === "string") {
      markets.innerHTML = marketView;
    } else {
      markets.append(marketView);
    }
  }).catch((error) => {
    if (token !== detailRenderToken) return;
    chart.innerHTML = `<p class="error">${escapeHTML(error.message)}</p>`;
    markets.innerHTML = "";
  });
}

function escapeHTML(value) {
  return String(value).replace(/[&<>"']/g, (char) => ({
    "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;",
  }[char]));
}

function renderChart(points, meta) {
  if (!points.length) {
    return `<p class="empty">No history in this range yet. New scans will build it.</p>`;
  }
  const width = 620;
  const height = 180;
  const pad = 16;
  const values = points.flatMap((point) => [point.min, point.max]);
  const min = Math.min(...values);
  const max = Math.max(...values);
  const span = Math.max(1, max - min);
  const x = (index) => points.length === 1
    ? width / 2
    : pad + index * (width - 2 * pad) / (points.length - 1);
  const y = (value) => height - pad - (value - min) / span * (height - 2 * pad);

  const maxLine = points.map((point, index) => `${x(index)},${y(point.max)}`).join(" ");
  const minLine = points.map((point, index) => `${x(index)},${y(point.min)}`).join(" ");
  const dots = points.length <= 300 ? points.map((point, index) => `
      <circle cx="${x(index)}" cy="${y(point.max)}" r="2.5" fill="#f0c040" />
      <circle cx="${x(index)}" cy="${y(point.min)}" r="2.5" fill="#4ade80" />`).join("") : "";
  const step = points.length > 1 ? (width - 2 * pad) / (points.length - 1) : (width - 2 * pad);
  const hits = points.map((_, index) => {
    const left = points.length === 1 ? pad : Math.max(pad, x(index) - step / 2);
    const right = points.length === 1 ? width - pad : Math.min(width - pad, x(index) + step / 2);
    return `<rect class="chart-hit" data-index="${index}" data-x="${x(index)}"
      data-max-y="${y(points[index].max)}" data-min-y="${y(points[index].min)}"
      x="${left}" y="${pad}" width="${Math.max(1, right - left)}" height="${height - 2 * pad}" />`;
  }).join("");
  const first = new Date(points[0].t * 1000);
  const last = new Date(points[points.length - 1].t * 1000);
  const range = meta && meta.range;
  const label = (date) => range === "12h"
    ? date.toLocaleTimeString([], { hour: "2-digit", minute: "2-digit" })
    : date.toLocaleDateString([], { month: "short", day: "numeric" });

  return `
    <div class="legend">
      <span><i style="background:#f0c040"></i>max ${money(max)}</span>
      <span><i style="background:#4ade80"></i>min ${money(min)}</span>
      <span class="chart-hint">hover for values</span>
    </div>
    <svg class="chart" viewBox="0 0 ${width} ${height}" role="img" aria-label="Price history">
      <line x1="${pad}" y1="${height - pad}" x2="${width - pad}" y2="${height - pad}" stroke="#2a3441" />
      <polyline fill="none" stroke="#f0c040" stroke-width="2" points="${maxLine}" />
      <polyline fill="none" stroke="#4ade80" stroke-width="2" points="${minLine}" />
      ${dots}
      <line class="chart-guide" x1="0" y1="${pad}" x2="0" y2="${height - pad}" />
      <circle class="chart-cursor-max" cx="0" cy="0" r="4" />
      <circle class="chart-cursor-min" cx="0" cy="0" r="4" />
      ${hits}
      <text x="${pad}" y="${height - 2}" fill="#8b98a8" font-size="11">${label(first)}</text>
      <text x="${width - pad}" y="${height - 2}" fill="#8b98a8" font-size="11" text-anchor="end">${label(last)}</text>
    </svg>
    <div class="chart-tip" hidden></div>`;
}

function wireChart(container, points) {
  const svg = container.querySelector("svg.chart");
  const tip = container.querySelector(".chart-tip");
  const guide = container.querySelector(".chart-guide");
  const maxDot = container.querySelector(".chart-cursor-max");
  const minDot = container.querySelector(".chart-cursor-min");
  if (!svg || !tip || !guide) return;

  const hide = () => {
    tip.hidden = true;
    guide.style.opacity = "0";
    maxDot.style.opacity = "0";
    minDot.style.opacity = "0";
  };

  svg.querySelectorAll(".chart-hit").forEach((hit) => {
    hit.addEventListener("mouseenter", (event) => {
      const index = Number(hit.getAttribute("data-index"));
      const point = points[index];
      if (!point) return;
      const time = new Date(point.t * 1000).toLocaleString([], {
        weekday: "short", month: "short", day: "numeric",
        hour: "2-digit", minute: "2-digit",
      });
      const samples = point.samples || 0;
      tip.innerHTML = `
        <div class="tip-time">${escapeHTML(time)}</div>
        <div class="tip-row"><span>Max</span><strong>${money(point.max)}</strong></div>
        <div class="tip-row"><span>Min</span><strong>${money(point.min)}</strong></div>
        <div class="tip-row"><span>Qty</span><strong>${(point.quantity || 0).toLocaleString()}</strong></div>
        <div class="tip-samples">${samples} sample${samples === 1 ? "" : "s"}</div>`;
      tip.hidden = false;
      const x = hit.getAttribute("data-x");
      guide.setAttribute("x1", x);
      guide.setAttribute("x2", x);
      guide.style.opacity = "1";
      maxDot.setAttribute("cx", x);
      maxDot.setAttribute("cy", hit.getAttribute("data-max-y"));
      maxDot.style.opacity = "1";
      minDot.setAttribute("cx", x);
      minDot.setAttribute("cy", hit.getAttribute("data-min-y"));
      minDot.style.opacity = "1";
      positionChartTip(container, tip, event);
    });
    hit.addEventListener("mousemove", (event) => positionChartTip(container, tip, event));
  });
  svg.addEventListener("mouseleave", hide);
}

function positionChartTip(container, tip, event) {
  if (tip.hidden) return;
  const rect = container.getBoundingClientRect();
  const width = tip.offsetWidth;
  const height = tip.offsetHeight;
  let left = event.clientX - rect.left + 14;
  if (left + width > rect.width - 8) {
    left = event.clientX - rect.left - width - 14;
  }
  left = Math.max(8, Math.min(left, rect.width - width - 8));
  let top = event.clientY - rect.top - height - 14;
  if (top < 8) {
    top = event.clientY - rect.top + 18;
  }
  top = Math.max(8, Math.min(top, rect.height - height - 8));
  tip.style.left = `${left}px`;
  tip.style.top = `${top}px`;
}

function renderMarkets(markets) {
  if (!markets.length) {
    return `<p class="empty">No market prices.</p>`;
  }
  const table = document.createElement("table");
  table.className = "market-table";
  const head = document.createElement("thead");
  head.innerHTML = "<tr><th>Market</th><th class='num'>Price</th><th class='num'>Qty</th><th class='num'>Age</th></tr>";
  table.append(head);
  const body = document.createElement("tbody");
  markets.forEach((market, index) => {
    const row = document.createElement("tr");
    const name = document.createElement("td");
    name.textContent = market.market;
    const price = document.createElement("td");
    price.className = "price num" + (index === 0 ? " best" : "");
    price.textContent = money(market.price);
    const qty = document.createElement("td");
    qty.className = "qty num";
    qty.textContent = (market.quantity || 0).toLocaleString();
    const scanned = document.createElement("td");
    scanned.className = "age num";
    scanned.textContent = ageText(market.scanned);
    row.append(name, price, qty, scanned);
    body.append(row);
  });
  table.append(body);
  return table;
}

function setSyncState(text, ok) {
  const element = $("#sync-state");
  element.textContent = text || "";
  element.classList.toggle("on", Boolean(ok));
}

function toggleWatch(key) {
  if (state.watch.has(key)) {
    state.watch.delete(key);
  } else {
    state.watch.add(key);
  }
  renderResults();
  if (state.selected) {
    renderDetail(state.selected);
  }
  persistWatch();
}

let watchTimer;
function persistWatch() {
  if (!state.session) {
    saveWatch();
    setSyncState("Local only — /tradepost login to sync");
    return;
  }
  setSyncState("Saving…");
  clearTimeout(watchTimer);
  watchTimer = setTimeout(async () => {
    try {
      const list = await api("/v1/watch", {}, {
        method: "PUT",
        body: JSON.stringify({ items: [...state.watch] }),
      });
      state.watch = new Set(list.items || []);
      setSyncState("Watch synced", true);
      renderResults();
      if (state.selected) {
        renderDetail(state.selected);
      }
    } catch (error) {
      setSyncState(error.message);
    }
  }, 300);
}

async function loadWatch() {
  if (state.session) {
    try {
      const list = await api("/v1/watch");
      state.watch = new Set(list.items || []);
      setSyncState("Watch synced", true);
    } catch (error) {
      setSyncState(error.message);
    }
  } else {
    state.watch = new Set(JSON.parse(localStorage.getItem("tradepost-watch") || "[]"));
    setSyncState("Local only — /tradepost login to sync");
  }
  renderResults();
  if (state.selected) {
    renderDetail(state.selected);
  }
}

function updateAuthUI() {
  const area = $("#auth-area");
  area.innerHTML = "";
  if (state.session) {
    const who = document.createElement("span");
    who.className = "who";
    who.textContent = state.session.character;
    const logout = document.createElement("button");
    logout.type = "button";
    logout.className = "ghost";
    logout.textContent = "Log out";
    logout.addEventListener("click", logoutWeb);
    area.append(who, logout);
  } else {
    const open = document.createElement("button");
    open.type = "button";
    open.className = "ghost";
    open.textContent = "Sync watch";
    open.addEventListener("click", openAuthDialog);
    area.append(open);
  }
}

function openAuthDialog() {
  $("#auth-error").textContent = "";
  $("#auth-code").value = "";
  $("#auth-dialog").showModal();
  $("#auth-code").focus();
}

async function mergeWatchAfterLogin() {
  const local = new Set(JSON.parse(localStorage.getItem("tradepost-watch") || "[]"));
  const list = await api("/v1/watch");
  const merged = new Set([...local, ...(list.items || [])]);
  state.watch = merged;
  if (merged.size !== (list.items || []).length) {
    const saved = await api("/v1/watch", {}, {
      method: "PUT",
      body: JSON.stringify({ items: [...merged] }),
    });
    state.watch = new Set(saved.items || []);
  }
  setSyncState("Watch synced", true);
  renderResults();
  if (state.selected) {
    renderDetail(state.selected);
  }
}

async function logoutWeb() {
  try {
    await api("/v1/auth/logout", {}, { method: "POST" });
  } catch (_) { /* session is local anyway */ }
  state.session = null;
  updateAuthUI();
  await loadWatch();
}

async function initAuth() {
  try {
    state.session = await api("/v1/auth/me");
  } catch (_) {
    state.session = null;
  }
  updateAuthUI();
  await loadWatch();
}

function filterNumber(selector, scale) {
  const raw = $(selector).value.trim();
  if (!raw) return "";
  const value = Number(raw);
  if (!Number.isFinite(value) || value < 0) return "";
  return String(Math.round(value * (scale || 1)));
}

function selectedClass() {
  return state.classID;
}

function selectedSubclass() {
  return state.subclassID;
}

function setSortDir(dir) {
  const next = dir === "desc" ? "desc" : "asc";
  for (const button of document.querySelectorAll("#sort-dir button[data-dir]")) {
    button.setAttribute("aria-pressed", String(button.dataset.dir === next));
  }
}

function sortDir() {
  const active = document.querySelector('#sort-dir button[data-dir][aria-pressed="true"]');
  return active ? active.dataset.dir : "asc";
}

// ---------- Shareable filters ----------

const URL_FILTER_KEYS = [
  "q", "quality", "class_id", "subclass_id", "min_ilvl", "max_ilvl",
  "min_req", "max_req", "min_price", "max_price", "in_stock", "has_stats",
  "on_auction", "dungeon", "dungeon_id", "stat", "min_stat", "max_stat", "min_bag_slots", "max_bag_slots",
  "restores", "min_mana", "max_mana", "min_health", "max_health", "text",
  "sort", "dir", "page", "market",
];

function rawNumber(selector) {
  const raw = $(selector).value.trim();
  if (!raw) return "";
  const value = Number(raw);
  return Number.isFinite(value) && value >= 0 ? raw : "";
}

// URL params are the reader-facing form: gold for prices and min_req/max_req
// for required level. currentParams() still sends copper and the server names.
function shareParams() {
  const params = new URLSearchParams();
  if (state.market) params.set("market", state.market);

  const q = $("#query").value.trim();
  if (q) params.set("q", q);

  const qualities = [...document.querySelectorAll("#quality-list input:checked")]
    .map((input) => input.value);
  if (qualities.length) params.set("quality", qualities.join(","));
  if (selectedClass() !== "") params.set("class_id", selectedClass());
  const subclass = selectedSubclass();
  if (subclass !== "") params.set("subclass_id", subclass);

  const ranges = [
    ["min_ilvl", "#min-ilvl"], ["max_ilvl", "#max-ilvl"],
    ["min_req", "#min-req-level"], ["max_req", "#max-req-level"],
    ["min_price", "#min-price-gold"], ["max_price", "#max-price-gold"],
  ];
  for (const [key, selector] of ranges) {
    const value = rawNumber(selector);
    if (value !== "") params.set(key, value);
  }

  if ($("#in-stock").checked) params.set("in_stock", "1");
  if ($("#on-auction").value !== "") params.set("on_auction", $("#on-auction").value);
  const dungeonChoice = $("#dungeon").value;
  if (dungeonChoice.startsWith("id:")) params.set("dungeon_id", dungeonChoice.slice(3));
  else if (dungeonChoice.startsWith("name:")) params.set("dungeon", dungeonChoice.slice(5));
  if ($("#has-stats").checked) params.set("has_stats", "1");

  for (const selector of ["#min-bag-slots", "#max-bag-slots"]) {
    const value = rawNumber(selector);
    if (value !== "") params.set(selector.slice(1).replace(/-/g, "_"), value);
  }
  const restores = $("#restores").value;
  if (restores === "mana" || restores === "health") {
    params.set("restores", restores);
    for (const [key, selector] of [["min", "#min-restore"], ["max", "#max-restore"]]) {
      const value = rawNumber(selector);
      if (value !== "") params.set(`${key}_${restores}`, value);
    }
  }
  const tooltipText = $("#tooltip-query").value.trim();
  if (tooltipText) params.set("text", tooltipText);

  for (const entry of statEntries()) {
    params.append("stat", entry.key);
    params.append("min_stat", entry.min);
    params.append("max_stat", entry.max);
  }

  const sort = $("#sort").value;
  params.set("sort", sort);
  params.set("dir", sortDir());
  if (state.page > 1) params.set("page", String(state.page));
  return params;
}

function buildShareURL() {
  const url = new URL(window.location.href);
  for (const key of URL_FILTER_KEYS) url.searchParams.delete(key);
  for (const [key, value] of shareParams()) url.searchParams.append(key, value);
  return url.toString();
}

function syncShareURL() {
  try {
    history.replaceState(null, "", buildShareURL());
  } catch (_) { /* replaceState is best-effort */ }
}

function statEntries() {
  const entries = [];
  for (const row of statRows()) {
    const key = row.querySelector(".stat-key").value;
    if (!key) continue;
    entries.push({
      key,
      min: statBound(row, ".stat-min"),
      max: statBound(row, ".stat-max"),
    });
  }
  return entries;
}

function humanStat(key) {
  return String(key)
    .replace(/^ITEM_MOD_/i, "")
    .replace(/_SHORT$/i, "")
    .replace(/^RESISTANCE(\d+)_NAME$/i, (_, index) => `Resistance ${index}`)
    .toLowerCase()
    .replace(/[_-]+/g, " ")
    .replace(/\b[a-z]/g, (letter) => letter.toUpperCase());
}

function ensureOption(select, value, label) {
  if (!select || value === undefined || value === null || value === "") return;
  if ([...select.options].some((option) => option.value === value)) return;
  const option = document.createElement("option");
  option.value = value;
  option.textContent = label || value;
  select.append(option);
}

function inputNode(target) {
  return typeof target === "string" ? $(target) : target;
}

function setNumberInput(target, raw, integer) {
  const input = inputNode(target);
  if (!input || raw === null) return;
  const value = String(raw).trim();
  if (!value) {
    input.value = "";
    return;
  }
  const number = Number(value);
  if (!Number.isFinite(number) || number < 0) return;
  input.value = integer ? String(Math.floor(number)) : value;
}

function syncRestoreFields(clear) {
  const type = $("#restores").value;
  const active = type === "mana" || type === "health";
  if (!active && clear) {
    $("#min-restore").value = "";
    $("#max-restore").value = "";
  }
  for (const selector of ["#min-restore", "#max-restore"]) {
    $(selector).disabled = !active;
  }
  $("#restores").classList.toggle("is-active", active);
}

function applyShareParams(params) {
  const market = (params.get("market") || "").trim();
  if (market) state.market = market;

  const q = params.get("q");
  if (q !== null) $("#query").value = q.trim();

  const quality = params.get("quality");
  if (quality !== null) {
    const wanted = new Set(quality.split(",").map((value) => value.trim()));
    document.querySelectorAll("#quality-list input").forEach((input) => {
      input.checked = wanted.has(input.value) && Number(input.value) >= 0 &&
        Number(input.value) < QUALITY.length;
    });
  }

  // Keep numeric class/subclass IDs even when they are not in the local label
  // maps or the current market's facets; the picker falls back to "Class N"
  // and "Subclass N" labels for those.
  setClassSelection(
    normalizeNumericID(params.get("class_id")),
    normalizeNumericID(params.get("subclass_id")),
  );

  setNumberInput("#min-ilvl", params.get("min_ilvl"), true);
  setNumberInput("#max-ilvl", params.get("max_ilvl"), true);
  setNumberInput("#min-req-level", params.get("min_req"), true);
  setNumberInput("#max-req-level", params.get("max_req"), true);
  setNumberInput("#min-price-gold", params.get("min_price"), false);
  setNumberInput("#max-price-gold", params.get("max_price"), false);

  const truthy = (value) => value === "1" || value === "true";
  $("#in-stock").checked = truthy(params.get("in_stock"));
  $("#has-stats").checked = truthy(params.get("has_stats"));
  const dungeonSelect = $("#dungeon");
  const linkedDungeonID = normalizeNumericID(params.get("dungeon_id"));
  const linkedDungeonName = (params.get("dungeon") || "").trim();
  const linkedDungeon = linkedDungeonID && linkedDungeonID !== "0"
    ? `id:${linkedDungeonID}`
    : linkedDungeonName ? `name:${linkedDungeonName}` : "";
  if (linkedDungeon) {
    if (![...dungeonSelect.options].some((option) => option.value === linkedDungeon)) {
      const option = document.createElement("option");
      option.value = linkedDungeon;
      option.textContent = linkedDungeon.startsWith("id:")
        ? `Dungeon #${linkedDungeon.slice(3)}`
        : linkedDungeon.slice(5);
      dungeonSelect.append(option);
    }
    dungeonSelect.value = linkedDungeon;
  }
  const onAuction = (params.get("on_auction") || "").trim();
  $("#on-auction").value = onAuction === "1" || onAuction === "true" ? "1"
    : onAuction === "0" || onAuction === "false" ? "0"
    : "";

  setNumberInput("#min-bag-slots", params.get("min_bag_slots"), true);
  setNumberInput("#max-bag-slots", params.get("max_bag_slots"), true);
  const restores = (params.get("restores") || "").trim();
  const restoreType = restores === "mana" || restores === "health" ? restores : "";
  $("#restores").value = restoreType;
  if (restoreType) {
    setNumberInput("#min-restore", params.get(`min_${restoreType}`), true);
    setNumberInput("#max-restore", params.get(`max_${restoreType}`), true);
  }
  syncRestoreFields(true);
  const tooltipText = params.get("text");
  if (tooltipText !== null) $("#tooltip-query").value = tooltipText.trim();

  const statKeys = params.getAll("stat");
  const statMins = params.getAll("min_stat");
  const statMaxs = params.getAll("max_stat");
  if (!statKeys.length && params.get("stats")) {
    for (const part of params.get("stats").split(",")) {
      const [key, min, max] = part.split(":");
      if (key) {
        statKeys.push(key);
        statMins.push(min || "");
        statMaxs.push(max || "");
      }
    }
  }
  if (statKeys.length) {
    $("#stats-rows").textContent = "";
    let added = 0;
    statKeys.forEach((key, index) => {
      if (!key) return;
      const row = addStatRow();
      if (!row) return;
      const select = row.querySelector(".stat-key");
      ensureOption(select, key, humanStat(key));
      select.value = key;
      setNumberInput(row.querySelector(".stat-min"), statMins[index] ?? "", true);
      setNumberInput(row.querySelector(".stat-max"), statMaxs[index] ?? "", true);
      syncStatRow(row);
      added++;
    });
    if (!added) addStatRow();
    relabelStatRows();
    updateAddStatButton();
  }

  const sort = params.get("sort");
  if (sort && [...$("#sort").options].some((option) => option.value === sort)) {
    $("#sort").value = sort;
  }
  const dir = params.get("dir");
  setSortDir(dir === "desc" || dir === "asc"
    ? dir
    : DEFAULT_SORT_DIR[$("#sort").value] || "asc");

  const page = Number(params.get("page"));
  state.page = Number.isFinite(page) && page >= 1 ? Math.floor(page) : 1;
  updateStatsHint();
  updateFilterCount();
}

let copyTimer;
async function copyShareLink() {
  const url = buildShareURL();
  let copied = false;
  try {
    if (navigator.clipboard && window.isSecureContext) {
      await navigator.clipboard.writeText(url);
      copied = true;
    }
  } catch (_) { /* fall back to a temporary selection */ }
  if (!copied) {
    const area = document.createElement("textarea");
    area.value = url;
    area.setAttribute("readonly", "");
    area.style.position = "fixed";
    area.style.top = "-1000px";
    document.body.append(area);
    area.select();
    try { copied = document.execCommand("copy"); } catch (_) { /* ignore */ }
    area.remove();
  }
  const button = $("#copy-link");
  if (!button) return;
  clearTimeout(copyTimer);
  button.textContent = copied ? "Copied ✓" : "Copy failed";
  button.classList.toggle("copied", copied);
  copyTimer = setTimeout(() => {
    button.textContent = "Copy link";
    button.classList.remove("copied");
  }, 1600);
}

function currentParams() {
  const params = {
    market: state.market,
    locale: userLocale(),
    q: $("#query").value.trim(),
    limit: PAGE_SIZE,
    page: state.page,
    sort: $("#sort").value,
    dir: sortDir(),
  };
  const qualities = [...document.querySelectorAll("#quality-list input:checked")]
    .map((input) => input.value);
  if (qualities.length) params.quality = qualities.join(",");
  if (selectedClass() !== "") params.class_id = selectedClass();
  const subclass = selectedSubclass();
  if (subclass !== "") params.subclass_id = subclass;
  const numeric = {
    min_ilvl: filterNumber("#min-ilvl"),
    max_ilvl: filterNumber("#max-ilvl"),
    min_req_level: filterNumber("#min-req-level"),
    max_req_level: filterNumber("#max-req-level"),
    min_price: filterNumber("#min-price-gold", 10000),
    max_price: filterNumber("#max-price-gold", 10000),
    min_bag_slots: filterNumber("#min-bag-slots"),
    max_bag_slots: filterNumber("#max-bag-slots"),
  };
  for (const [key, value] of Object.entries(numeric)) {
    if (value !== "") params[key] = value;
  }
  const restores = $("#restores").value;
  if (restores === "mana" || restores === "health") {
    params.restores = restores;
    const minRestore = filterNumber("#min-restore");
    const maxRestore = filterNumber("#max-restore");
    if (minRestore !== "") params[`min_${restores}`] = minRestore;
    if (maxRestore !== "") params[`max_${restores}`] = maxRestore;
  }
  const tooltipText = $("#tooltip-query").value.trim();
  if (tooltipText) params.text = tooltipText;
  if ($("#in-stock").checked) params.in_stock = "1";
  const onAuction = $("#on-auction").value;
  if (onAuction === "1" || onAuction === "0") params.on_auction = onAuction;
  const dungeonChoice = $("#dungeon").value;
  if (dungeonChoice.startsWith("id:")) params.dungeon_id = dungeonChoice.slice(3);
  else if (dungeonChoice.startsWith("name:")) params.dungeon = dungeonChoice.slice(5);
  const stats = statsParam();
  if (stats !== "") params.stats = stats;
  if ($("#has-stats").checked) params.has_stats = "1";
  return params;
}

const MAX_STAT_ROWS = 6;

function statRows() {
  return [...document.querySelectorAll("#stats-rows .stat-row")];
}

function statBound(row, selector) {
  const raw = row.querySelector(selector).value.trim();
  if (!raw) return "";
  const value = Number(raw);
  if (!Number.isFinite(value) || value < 0) return "";
  return String(Math.round(value));
}

// Every listed stat must match (AND). Omit empty bounds:
// KEY, KEY:MIN, KEY::MAX, KEY:MIN:MAX.
function statsParam() {
  const parts = [];
  for (const row of statRows()) {
    const key = row.querySelector(".stat-key").value;
    if (!key) continue;
    const min = statBound(row, ".stat-min");
    const max = statBound(row, ".stat-max");
    if (min === "" && max === "") parts.push(key);
    else if (min === "") parts.push(`${key}::${max}`);
    else if (max === "") parts.push(`${key}:${min}`);
    else parts.push(`${key}:${min}:${max}`);
  }
  return parts.join(",");
}

function syncStatRow(row) {
  const select = row.querySelector(".stat-key");
  const min = row.querySelector(".stat-min");
  const max = row.querySelector(".stat-max");
  const active = select.value !== "";
  if (!active) {
    min.value = "";
    max.value = "";
  }
  select.classList.toggle("is-active", active);
  row.classList.toggle("is-active", active);
  min.disabled = !active;
  max.disabled = !active;
}

function updateAddStatButton() {
  const button = $("#add-stat");
  const full = statRows().length >= MAX_STAT_ROWS;
  button.disabled = full;
  button.title = full ? `Up to ${MAX_STAT_ROWS} stats` : "Add another stat";
}

function relabelStatRows() {
  const rows = statRows();
  rows.forEach((row, index) => {
    const number = index + 1;
    row.querySelector(".stat-row-key .stat-row-name").textContent = `Stat ${number}`;
    row.querySelector(".stat-key").setAttribute("aria-label", `Stat ${number}`);
    row.querySelector(".stat-min").setAttribute("aria-label", `Stat ${number} minimum value`);
    row.querySelector(".stat-max").setAttribute("aria-label", `Stat ${number} maximum value`);
    row.querySelector(".stat-remove").setAttribute("aria-label",
      rows.length === 1 ? `Clear stat ${number}` : `Remove stat ${number}`);
    row.querySelector(".stat-remove").title =
      rows.length === 1 ? "Clear this stat" : "Remove this stat";
  });
}

function updateStatsHint() {
  const active = statRows()
    .filter((row) => row.querySelector(".stat-key").value !== "").length;
  $("#stats-block").classList.toggle("is-active", active > 0 || $("#has-stats").checked);
  $("#stats-hint").textContent = active
    ? "All selected stats must match. Leave min or max empty for an open bound."
    : "Add a stat to filter by its value. All selected stats must match.";
}

function addStatRow() {
  const template = $("#stat-row-template");
  const rows = $("#stats-rows");
  if (!template || rows.children.length >= MAX_STAT_ROWS) return null;
  const row = template.content.firstElementChild.cloneNode(true);
  rows.append(row);
  relabelStatRows();
  updateAddStatButton();
  updateStatsHint();
  return row;
}

function removeStatRow(row) {
  const rows = statRows();
  if (!rows.length) return;
  if (rows.length === 1) {
    row.querySelector(".stat-key").value = "";
    syncStatRow(row);
  } else {
    row.remove();
    relabelStatRows();
  }
  updateAddStatButton();
  updateStatsHint();
  updateFilterCount();
}

function resetStatRows() {
  $("#stats-rows").textContent = "";
  addStatRow();
}

function updateFilterCount() {
  let count = 0;
  if (document.querySelector("#quality-list input:checked")) count++;
  if (selectedClass() !== "") count++;
  if (selectedSubclass() !== "") count++;
  if ($("#min-ilvl").value.trim() || $("#max-ilvl").value.trim()) count++;
  if ($("#min-req-level").value.trim() || $("#max-req-level").value.trim()) count++;
  if ($("#min-price-gold").value.trim() || $("#max-price-gold").value.trim()) count++;
  if ($("#in-stock").checked) count++;
  if ($("#on-auction").value !== "") count++;
  if ($("#dungeon").value !== "") count++;
  const bagRange = Boolean($("#min-bag-slots").value.trim() || $("#max-bag-slots").value.trim());
  if (bagRange) count++;
  const restoresActive = $("#restores").value !== "";
  if (restoresActive) count++;
  const restoreRange = Boolean($("#min-restore").value.trim() || $("#max-restore").value.trim());
  if (restoreRange) count++;
  const tooltipText = Boolean($("#tooltip-query").value.trim());
  if (tooltipText) count++;
  $("#props-block").classList.toggle("is-active",
    bagRange || restoresActive || restoreRange || tooltipText);
  count += statRows().filter((row) => row.querySelector(".stat-key").value !== "").length;
  if ($("#has-stats").checked) count++;
  const badge = $("#filter-count");
  badge.textContent = count ? `${count} active` : "";
  badge.hidden = count === 0;
}

function buildQualityFilters() {
  const wrap = $("#quality-list");
  wrap.textContent = "";
  QUALITY_NAMES.forEach((name, index) => {
    const label = el("label", "quality-chip");
    label.style.color = QUALITY[index] || "#ffffff";
    const input = document.createElement("input");
    input.type = "checkbox";
    input.value = String(index);
    input.addEventListener("change", applyFilters);
    const dot = el("i", "quality-dot");
    dot.style.background = QUALITY[index] || "#ffffff";
    label.append(input, dot, el("span", "", name));
    wrap.append(label);
  });
}

// ---------- Class / subclass picker ----------
// One cascading picker mirroring the in-game browser: the Class menu opens
// below its button and hovering a class that has subclasses opens a subclass
// flyout beside it. On touch, tapping a class with subclasses selects it and
// leaves the flyout open so a subclass can be tapped next.

const CLASS_SUBMENU_DELAY = 500;
const classPicker = {
  open: "",        // "" | "class"
  flyoutClass: "",
  hideTimer: 0,
  pointer: "",     // last pointer type seen inside the picker
  lastTouchAt: 0,
  flyoutPinned: false, // touch: keep subclass flyout until next choice/outside tap
};
let facetsSeq = 0;

function normalizeNumericID(raw) {
  const text = String(raw ?? "").trim();
  if (!/^\d+$/.test(text)) return "";
  const value = Number(text);
  return Number.isFinite(value) ? String(value) : "";
}

function classDisplayName(classID) {
  return CLASS_NAMES[classID] || `Class ${classID}`;
}

function subclassDisplayName(classID, subclassID) {
  return subclassName(classID, subclassID) || `Subclass ${subclassID}`;
}

function classButtonLabel() {
  if (selectedClass() === "") return "Class: any";
  let label = CLASS_NAMES[selectedClass()]
    ? `Class: ${CLASS_NAMES[selectedClass()]}`
    : `Class ${selectedClass()}`;
  if (selectedSubclass() !== "") {
    label += ` — ${subclassDisplayName(selectedClass(), selectedSubclass())}`;
  }
  return label;
}

function setClassSelection(classID, subclassID) {
  const nextClass = normalizeNumericID(classID);
  const nextSubclass = nextClass === "" ? "" : normalizeNumericID(subclassID);
  state.classID = nextClass;
  state.subclassID = nextSubclass;
  updatePickerSelectionUI();
}

// Selection-only refresh: keeps open menu rows attached (a click that selects
// a row can safely keep the menu open on touch) instead of rebuilding them.
function updatePickerSelectionUI() {
  const classButton = $("#class-button");
  if (classButton) {
    classButton.textContent = classButtonLabel();
    classButton.title = classButtonLabel();
    classButton.classList.toggle("is-active", selectedClass() !== "");
  }
  const menu = $("#class-menu");
  if (!menu || menu.hidden) return;
  for (const row of menu.querySelectorAll(".picker-row")) {
    const id = row.dataset.classId ?? "";
    const selected = id === selectedClass();
    row.classList.toggle("is-selected", selected);
    if (row.getAttribute("role") === "menuitemradio") {
      row.setAttribute("aria-checked", String(selected));
    }
  }
}

// Full refresh after facet data changes (or anything that alters menu entries).
function renderClassPicker() {
  updatePickerSelectionUI();
  const menu = $("#class-menu");
  if (menu && !menu.hidden) {
    const scrollTop = menu.scrollTop;
    buildClassMenu();
    menu.scrollTop = scrollTop;
  }
  if (!$("#class-submenu").hidden && classPicker.flyoutClass !== "") {
    if (pickerSubclasses(classPicker.flyoutClass).length === 0) {
      hideSubmenu();
    } else {
      buildSubmenuFor(classPicker.flyoutClass);
      positionSubmenu();
    }
  }
}

// ---------- Market facets ----------
// /v1/facets lists only the classes/subclasses with items in the market.
// When it is unavailable the picker falls back to CLASS_NAMES/SUBCLASSES.

function parseFacets(data) {
  if (!data || !Array.isArray(data.classes)) return null;
  const classes = new Map();
  for (const entry of data.classes) {
    if (!entry) continue;
    const classID = normalizeNumericID(entry.class_id);
    if (classID === "") continue;
    const subclasses = new Set();
    if (Array.isArray(entry.subclasses)) {
      for (const raw of entry.subclasses) {
        const id = normalizeNumericID(raw);
        if (id !== "") subclasses.add(id);
      }
    }
    classes.set(classID, subclasses);
  }
  return classes;
}

async function loadFacets() {
  const market = state.market;
  const sequence = ++facetsSeq;
  if (state.facetsMarket !== market) {
    state.facets = null;
    state.facetsMarket = "";
    state.dungeons = [];
    state.dungeonsMarket = "";
    renderClassPicker();
    renderDungeonPicker();
  }
  if (!market) return;
  try {
    const data = await api("/v1/facets", { market, locale: userLocale() });
    if (sequence !== facetsSeq || market !== state.market) return;
    const classes = parseFacets(data);
    state.facets = classes;
    state.facetsMarket = classes ? market : "";
    const rawDungeons = Array.isArray(data && data.dungeons) ? data.dungeons : [];
    state.dungeons = rawDungeons
      .map((entry) => {
        if (typeof entry === "string") return { id: 0, name: entry };
        if (!entry || typeof entry !== "object") return null;
        const id = Number(entry.id) || 0;
        const name = String(entry.name || "").trim();
        return name ? { id, name } : null;
      })
      .filter(Boolean);
    state.dungeonsMarket = classes ? market : "";
  } catch (_) {
    if (sequence !== facetsSeq || market !== state.market) return;
    state.facets = null;
    state.facetsMarket = "";
    state.dungeons = [];
    state.dungeonsMarket = "";
  }
  renderClassPicker();
  renderDungeonPicker();
}

function renderDungeonPicker() {
  const select = $("#dungeon");
  if (!select) return;
  const current = select.value;
  const previousLabels = new Map([...select.options].map((option) => [option.value, option.textContent]));
  const zones = state.dungeonsMarket === state.market ? state.dungeons : [];
  const byValue = new Map();
  for (const zone of zones) {
    const value = zone.id > 0 ? `id:${zone.id}` : `name:${zone.name}`;
    if (!byValue.has(value)) byValue.set(value, zone.name);
  }
  if (current && !byValue.has(current)) {
    byValue.set(current, previousLabels.get(current) || current);
  }
  const entries = [...byValue.entries()].sort((a, b) =>
    a[1].localeCompare(b[1], undefined, { sensitivity: "base" }));
  select.innerHTML = "";
  const any = document.createElement("option");
  any.value = "";
  any.textContent = "Any";
  select.append(any);
  for (const [value, label] of entries) {
    const option = document.createElement("option");
    option.value = value;
    option.textContent = label;
    select.append(option);
  }
  select.value = byValue.has(current) ? current : "";
}

function hasFacets() {
  return Boolean(state.facets && state.facetsMarket === state.market);
}

function facetSubclassIDs(classID) {
  if (hasFacets()) {
    const set = state.facets.get(classID);
    return set ? [...set] : [];
  }
  return Object.keys(SUBCLASSES[classID] || {});
}

// Subclasses shown for a class: the market facets (or static fallback), plus
// the selected subclass when a deep link carries one the facets hide.
function pickerSubclasses(classID) {
  const seen = new Set();
  const rows = [];
  for (const id of facetSubclassIDs(classID)) {
    if (seen.has(id)) continue;
    seen.add(id);
    rows.push({ id, name: subclassDisplayName(classID, id) });
  }
  rows.sort((a, b) => Number(a.id) - Number(b.id));
  if (selectedClass() === classID && selectedSubclass() !== "" &&
      !seen.has(selectedSubclass())) {
    rows.push({
      id: selectedSubclass(),
      name: subclassDisplayName(classID, selectedSubclass()),
      synthetic: true,
    });
  }
  return rows;
}

function pickerClasses() {
  const entries = [];
  if (hasFacets()) {
    for (const id of state.facets.keys()) {
      entries.push({ id, name: classDisplayName(id) });
    }
  } else {
    for (const [id, name] of Object.entries(CLASS_NAMES)) {
      entries.push({ id, name });
    }
  }
  entries.sort((a, b) => Number(a.id) - Number(b.id));
  // Keep a deep-linked class visible even if the current market hides it.
  if (selectedClass() !== "" && !entries.some((entry) => entry.id === selectedClass())) {
    entries.push({
      id: selectedClass(),
      name: classDisplayName(selectedClass()),
      synthetic: true,
    });
    entries.sort((a, b) => Number(a.id) - Number(b.id));
  }
  return entries;
}

function pickerRow({ label, selected = false, hasSubmenu = false, disabled = false, onSelect }) {
  const row = document.createElement("button");
  row.type = "button";
  row.className = "picker-row";
  if (disabled) {
    row.disabled = true;
    row.setAttribute("role", "menuitem");
    row.setAttribute("aria-disabled", "true");
    row.classList.add("is-disabled");
  } else if (hasSubmenu) {
    row.setAttribute("role", "menuitem");
    row.setAttribute("aria-haspopup", "menu");
    row.setAttribute("aria-expanded", "false");
  } else {
    row.setAttribute("role", "menuitemradio");
    row.setAttribute("aria-checked", String(Boolean(selected)));
  }
  if (selected) row.classList.add("is-selected");
  const text = document.createElement("span");
  text.className = "picker-row-label";
  text.textContent = label;
  row.append(text);
  if (hasSubmenu) {
    const arrow = document.createElement("span");
    arrow.className = "picker-row-arrow";
    arrow.setAttribute("aria-hidden", "true");
    arrow.textContent = ">";
    row.append(arrow);
  }
  if (!disabled && onSelect) row.addEventListener("click", onSelect);
  return row;
}

function buildClassMenu() {
  const menu = $("#class-menu");
  menu.textContent = "";
  const anyRow = pickerRow({
    label: "Any class",
    selected: selectedClass() === "",
    onSelect: (event) => chooseClass("", event),
  });
  anyRow.dataset.classId = "";
  anyRow.addEventListener("mouseenter", () => {
    cancelHideTimer();
    hideSubmenu();
  });
  anyRow.addEventListener("focus", () => {
    cancelHideTimer();
    hideSubmenu();
  });
  menu.append(anyRow);

  for (const entry of pickerClasses()) {
    const id = entry.id;
    const hasSub = pickerSubclasses(id).length > 0;
    const row = pickerRow({
      label: entry.name,
      selected: selectedClass() === id,
      hasSubmenu: hasSub,
      onSelect: (event) => chooseClass(id, event),
    });
    row.dataset.classId = id;
    if (hasSub) {
      row.addEventListener("mouseenter", () => {
        cancelHideTimer();
        showSubmenuFor(id);
      });
      row.addEventListener("mouseleave", scheduleHideSubmenu);
      row.addEventListener("focus", () => showSubmenuFor(id));
    } else {
      row.addEventListener("mouseenter", () => {
        cancelHideTimer();
        hideSubmenu();
      });
      row.addEventListener("focus", () => {
        cancelHideTimer();
        hideSubmenu();
      });
    }
    menu.append(row);
  }
}

function buildSubmenuFor(classID) {
  const submenu = $("#class-submenu");
  submenu.textContent = "";
  submenu.setAttribute("aria-label", `${classDisplayName(classID)} subclasses`);
  submenu.append(pickerRow({
    label: "Any subclass",
    selected: selectedClass() === classID && selectedSubclass() === "",
    onSelect: () => chooseSubclass(classID, ""),
  }));
  for (const sub of pickerSubclasses(classID)) {
    submenu.append(pickerRow({
      label: sub.name,
      selected: selectedClass() === classID && selectedSubclass() === sub.id,
      onSelect: () => chooseSubclass(classID, sub.id),
    }));
  }
}

function cancelHideTimer() {
  if (classPicker.hideTimer) {
    clearTimeout(classPicker.hideTimer);
    classPicker.hideTimer = 0;
  }
}

function syncSubmenuAria(classID) {
  for (const row of document.querySelectorAll("#class-menu .picker-row[aria-haspopup]")) {
    row.setAttribute("aria-expanded", String(Boolean(classID) && row.dataset.classId === classID));
  }
}

function hideSubmenu() {
  cancelHideTimer();
  classPicker.flyoutPinned = false;
  const submenu = $("#class-submenu");
  if (!submenu || submenu.hidden) return;
  submenu.hidden = true;
  submenu.textContent = "";
  classPicker.flyoutClass = "";
  syncSubmenuAria("");
}

function scheduleHideSubmenu() {
  if ($("#class-submenu").hidden) return;
  // Touch has no hover-out: keep the flyout open until the next tap/selection
  // instead of letting synthetic mouse events hide it after a tap.
  if (classPicker.pointer === "touch" || classPicker.flyoutPinned) return;
  cancelHideTimer();
  classPicker.hideTimer = setTimeout(() => {
    classPicker.hideTimer = 0;
    hideSubmenu();
  }, CLASS_SUBMENU_DELAY);
}

function positionSubmenu() {
  const picker = $("#class-picker");
  const menu = $("#class-menu");
  const submenu = $("#class-submenu");
  if (!picker || !menu || !submenu || submenu.hidden) return;
  const pr = picker.getBoundingClientRect();
  const mr = menu.getBoundingClientRect();
  const sw = submenu.offsetWidth;
  const sh = submenu.offsetHeight;
  const margin = 8;
  const gap = 2;
  let left = mr.right - pr.left + gap;
  if (mr.right + gap + sw > window.innerWidth - margin) {
    const fitsLeft = mr.left - sw - gap >= margin;
    left = fitsLeft
      ? mr.left - pr.left - sw - gap
      : Math.max(margin - pr.left, window.innerWidth - margin - pr.left - sw);
  }
  const row = classPicker.flyoutClass !== ""
    ? menu.querySelector(`.picker-row[data-class-id="${classPicker.flyoutClass}"]`)
    : null;
  const rowRect = row ? row.getBoundingClientRect() : null;
  let top = rowRect ? rowRect.top - pr.top : mr.top - pr.top;
  let absoluteTop = pr.top + top;
  const overflowBottom = absoluteTop + sh - (window.innerHeight - margin);
  if (overflowBottom > 0) {
    top -= Math.min(overflowBottom, Math.max(0, top + pr.top - margin));
    absoluteTop = pr.top + top;
  }
  if (absoluteTop + sh > window.innerHeight - margin) {
    top = window.innerHeight - margin - pr.top - sh;
  }
  top = Math.max(margin - pr.top, top);
  submenu.style.left = `${Math.round(left)}px`;
  submenu.style.top = `${Math.round(top)}px`;
}

function showSubmenuFor(classID) {
  if ($("#class-menu").hidden) return;
  cancelHideTimer();
  const submenu = $("#class-submenu");
  if (classPicker.flyoutClass !== classID || submenu.hidden) {
    buildSubmenuFor(classID);
    classPicker.flyoutClass = classID;
    submenu.hidden = false;
    syncSubmenuAria(classID);
    positionSubmenu();
  }
}

// Keep a dropdown inside the viewport: cap its height to the space below the
// picker and open it upward when there is more room above.
function positionDropdownMenu(menu) {
  if (!menu || menu.hidden) return;
  const picker = $("#class-picker");
  if (!picker) return;
  const pr = picker.getBoundingClientRect();
  const margin = 8;
  const gap = 4;
  const below = Math.floor(window.innerHeight - pr.bottom - gap - margin);
  const above = Math.floor(pr.top - gap - margin);
  menu.classList.remove("open-up");
  if (below < 220 && above > below) {
    menu.classList.add("open-up");
    menu.style.maxHeight = `${Math.max(120, Math.min(500, above))}px`;
  } else {
    menu.style.maxHeight = `${Math.max(120, Math.min(500, below))}px`;
  }
}

function repositionOpenMenus() {
  const classMenu = $("#class-menu");
  if (classMenu && !classMenu.hidden) positionDropdownMenu(classMenu);
  positionSubmenu();
}

function openClassMenu() {
  closeMenus();
  buildClassMenu();
  $("#class-menu").hidden = false;
  classPicker.open = "class";
  $("#class-button").setAttribute("aria-expanded", "true");
  positionDropdownMenu($("#class-menu"));
}

function closeMenus() {
  cancelHideTimer();
  hideSubmenu();
  const classMenu = $("#class-menu");
  if (classMenu) classMenu.hidden = true;
  classPicker.open = "";
  const classButton = $("#class-button");
  if (classButton) classButton.setAttribute("aria-expanded", "false");
}

function focusPickerButton(selector) {
  const button = $(selector);
  if (button) button.focus({ preventScroll: true });
}

function isTouchActivation(event) {
  if (event && event.pointerType === "touch") return true;
  if (classPicker.lastTouchAt && Date.now() - classPicker.lastTouchAt < 800) return true;
  if (event && event.detail === 0) return false;
  return classPicker.pointer === "touch";
}

function chooseClass(classID, event) {
  const keepFlyout = isTouchActivation(event) &&
    classID !== "" && pickerSubclasses(classID).length > 0;
  if (keepFlyout) {
    // Touch: select the class, keep the menu open, and show its subclasses so
    // the next tap can pick a subclass (or "Any subclass" / outside to stop).
    setClassSelection(classID, "");
    applyFilters();
    hideSubmenu();
    showSubmenuFor(classID);
    classPicker.flyoutPinned = true;
    positionSubmenu();
    focusPickerButton("#class-button");
    return;
  }
  closeMenus();
  setClassSelection(classID, "");
  applyFilters();
  focusPickerButton("#class-button");
}

function chooseSubclass(classID, subclassID) {
  closeMenus();
  setClassSelection(classID, subclassID);
  applyFilters();
  focusPickerButton("#class-button");
}

function moveMenuFocus(menu, delta) {
  const rows = [...menu.querySelectorAll(".picker-row:not(:disabled)")];
  if (!rows.length) return;
  const current = rows.indexOf(document.activeElement);
  let next;
  if (delta === "first") next = 0;
  else if (delta === "last") next = rows.length - 1;
  else if (delta > 0) next = current < 0 ? 0 : (current + 1) % rows.length;
  else next = current < 0 ? rows.length - 1 : (current - 1 + rows.length) % rows.length;
  rows[next].focus();
}

function initClassPicker() {
  const classButton = $("#class-button");
  if (!classButton) return;
  const classMenu = $("#class-menu");
  const classSubmenu = $("#class-submenu");

  classButton.addEventListener("click", () => {
    if (classPicker.open === "class") closeMenus();
    else openClassMenu();
  });
  classButton.addEventListener("keydown", (event) => {
    const keys = ["ArrowDown", "ArrowUp", "Home", "End"];
    if (!keys.includes(event.key)) return;
    event.preventDefault();
    if (classPicker.open !== "class") openClassMenu();
    const last = event.key === "ArrowUp" || event.key === "End";
    moveMenuFocus(classMenu, last ? "last" : "first");
  });

  classMenu.addEventListener("mouseenter", cancelHideTimer);
  classMenu.addEventListener("mouseleave", scheduleHideSubmenu);
  classSubmenu.addEventListener("mouseenter", cancelHideTimer);
  classSubmenu.addEventListener("mouseleave", scheduleHideSubmenu);

  for (const menu of [classMenu, classSubmenu]) {
    menu.addEventListener("keydown", (event) => {
      const keys = ["ArrowDown", "ArrowUp", "Home", "End"];
      if (keys.includes(event.key)) {
        event.preventDefault();
        if (event.key === "Home") moveMenuFocus(menu, "first");
        else if (event.key === "End") moveMenuFocus(menu, "last");
        else moveMenuFocus(menu, event.key === "ArrowDown" ? 1 : -1);
        return;
      }
      if (event.key === "ArrowRight" && menu === classMenu) {
        const row = document.activeElement;
        if (!row || !row.dataset || !row.dataset.classId) return;
        event.preventDefault();
        showSubmenuFor(row.dataset.classId);
        moveMenuFocus(classSubmenu, "first");
      } else if (event.key === "ArrowLeft" && menu === classSubmenu) {
        event.preventDefault();
        const row = classMenu.querySelector(
          `.picker-row[data-class-id="${classPicker.flyoutClass}"]`,
        );
        if (row) row.focus();
      }
    });
  }

  document.addEventListener("pointerdown", (event) => {
    classPicker.pointer = event.pointerType || "mouse";
    if (event.pointerType === "touch") classPicker.lastTouchAt = Date.now();
  }, true);
  document.addEventListener("pointermove", (event) => {
    if (event.pointerType === "mouse") classPicker.pointer = "mouse";
  }, true);

  document.addEventListener("click", (event) => {
    if (!classPicker.open) return;
    if (event.target.closest && event.target.closest("#class-filter")) return;
    closeMenus();
  });

  document.addEventListener("keydown", (event) => {
    if (event.key !== "Escape" || !classPicker.open) return;
    closeMenus();
    focusPickerButton("#class-button");
  });

  const filters = $("#filters");
  if (filters) {
    filters.addEventListener("toggle", () => {
      if (!filters.open) closeMenus();
    });
  }

  window.addEventListener("resize", repositionOpenMenus);
  renderClassPicker();
}

function clearFilterControls() {
  document.querySelectorAll("#quality-list input:checked").forEach((input) => {
    input.checked = false;
  });
  $("#query").value = "";
  setClassSelection("", "");
  for (const selector of [
    "#min-ilvl", "#max-ilvl", "#min-req-level", "#max-req-level",
    "#min-price-gold", "#max-price-gold", "#min-bag-slots", "#max-bag-slots",
    "#min-restore", "#max-restore", "#tooltip-query",
  ]) {
    $(selector).value = "";
  }
  $("#restores").value = "";
  syncRestoreFields(true);
  $("#in-stock").checked = false;
  $("#on-auction").value = "";
  $("#dungeon").value = "";
  $("#has-stats").checked = false;
  resetStatRows();
  $("#sort").value = "price";
  setSortDir(DEFAULT_SORT_DIR.price);
  state.page = 1;
  updateStatsHint();
  updateFilterCount();
}

function resetFilters() {
  closeMenus();
  clearFilterControls();
  renderSavedSearches("");
  clearTimeout(searchTimer);
  clearTimeout(statTimer);
  clearTimeout(tooltipTimer);
  applyFilters();
}

// ---------- Saved searches (browser-local) ----------

const SAVED_SEARCHES_KEY = "tradepost-saved-searches";
const MAX_SAVED_SEARCHES = 30;
const savedSearchState = { items: [] };

function trText(text) {
  try {
    if (typeof window.TP_TRANSLATE === "function") {
      return window.TP_TRANSLATE(text) || text;
    }
  } catch (_) { /* fall back to English */ }
  return text;
}

function loadSavedSearches() {
  try {
    const raw = JSON.parse(localStorage.getItem(SAVED_SEARCHES_KEY) || "[]");
    if (!Array.isArray(raw)) return [];
    return raw
      .filter((entry) => entry && typeof entry.name === "string" &&
        entry.name.trim() && typeof entry.params === "string")
      .slice(0, MAX_SAVED_SEARCHES)
      .map((entry) => ({
        name: entry.name.trim().slice(0, 60),
        params: entry.params,
        at: Number(entry.at) || 0,
      }));
  } catch (_) {
    return [];
  }
}

function persistSavedSearches() {
  try {
    localStorage.setItem(SAVED_SEARCHES_KEY, JSON.stringify(savedSearchState.items));
    return true;
  } catch (_) {
    return false;
  }
}

function savedSearchParams() {
  const params = shareParams();
  params.delete("page");
  return params.toString();
}

function renderSavedSearches(selected) {
  const select = $("#saved-search");
  if (!select) return;
  const current = selected !== undefined ? selected : select.value;
  select.textContent = "";
  const placeholder = document.createElement("option");
  placeholder.value = "";
  placeholder.textContent = "Load saved search…";
  select.append(placeholder);
  for (const entry of savedSearchState.items) {
    const option = document.createElement("option");
    option.value = entry.name;
    option.textContent = entry.name;
    option.dataset.noI18n = "1";
    select.append(option);
  }
  select.value = savedSearchState.items.some((entry) => entry.name === current) ? current : "";
  const del = $("#delete-search");
  if (del) del.hidden = !select.value;
}

function saveCurrentSearch() {
  const query = $("#query").value.trim();
  const suggestion = query
    ? query.slice(0, 40)
    : `${state.market || "Search"} ${savedSearchState.items.length + 1}`;
  const input = window.prompt(trText("Name this search"), suggestion);
  if (input === null) return;
  const name = input.trim().slice(0, 60);
  if (!name) return;
  const entry = { name, params: savedSearchParams(), at: Date.now() };
  const index = savedSearchState.items.findIndex((item) => item.name === name);
  if (index >= 0) {
    savedSearchState.items[index] = entry;
  } else {
    savedSearchState.items.unshift(entry);
    if (savedSearchState.items.length > MAX_SAVED_SEARCHES) {
      savedSearchState.items.length = MAX_SAVED_SEARCHES;
    }
  }
  if (!persistSavedSearches()) {
    window.alert(trText("Could not save the search in this browser."));
    return;
  }
  renderSavedSearches(name);
}

function deleteSelectedSearch() {
  const select = $("#saved-search");
  const name = select ? select.value : "";
  if (!name) return;
  if (!window.confirm(trText("Delete this saved search?"))) return;
  savedSearchState.items = savedSearchState.items.filter((entry) => entry.name !== name);
  persistSavedSearches();
  renderSavedSearches("");
}

async function applySavedSearch(name) {
  const entry = savedSearchState.items.find((item) => item.name === name);
  if (!entry) return;
  let params;
  try {
    params = new URLSearchParams(entry.params);
  } catch (_) {
    return;
  }
  closeMenus();
  clearFilterControls();
  hideCard();
  clearTimeout(searchTimer);
  clearTimeout(statTimer);
  clearTimeout(tooltipTimer);
  applyShareParams(params);
  if (state.market) localStorage.setItem("tradepost-market", state.market);
  renderSavedSearches(name);
  try {
    await loadMeta();
    search();
  } catch (error) {
    $("#status").textContent = error.message;
  }
}

let searchSeq = 0;

async function search() {
  if (!state.market) return;
  hideCard();
  syncShareURL();
  const sequence = ++searchSeq;
  $("#status").textContent = "Searching…";
  try {
    const data = await api("/v1/items", currentParams());
    if (sequence !== searchSeq) return;
    state.page = data.page || 1;
    state.total = Number(data.total) || 0;
    state.results = data.items || [];
    renderResults();
    $("#results").scrollTop = 0;
  } catch (error) {
    if (sequence !== searchSeq) return;
    $("#status").textContent = error.message;
  }
}

function applyFilters() {
  state.page = 1;
  updateFilterCount();
  search();
}

let searchTimer;
$("#query").addEventListener("input", () => {
  clearTimeout(searchTimer);
  searchTimer = setTimeout(() => {
    state.page = 1;
    search();
  }, 350);
});

$("#search-form").addEventListener("submit", (event) => {
  event.preventDefault();
  clearTimeout(searchTimer);
  state.page = 1;
  search();
});

for (const selector of [
  "#min-ilvl", "#max-ilvl", "#min-req-level", "#max-req-level",
  "#min-price-gold", "#max-price-gold", "#min-bag-slots", "#max-bag-slots",
  "#min-restore", "#max-restore",
]) {
  const input = $(selector);
  let timer;
  input.addEventListener("input", () => {
    updateFilterCount();
    clearTimeout(timer);
    timer = setTimeout(applyFilters, 300);
  });
  input.addEventListener("keydown", (event) => {
    if (event.key !== "Enter") return;
    event.preventDefault();
    clearTimeout(timer);
    applyFilters();
  });
}

$("#restores").addEventListener("change", () => {
  // Clear the amount when the restore type changes (including to Any) so an
  // old mana amount is never sent as health (or vice versa).
  $("#min-restore").value = "";
  $("#max-restore").value = "";
  syncRestoreFields(true);
  applyFilters();
});

let tooltipTimer;
$("#tooltip-query").addEventListener("input", () => {
  updateFilterCount();
  clearTimeout(tooltipTimer);
  tooltipTimer = setTimeout(applyFilters, 350);
});
$("#tooltip-query").addEventListener("keydown", (event) => {
  if (event.key !== "Enter") return;
  event.preventDefault();
  clearTimeout(tooltipTimer);
  applyFilters();
});

let statTimer;
$("#stats-rows").addEventListener("change", (event) => {
  const select = event.target.closest(".stat-key");
  if (!select) return;
  syncStatRow(select.closest(".stat-row"));
  updateStatsHint();
  applyFilters();
});

$("#stats-rows").addEventListener("input", (event) => {
  if (!event.target.closest(".stat-min, .stat-max")) return;
  updateFilterCount();
  clearTimeout(statTimer);
  statTimer = setTimeout(applyFilters, 300);
});

$("#stats-rows").addEventListener("keydown", (event) => {
  if (event.key !== "Enter") return;
  if (!event.target.closest(".stat-min, .stat-max")) return;
  event.preventDefault();
  clearTimeout(statTimer);
  applyFilters();
});

$("#stats-rows").addEventListener("click", (event) => {
  const button = event.target.closest(".stat-remove");
  if (!button) return;
  removeStatRow(button.closest(".stat-row"));
  applyFilters();
});

$("#add-stat").addEventListener("click", () => {
  const row = addStatRow();
  if (!row) return;
  row.querySelector(".stat-key").focus();
});

$("#sort").addEventListener("change", () => {
  setSortDir(DEFAULT_SORT_DIR[$("#sort").value] || "asc");
  applyFilters();
});
$("#sort-dir").addEventListener("click", (event) => {
  const button = event.target.closest("button[data-dir]");
  if (!button || button.getAttribute("aria-pressed") === "true") return;
  setSortDir(button.dataset.dir);
  applyFilters();
});
$("#in-stock").addEventListener("change", applyFilters);
$("#on-auction").addEventListener("change", applyFilters);
$("#dungeon").addEventListener("change", applyFilters);
$("#has-stats").addEventListener("change", () => {
  updateStatsHint();
  applyFilters();
});
$("#filters-reset").addEventListener("click", resetFilters);

$("#saved-search").addEventListener("change", (event) => {
  const name = event.target.value;
  const del = $("#delete-search");
  if (del) del.hidden = !name;
  if (name) applySavedSearch(name);
});
$("#save-search").addEventListener("click", saveCurrentSearch);
$("#delete-search").addEventListener("click", deleteSelectedSearch);

$("#prev-page").addEventListener("click", () => {
  if (state.page <= 1) return;
  state.page -= 1;
  search();
});

$("#next-page").addEventListener("click", () => {
  if (state.page * PAGE_SIZE >= state.total) return;
  state.page += 1;
  search();
});

$("#watch-only").addEventListener("change", renderResults);
$("#copy-link").addEventListener("click", copyShareLink);

$("#auth-cancel").addEventListener("click", () => $("#auth-dialog").close());
$("#auth-form").addEventListener("submit", async (event) => {
  event.preventDefault();
  const code = $("#auth-code").value.toUpperCase().replace(/[^A-Z0-9]/g, "");
  if (code.length < 6) {
    $("#auth-error").textContent = "Enter the code from /tradepost login.";
    return;
  }
  try {
    const result = await api("/v1/auth/redeem", {}, {
      method: "POST",
      body: JSON.stringify({ code }),
    });
    state.session = { character: result.character, expires_at: result.expires_at };
    $("#auth-dialog").close();
    updateAuthUI();
    await mergeWatchAfterLogin();
  } catch (error) {
    $("#auth-error").textContent = error.message;
  }
});

$("#market").addEventListener("change", (event) => {
  state.market = event.target.value;
  localStorage.setItem("tradepost-market", state.market);
  state.selected = null;
  state.page = 1;
  $("#dungeon").value = "";
  hideCard();
  loadMeta().then(search).catch((error) => {
    $("#status").textContent = error.message;
  });
});

document.addEventListener("click", (event) => {
  if (!cardState.pinned) return;
  const card = cardElement();
  if (!card || card.hidden) return;
  if (card.contains(event.target)) return;
  if (event.target.closest && event.target.closest("tr.row")) return;
  hideCard();
});

document.addEventListener("keydown", (event) => {
  if (event.key !== "Escape") return;
  if (cardState.el && !cardState.el.hidden) hideCard();
});

window.addEventListener("resize", () => {
  if (!cardState.el || cardState.el.hidden) return;
  if (cardState.pinned) placeCard(cardState.x, cardState.y);
  else hideCard();
});

$("#results").addEventListener("scroll", () => {
  if (cardState.el && !cardState.el.hidden) hideCard();
});

$("#filters").open = window.innerWidth > 900;
setSortDir(DEFAULT_SORT_DIR[$("#sort").value] || "asc");
buildQualityFilters();
initClassPicker();
addStatRow();
updateFilterCount();
savedSearchState.items = loadSavedSearches();
renderSavedSearches();
loadLive();
setInterval(loadLive, 60_000);

// Deep links: /?q=<item id or name>&market=<market>, plus the full filter set
// written by _shareParams_ (quality, ranges, stats, sort, page…).
const bootParams = new URLSearchParams(window.location.search);
applyShareParams(bootParams);

loadMeta()
  .then(initAuth)
  .then(search)
  .catch((error) => {
    $("#status").textContent = error.message;
  });
