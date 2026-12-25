local ADDON, TP = ...

-- Localization for TradePost. English strings are the keys and the fallback,
-- so every locale that is not explicitly translated shows English text.
-- Use TP.L["English"] (or a local L = TP.L) and format placeholders with
-- string.format, e.g. string.format(L["%d items"], n).
--
-- Keep technical identifiers, item keys, slash commands, addon names, URL
-- paths and source markers (L/C/R, i:/g:/p:) untranslated.

local locale = (GetLocale and GetLocale()) or "enUS"

local de = {
  -- Core ---------------------------------------------------------------
  ["%s error:"] = "%s-Fehler:",
  ["v%s ready. Market: %s. /tradepost help"] =
    "v%s bereit. Markt: %s. /tradepost help",
  ["out of date for this client"] = "veraltet für diesen Client",
  ["addon interface %s, client %s"] = "Addon-Interface %s, Client %s",
  ["Update: %s"] = "Update: %s",
  ["v%s is available"] = "v%s ist verfügbar",
  ["installed %s"] = "installiert %s",
  ["Update via the companion or %s"] = "Update über den Companion oder %s",
  ["companion not detected."] = "Companion nicht erkannt.",
  [" Live prices, web login, watch sync and full metadata are disabled; local data still works."] =
    " Live-Preise, Web-Login, Watch-Sync und vollständige Metadaten sind deaktiviert; lokale Daten funktionieren weiterhin.",
  ["Install/run the companion for full functionality: %s"] =
    "Installiere/starte den Companion für den vollen Funktionsumfang: %s",
  ["Auction House returned an internal error; TradePost will retry its scan in 60 s."] =
    "Das Auktionshaus hat einen internen Fehler zurückgegeben; TradePost versucht den Scan in 60 s erneut.",
  ["auction house error"] = "Auktionshaus-Fehler",
  ["auction house closed"] = "Auktionshaus geschlossen",

  -- Commands ----------------------------------------------------------
  ["never"] = "nie",
  ["%ds ago"] = "vor %ds",
  ["%dm ago"] = "vor %dm",
  ["%dh ago"] = "vor %dh",
  ["%dd ago"] = "vor %dd",
  ["market: %s  [%s]"] = "Markt: %s  [%s]",
  ["local prices: %d items, last scan %s"] =
    "lokale Preise: %d Einträge, letzter Scan %s",
  ["last scan: %d auctions, %d items, %d missing info, %d ms (%s)"] =
    "letzter Scan: %d Auktionen, %d Einträge, %d fehlende Infos, %d ms (%s)",
  ["central data: %s"] = "Zentraldaten: %s",
  ["next client replicate: %d min"] = "nächster Client-Replicate: %d min",
  ["backup scan: %s"] = "Backup-Scan: %s",
  [" (manual)"] = " (manuell)",
  [" (server)"] = " (Server)",
  [" (default)"] = " (Standard)",
  ["scan share: %s"] = "Scan-Anteil: %s",
  ["scan shard: %d of %d, %d unit(s), ~%d keys this hour"] =
    "Scan-Shard: %d von %d, %d Einheit(en), ~%d Keys diese Stunde",
  ["realm: '%s'"] = "Realm: '%s'",
  ["region: %s (%s)"] = "Region: %s (%s)",
  ["ruleset: %s"] = "Regelsatz: %s",
  [" (%s)"] = " (%s)",
  ["realm sources: %s"] = "Realm-Quellen: %s",
  ["none"] = "keine",
  ["set it manually: /tradepost ruleset pve"] =
    "manuell setzen: /tradepost ruleset pve",
  ["faction: %s"] = "Fraktion: %s",
  ["house: %s"] = "Haus: %s",
  ["key: %s"] = "Key: %s",
  ["zone: %s / %s (map %s)"] = "Zone: %s / %s (Karte %s)",
  ["override"] = "Überschreibung",
  ["auto"] = "auto",
  ["known market"] = "bekannter Markt",
  ["game rules"] = "Spielregeln",
  ["commands:"] = "Befehle:",
  ["  /tradepost                  open the settings panel"] =
    "  /tradepost                  Einstellungen öffnen",
  ["  /tradepost scan [force]     scan the auction house"] =
    "  /tradepost scan [force]     Auktionshaus scannen",
  ["  /tradepost status           local data and throttle state"] =
    "  /tradepost status           lokale Daten und Drossel-Status",
  ["  /tradepost market           market detection details"] =
    "  /tradepost market           Details zur Markterkennung",
  ["  /tradepost house auto/alliance/horde/neutral"] =
    "  /tradepost house auto/alliance/horde/neutral",
  ["  /tradepost ruleset auto/pve/pvp/rp/rp-pvp/hc"] =
    "  /tradepost ruleset auto/pve/pvp/rp/rp-pvp/hc",
  ["  /tradepost tooltips on/off  price tooltips"] =
    "  /tradepost tooltips on/off  Preis-Tooltips",
  ["  /tradepost trend on/off     show the 24h price change in tooltips"] =
    "  /tradepost trend on/off     24h-Preisänderung in Tooltips anzeigen",
  ["  /tradepost age on/off       show price age"] =
    "  /tradepost age on/off       Preisalter anzeigen",
  ["  /tradepost supply on/off    show total supply"] =
    "  /tradepost supply on/off    Gesamtangebot anzeigen",
  ["  /tradepost ring [now/on/off/count N]  live data ring"] =
    "  /tradepost ring [now/on/off/count N]  Live-Datenring",
  ["  /tradepost backup [on/off/scan]  browse-based backup full scan"] =
    "  /tradepost backup [on/off/scan]  Browse-basierter vollständiger Backup-Scan",
  ["  /tradepost share [N|auto]   fractured scan share (auto = server suggestion)"] =
    "  /tradepost share [N|auto]   aufgeteilter Scan-Anteil (auto = Server-Vorschlag)",
  ["  /tradepost browse           open the auction data browser"] =
    "  /tradepost browse           Auktionsdaten-Browser öffnen",
  ["  /tradepost oneforall        open the browser in OneForAll"] =
    "  /tradepost oneforall        Browser in OneForAll öffnen",
  ["  /tradepost minimap [on/off] show or hide the minimap button"] =
    "  /tradepost minimap [on/off] Minimap-Button ein- oder ausblenden",
  ["  /tradepost watch [id/key]   toggle a watched item / list the watchlist"] =
    "  /tradepost watch [id/key]   Gegenstand beobachten / Beobachtungsliste zeigen",
  ["  /tradepost watch sync       rebuild the Auctionator watchlist"] =
    "  /tradepost watch sync       Auctionator-Beobachtungsliste neu aufbauen",
  ["  /tradepost alert <id|key> above|below <gold>  set a local price alert"] =
    "  /tradepost alert <id|key> above|below <gold>  lokalen Preisalarm setzen",
  ["  /tradepost alert clear <id|key>  remove a local price alert"] =
    "  /tradepost alert clear <id|key>  lokalen Preisalarm entfernen",
  ["  /tradepost alerts           list local price alerts"] =
    "  /tradepost alerts           lokale Preisalarme auflisten",
  ["  /tradepost favourites on/off mirror Auctionator favourites into the watchlist"] =
    "  /tradepost favourites on/off Auctionator-Favoriten in die Beobachtungsliste spiegeln",
  ["  /tradepost favorites sync   push the watchlist into the default AH stars"] =
    "  /tradepost favorites sync   Beobachtungsliste in die AH-Standardsterne übernehmen",
  ["  /tradepost login            get a short web login code"] =
    "  /tradepost login            kurzen Web-Login-Code anfordern",
  ["  /tradepost bridge [on/off]  Auctionator display bridge"] =
    "  /tradepost bridge [on/off]  Auctionator-Anzeige-Bridge",
  ["  /tradepost bridgetest [id]  original vs current Auctionator price"] =
    "  /tradepost bridgetest [id]  ursprünglicher vs. aktueller Auctionator-Preis",
  ["  /tradepost export [clear/save/local] buffer status / flush / local test"] =
    "  /tradepost export [clear/save/local] Pufferstatus / Flush / lokaler Test",
  ["  /tradepost meta status|start|stop|force|enable|disable  full item metadata backfill (admin)"] =
    "  /tradepost meta status|start|stop|force|enable|disable  vollständiger Metadaten-Backfill (Admin)",
  ["  /tradepost clear            clear local prices for this market"] =
    "  /tradepost clear            lokale Preise für diesen Markt löschen",
  ["  /tradepost debug            toggle debug output"] =
    "  /tradepost debug            Debug-Ausgabe umschalten",
  ["  /tradepost lasterror        show the last caught error"] =
    "  /tradepost lasterror        letzten abgefangenen Fehler zeigen",
  ["usage: /tradepost house auto/alliance/horde/neutral"] =
    "Verwendung: /tradepost house auto/alliance/horde/neutral",
  ["house override: %s -> %s"] = "Haus-Überschreibung: %s -> %s",
  ["server suggests: %s"] = "Server empfiehlt: %s",
  [" based on %s active in 24 h"] = " basierend auf %s Aktiven in 24 h",
  ["usage: /tradepost share N|auto"] = "Verwendung: /tradepost share N|auto",
  [" (server suggestion)"] = " (Server-Vorschlag)",
  ["usage: /tradepost share 1|2|5|10|20|50|100|1000|auto"] =
    "Verwendung: /tradepost share 1|2|5|10|20|50|100|1000|auto",
  ["backup scan on"] = "Backup-Scan an",
  ["backup scan off"] = "Backup-Scan aus",
  ["backup scan did not start"] = "Backup-Scan wurde nicht gestartet",
  ["usage: /tradepost backup on|off|scan"] =
    "Verwendung: /tradepost backup on|off|scan",
  ["usage: /tradepost ruleset auto/pve/pvp/rp/rp-pvp/hc"] =
    "Verwendung: /tradepost ruleset auto/pve/pvp/rp/rp-pvp/hc",
  ["ruleset: %s (%s)"] = "Regelsatz: %s (%s)",
  ["tooltips: %s"] = "Tooltips: %s",
  ["tooltip trend: %s"] = "Tooltip-Trend: %s",
  ["show age: %s"] = "Alter anzeigen: %s",
  ["show supply: %s"] = "Angebot anzeigen: %s",
  ["ring off"] = "Ring aus",
  ["minimap button shown"] = "Minimap-Button eingeblendet",
  ["minimap button hidden"] = "Minimap-Button ausgeblendet",
  ["watchlist is empty. Use /tradepost watch <itemID> or right-click a browser row."] =
    "Die Beobachtungsliste ist leer. Nutze /tradepost watch <itemID> oder Rechtsklick auf eine Browser-Zeile.",
  ["watchlist (%d):"] = "Beobachtungsliste (%d):",
  ["usage: /tradepost watch <itemID / i:id / g:id:ilvl>"] =
    "Verwendung: /tradepost watch <itemID / i:id / g:id:ilvl>",
  ["watching %s"] = "beobachte %s",
  ["unwatched %s"] = "nicht mehr beobachtet: %s",
  ["usage: /tradepost alert clear <id|key>"] =
    "Verwendung: /tradepost alert clear <id|key>",
  ["alert cleared for %s"] = "Alarm entfernt für %s",
  ["no alert for %s"] = "kein Alarm für %s",
  ["usage: /tradepost alert <id|key> above|below <gold>"] =
    "Verwendung: /tradepost alert <id|key> above|below <gold>",
  ["alert set: %s %s %s"] = "Alarm gesetzt: %s %s %s",
  ["Auctionator favourites sync off"] = "Auctionator-Favoriten-Sync aus",
  ["Auctionator favourites sync: %s"] = "Auctionator-Favoriten-Sync: %s",
  ["export saved to disk"] = "Export auf der Festplatte gespeichert",
  ["debug: %s"] = "Debug: %s",
  ["%s: %s (%s)"] = "%s: %s (%s)",
  ["no error recorded"] = "kein Fehler aufgezeichnet",
  ["above"] = "über",
  ["below"] = "unter",

  -- Settings ----------------------------------------------------------
  ["Command:"] = "Befehl:",
  ["Auto"] = "Auto",
  ["Alliance"] = "Allianz",
  ["Horde"] = "Horde",
  ["Neutral"] = "Neutral",
  ["Price tooltips"] = "Preis-Tooltips",
  ["Show TradePost prices in item tooltips."] =
    "Zeigt TradePost-Preise in Gegenstands-Tooltips.",
  ["Show price age"] = "Preisalter anzeigen",
  ["Append how old the price data is."] =
    "Hängt an, wie alt die Preisdaten sind.",
  ["Show supply"] = "Angebot anzeigen",
  ["Append the total quantity listed on the auction house."] =
    "Hängt die insgesamt im Auktionshaus gelistete Menge an.",
  ["Debug output"] = "Debug-Ausgabe",
  ["Print extra diagnostics to the chat frame."] =
    "Gibt zusätzliche Diagnosen im Chat aus.",
  ["Tooltip trend"] = "Tooltip-Trend",
  ["Append the 24h price change to item tooltips when a previous day's price is known."] =
    "Hängt die 24h-Preisänderung an Gegenstands-Tooltips an, wenn ein Preis vom Vortag bekannt ist.",
  ["Live data ring"] = "Live-Datenring",
  ["Load crowd-sourced live price snapshots from the TradePost_Data slots. Requires the companion."] =
    "Lädt Crowd-Live-Preissnapshots aus den TradePost_Data-Slots. Benötigt den Companion.",
  ["Auctionator bridge"] = "Auctionator-Bridge",
  ["Replace Auctionator's displayed prices with TradePost prices."] =
    "Ersetzt die von Auctionator angezeigten Preise durch TradePost-Preise.",
  ["Auctionator favourites sync"] = "Auctionator-Favoriten-Sync",
  ["Mirror Auctionator favourites into the TradePost watchlist."] =
    "Spiegelt Auctionator-Favoriten in die TradePost-Beobachtungsliste.",
  ["Minimap button"] = "Minimap-Button",
  ["Show the TradePost button on the minimap. Shift-drag moves it; shift-right-click hides it."] =
    "Zeigt den TradePost-Button auf der Minimap. Shift-Ziehen verschiebt ihn; Shift-Rechtsklick blendet ihn aus.",
  ["Backup scan"] = "Backup-Scan",
  ["Opt-in: crawl browse pages in parallel with a full scan. Only stored when the full scan fails."] =
    "Opt-in: durchsucht Browse-Seiten parallel zu einem vollständigen Scan. Wird nur gespeichert, wenn der vollständige Scan fehlschlägt.",
  ["Ring slots"] = "Ring-Slots",
  ["Ring slots: %s"] = "Ring-Slots: %s",
  ["Scan share: %s"] = "Scan-Anteil: %s",
  ["Number of TradePost_Data ring slots. Changing it requires a /reload to reset loaded slots."] =
    "Anzahl der TradePost_Data-Ring-Slots. Eine Änderung erfordert /reload, um geladene Slots zurückzusetzen.",
  ["Scan share"] = "Scan-Anteil",
  ["Right end: full scan through C_AuctionHouse.ReplicateItems. Moving left reads a weighted browse slice: units come from the local/central item counts, large classes are split into subclasses, and every shard covers roughly the same number of keys. The server suggests a share from the active players; moving the slider overrides it. Use /tradepost share auto to follow the server again."] =
    "Rechtes Ende: vollständiger Scan über C_AuctionHouse.ReplicateItems. Weiter links wird ein gewichteter Browse-Ausschnitt gelesen: Einheiten stammen aus den lokalen/zentralen Gegenstandszählungen, große Klassen werden in Unterklassen aufgeteilt, und jeder Shard deckt ungefähr dieselbe Anzahl Keys ab. Der Server schlägt einen Anteil anhand der aktiven Spieler vor; das Verschieben des Reglers überschreibt ihn. Nutze /tradepost share auto, um wieder dem Server zu folgen.",
  ["Auction house override"] = "Auktionshaus-Überschreibung",
  ["Force this auction house market instead of detecting it from your faction and zone."] =
    "Erzwingt diesen Auktionshaus-Markt, statt ihn aus Fraktion und Zone zu erkennen.",
  ["Status"] = "Status",
  ["Actions"] = "Aktionen",
  ["Scan now"] = "Jetzt scannen",
  ["Request an auction house scan now (the client throttle still applies)."] =
    "Fordert jetzt einen Auktionshaus-Scan an (die Client-Drossel gilt weiterhin).",
  ["Browse"] = "Durchsuchen",
  ["Open the auction data browser."] = "Öffnet den Auktionsdaten-Browser.",
  ["Auctionator list sync"] = "Auctionator-Listen-Sync",
  ["Rebuild the Auctionator shopping/wish list from the TradePost watchlist."] =
    "Baut die Auctionator-Einkaufs-/Wunschliste aus der TradePost-Beobachtungsliste neu auf.",
  ["AH favorites sync"] = "AH-Favoriten-Sync",
  ["Push the TradePost watchlist into the default Auction House favorites (requires the AH)."] =
    "Überträgt die TradePost-Beobachtungsliste in die Standard-Auktionshaus-Favoriten (erfordert das AH).",
  ["Login code"] = "Login-Code",
  ["Request a short login code for the TradePost companion site. Requires the companion."] =
    "Fordert einen kurzen Login-Code für die TradePost-Companion-Seite an. Benötigt den Companion.",
  ["Export save"] = "Export speichern",
  ["Flush the export buffer to SavedVariables so the companion can pick it up."] =
    "Schreibt den Exportpuffer in die SavedVariables, damit der Companion ihn übernehmen kann.",
  ["Clear local data"] = "Lokale Daten löschen",
  ["Delete all locally scanned prices for the current market."] =
    "Löscht alle lokal gescannten Preise für den aktuellen Markt.",
  ["|cffff5555Advanced / Admin|r"] = "|cffff5555Erweitert / Admin|r",
  ["|cffff5555WARNING:|r Full metadata sync collects complete item tooltips (all lines and stats). This can make SavedVariables and uploads very large, and the client will load the companion acknowledgement addons while it runs."] =
    "|cffff5555WARNUNG:|r Der vollständige Metadaten-Sync sammelt komplette Gegenstands-Tooltips (alle Zeilen und Werte). Das kann SavedVariables und Uploads sehr groß machen, und der Client lädt währenddessen die Companion-Bestätigungs-Addons.",
  ["|cffff5555Enable full metadata sync|r"] =
    "|cffff5555Vollständigen Metadaten-Sync aktivieren|r",
  ["Advanced/admin: backfill complete item tooltip details for every known item. Off by default because the payload is large. Requires the companion."] =
    "Erweitert/Admin: füllt vollständige Gegenstands-Tooltip-Details für jeden bekannten Gegenstand nach. Standardmäßig aus, weil die Nutzlast groß ist. Benötigt den Companion.",
  ["Admin full sync: off"] = "Admin-Vollsync: aus",
  ["Meta start"] = "Meta starten",
  ["Start the metadata backfill now, even if it already ran today. Requires the companion."] =
    "Startet den Metadaten-Backfill jetzt, auch wenn er heute bereits lief. Benötigt den Companion.",
  ["Meta stop"] = "Meta stoppen",
  ["Stop the metadata backfill. The pending batch and queue are kept. Requires the companion."] =
    "Stoppt den Metadaten-Backfill. Ausstehender Batch und Warteschlange bleiben erhalten. Benötigt den Companion.",
  ["Force refresh all"] = "Alles neu erzwingen",
  ["Discard the pending batch and requeue every known item for a full refresh. Requires the companion."] =
    "Verwirft den ausstehenden Batch und stellt jeden bekannten Gegenstand für eine vollständige Aktualisierung erneut in die Warteschlange. Benötigt den Companion.",
  ["enable full metadata sync first"] =
    "Aktiviere zuerst den vollständigen Metadaten-Sync",
  ["admin full sync must be enabled from the settings panel"] =
    "Der Admin-Vollsync muss im Einstellungsfenster aktiviert werden",
  ["Addon: v%s"] = "Addon: v%s",
  [" (outdated for client)"] = " (veraltet für Client)",
  [" (v%s available)"] = " (v%s verfügbar)",
  ["Companion: |cff33ff99running|r"] = "Companion: |cff33ff99läuft|r",
  ["Companion: |cffff5555not detected|r (local data only)"] =
    "Companion: |cffff5555nicht erkannt|r (nur lokale Daten)",
  -- Companion detection: states, diagnostics, warning command -------------
  ["Companion: |cffff5555stale heartbeat|r (local data only)"] =
    "Companion: |cffff5555veralteter Heartbeat|r (nur lokale Daten)",
  ["Companion: |cffff5555not running|r (local data only)"] =
    "Companion: |cffff5555läuft nicht|r (nur lokale Daten)",
  ["companion state: %s"] = "Companion-Status: %s",
  ["companion heartbeat age: %ds"] = "Companion-Heartbeat-Alter: %ds",
  ["companion heartbeat: none"] = "Companion-Heartbeat: keiner",
  ["companion updated age: %ds"] = "Companion-Aktualisierung: vor %ds",
  ["companion updated: none"] = "Companion-Aktualisierung: keine",
  ["companion: legacy status addon (no heartbeat)"] =
    "Companion: altes Status-Addon (kein Heartbeat)",
  ["companion status addon loaded: %s"] = "Companion-Status-Addon geladen: %s",
  ["companion addon latest: %s"] = "Companion-Addon neueste Version: %s",
  ["companion addon url: %s"] = "Companion-Addon-URL: %s",
  ["companion share: %s"] = "Companion-Scan-Anteil: %s",
  ["companion active 24h: %s"] = "Companion aktive Spieler 24h: %s",
  ["companion stale units: %d"] = "Companion veraltete Einheiten: %d",
  ["companion warning on"] = "Companion-Warnung an",
  ["companion warning off"] = "Companion-Warnung aus",
  ["companion warning: %s"] = "Companion-Warnung: %s",
  ["  /tradepost companion        companion detection diagnostics"] =
    "  /tradepost companion        Companion-Erkennungsdiagnose",
  ["  /tradepost warning on/off   show or hide the companion warning"] =
    "  /tradepost warning on/off   Companion-Warnung ein-/ausblenden",
  ["Disable this warning with /tradepost warning off."] =
    "Diese Warnung mit /tradepost warning off deaktivieren.",
  ["Market: %s  [%s]"] = "Markt: %s  [%s]",
  ["Local: %d items, last scan %s"] = "Lokal: %d Einträge, letzter Scan %s",
  ["Central: %s"] = "Zentral: %s",
  ["Live ring: seq %s (%d items)"] = "Live-Ring: Seq %s (%d Einträge)",
  ["|cffff5555Admin full sync: companion not detected|r"] =
    "|cffff5555Admin-Vollsync: Companion nicht erkannt|r",
  ["Server suggests: %s"] = "Server empfiehlt: %s",
  [" (%d active)"] = " (%d aktiv)",
  ["Full scan"] = "Vollständiger Scan",
  ["Clear all locally scanned TradePost prices for %s?"] =
    "Alle lokal gescannten TradePost-Preise für %s löschen?",
  ["|cffff5555WARNING:|r Full metadata sync collects complete item tooltip text for every known item. This can make SavedVariables and uploads very large. Enable the advanced/admin backfill?"] =
    "|cffff5555WARNUNG:|r Der vollständige Metadaten-Sync sammelt kompletten Gegenstands-Tooltip-Text für jeden bekannten Gegenstand. Das kann SavedVariables und Uploads sehr groß machen. Erweiterten/Admin-Backfill aktivieren?",
  ["Force a full metadata refresh? The pending batch is discarded and every known item is queued again."] =
    "Eine vollständige Metadaten-Aktualisierung erzwingen? Der ausstehende Batch wird verworfen und jeder bekannte Gegenstand erneut eingereiht.",

  -- Companion warning (browser banner + settings) ----------------------
  ["Companion warning"] = "Companion-Warnung",
  ["Show a warning in the browser and chat when the TradePost companion is not detected."] =
    "Zeigt eine Warnung im Browser und im Chat, wenn der TradePost-Companion nicht erkannt wird.",
  ["Companion not detected — live data, web login and sync disabled."] =
    "Companion nicht erkannt — Live-Daten, Web-Login und Sync deaktiviert.",
  ["Install and run the TradePost companion for live prices, web login, watchlist sync and metadata. /tradepost warning off disables this warning."] =
    "Installiere und starte den TradePost-Companion für Live-Preise, Web-Login, Watchlist-Sync und Metadaten. /tradepost warning off deaktiviert diese Warnung.",
  ["Disable companion warnings. Re-enable with /tradepost warning on or in Settings."] =
    "Companion-Warnungen deaktivieren. Mit /tradepost warning on oder in den Einstellungen wieder aktivieren.",

  -- Tooltips ----------------------------------------------------------
  ["24h: %+.1f%%"] = "24h: %+.1f%%",
  ["tooltips disabled after an error; /tradepost tooltips on to retry"] =
    "Tooltips nach einem Fehler deaktiviert; /tradepost tooltips on zum erneuten Versuch",

  -- Browser -----------------------------------------------------------
  ["Item #%s"] = "Gegenstand #%s",
  ["TradePost — Auction Data"] = "TradePost — Auktionsdaten",
  ["Search"] = "Suchen",
  ["Sort: price"] = "Sortierung: Preis",
  ["Sort: age"] = "Sortierung: Alter",
  ["Sort: quality"] = "Sortierung: Qualität",
  ["Sort: ilvl"] = "Sortierung: ilvl",
  ["Sort: name"] = "Sortierung: Name",
  ["asc"] = "auf",
  ["desc"] = "ab",
  ["Sort key"] = "Sortierschlüssel",
  ["Click to cycle name, price, age, quality and item level."] =
    "Klicken, um Name, Preis, Alter, Qualität und Gegenstandsstufe zu durchlaufen.",
  ["Sort direction"] = "Sortierrichtung",
  ["Click to switch between ascending and descending."] =
    "Klicken, um zwischen aufsteigend und absteigend zu wechseln.",
  ["Quality: any"] = "Qualität: alle",
  ["Quality: %s"] = "Qualität: %s",
  ["Any quality"] = "Alle Qualitäten",
  ["Class: any"] = "Klasse: alle",
  ["Class: %s"] = "Klasse: %s",
  ["Class: %s — %s"] = "Klasse: %s — %s",
  ["Subclass: any"] = "Unterklasse: alle",
  ["Subclass: %s"] = "Unterklasse: %s",
  -- Browser category dropdowns
  ["Any class"] = "Alle Klassen",
  ["Any category"] = "Alle Kategorien",
  ["Any subclass"] = "Alle Unterklassen",
  ["Select a category first"] = "Wähle zuerst eine Kategorie",
  ["Has stats"] = "Hat Werte",
  ["In stock"] = "Verfügbar",
  ["ilvl"] = "ilvl",
  ["price (g)"] = "Preis (g)",
  ["ITEM"] = "GEGENSTAND",
  ["PRICE"] = "PREIS",
  ["AGE / QTY"] = "ALTER / MENGE",
  ["Toggle watchlist"] = "Beobachtungsliste umschalten",
  ["Watchlist"] = "Beobachtungsliste",
  ["Click to watch or unwatch this item"] =
    "Klicken, um diesen Gegenstand zu beobachten oder nicht mehr zu beobachten",
  ["Alert: %s %s"] = "Alarm: %s %s",
  ["Triggered"] = "Ausgelöst",
  ["%d / %d items  ·  %s  ·  %s"] =
    "%d / %d Einträge  ·  %s  ·  %s",
  ["minimap button hidden; /tradepost minimap or the addon settings bring it back"] =
    "Minimap-Button ausgeblendet; /tradepost minimap oder die Addon-Einstellungen holen ihn zurück",
  ["minimap button hidden; /tradepost minimap shows it again"] =
    "Minimap-Button ausgeblendet; /tradepost minimap zeigt ihn wieder an",
  ["Left click: browse auction prices"] = "Linksklick: Auktionspreise durchsuchen",
  ["Right click: open settings"] = "Rechtsklick: Einstellungen öffnen",
  ["Shift + drag: move around the minimap"] =
    "Shift + Ziehen: rund um die Minimap bewegen",
  ["Shift + right click: hide the button"] =
    "Shift + Rechtsklick: Button ausblenden",

  -- Browser fuzzy search ----------------------------------------------
  ["Fuzzy"] = "Fuzzy",
  ["Fuzzy search"] = "Fuzzy-Suche",
  ["Search item names and full item tooltip text (all words must match)."] =
    "Durchsucht Gegenstandsnamen und den vollständigen Tooltip-Text (alle Wörter müssen passen).",
  ["Normal Auction House search: matches item names and full item tooltip text. Loads all items in the selected category and filters them locally; narrow the category for complete results."] =
    "Normale Auktionshaus-Suche: findet Gegenstandsnamen und den vollständigen Tooltip-Text. Lädt alle Gegenstände der gewählten Kategorie und filtert sie lokal; grenze die Kategorie für vollständige Ergebnisse ein.",

  -- Watch / alerts ----------------------------------------------------
  ["Auction House favorites synced: %d item(s)"] =
    "Auktionshaus-Favoriten synchronisiert: %d Eintrag/Einträge",
  ["Auctionator favourites: %d item(s), watchlist now %d item(s)"] =
    "Auctionator-Favoriten: %d Eintrag/Einträge, Beobachtungsliste jetzt %d Eintrag/Einträge",
  ["Auctionator API is not available"] = "Auctionator-API ist nicht verfügbar",
  ["Auctionator shopping list API is not available"] =
    "Auctionator-Einkaufslisten-API ist nicht verfügbar",
  ["no item names cached yet; hover the items or reopen the browser first"] =
    "noch keine Gegenstandsnamen zwischengespeichert; bewege den Mauszeiger über die Gegenstände oder öffne zuerst den Browser",
  ["could not update Auctionator: %s"] =
    "Auctionator konnte nicht aktualisiert werden: %s",
  ["Auctionator watchlist updated: %d item(s)"] =
    "Auctionator-Beobachtungsliste aktualisiert: %d Eintrag/Einträge",
  [" (%d waiting for item data)"] = " (%d warten auf Gegenstandsdaten)",
  ["login code: |cffffd100%s|r"] = "Login-Code: |cffffd100%s|r",
  ["open https://tradepost.b4b0.de/ and enter it (valid 10 min)."] =
    "Öffne https://tradepost.b4b0.de/ und gib ihn dort ein (10 Min. gültig).",
  ["expires at %s."] = "läuft ab um %s.",
  ["no login code in game. Open http://127.0.0.1:8787 to read it,"] =
    "kein Login-Code im Spiel. Öffne http://127.0.0.1:8787, um ihn zu lesen,",
  ["or restart the game once and try /tradepost login again."] =
    "oder starte das Spiel einmal neu und versuche /tradepost login erneut.",
  ["login codes need the TradePost companion (not detected)."] =
    "Login-Codes benötigen den TradePost-Companion (nicht erkannt).",
  ["Install/run it from https://github.com/Babo96/tradepost"] =
    "Installiere/starte ihn von https://github.com/Babo96/tradepost",
  ["requesting a login code from the companion (may take a few minutes)..."] =
    "fordere einen Login-Code vom Companion an (kann einige Minuten dauern)...",
  ["the code also appears at http://127.0.0.1:8787"] =
    "der Code erscheint auch unter http://127.0.0.1:8787",
  ["|cffffd100alert|r %s%s is %s %s (now %s)"] =
    "|cffffd100Alarm|r %s%s ist %s %s (jetzt %s)",
  ["no alerts for %s. Use /tradepost alert <id|key> above|below <gold>"] =
    "keine Alarme für %s. Nutze /tradepost alert <id|key> above|below <gold>",
  ["alerts (%d) for %s:"] = "Alarme (%d) für %s:",
  ["no local price"] = "kein lokaler Preis",
  ["  |cffff5555[triggered]|r"] = "  |cffff5555[ausgelöst]|r",
  ["  %s%s %s %s  now %s%s"] = "  %s%s %s %s  jetzt %s%s",

  -- Scanner -----------------------------------------------------------
  ["now"] = "jetzt",
  ["%d min"] = "%d min",
  ["no auction data after 15 min; another addon may hold the scan. Try again later or /tradepost backup scan."] =
    "keine Auktionsdaten nach 15 min; ein anderes Addon hält möglicherweise den Scan. Versuche es später erneut oder /tradepost backup scan.",
  ["still waiting for auction data; retrying the full scan request..."] =
    "warte weiterhin auf Auktionsdaten; wiederhole die Anfrage für den vollständigen Scan...",
  ["a scan is already running"] = "ein Scan läuft bereits",
  ["already waiting for auction data; /tradepost scan force reprocesses a cached list"] =
    "warte bereits auf Auktionsdaten; /tradepost scan force verarbeitet eine zwischengespeicherte Liste erneut",
  ["Auction House error; scan retry in %s"] =
    "Auktionshaus-Fehler; Scan-Wiederholung in %s",
  ["reprocessing cached list (%d auctions)"] =
    "verarbeite zwischengespeicherte Liste erneut (%d Auktionen)",
  ["cached list is empty after restart; client throttle: %s"] =
    "zwischengespeicherte Liste ist nach dem Neustart leer; Client-Drossel: %s",
  ["recent scan; next scan in %s (/tradepost status)"] =
    "kürzlicher Scan; nächster Scan in %s (/tradepost status)",
  ["cached auction list is from another market; client throttle: %s"] =
    "zwischengespeicherte Auktionsliste stammt aus einem anderen Markt; Client-Drossel: %s",
  ["cached auction list is stale; client throttle: %s"] =
    "zwischengespeicherte Auktionsliste ist veraltet; Client-Drossel: %s",
  ["client throttle active; next replicate in %s"] =
    "Client-Drossel aktiv; nächster Replicate in %s",
  ["could not request a scan: %s"] = "Scan konnte nicht angefordert werden: %s",
  ["scan requested; waiting for auction data..."] =
    "Scan angefordert; warte auf Auktionsdaten...",
  ["still waiting for auction data; the server can take a minute or two..."] =
    "warte weiterhin auf Auktionsdaten; der Server kann ein bis zwei Minuten brauchen...",
  ["scanning %d auctions..."] = "scanne %d Auktionen...",
  ["shard scan 1/%d (shard %d) stored %d auctions, %d items in %.1f s"] =
    "Shard-Scan 1/%d (Shard %d) gespeichert: %d Auktionen, %d Einträge in %.1f s",
  ["backup scan stored %d auctions, %d items in %.1f s (browse crawl)"] =
    "Backup-Scan gespeichert: %d Auktionen, %d Einträge in %.1f s (Browse-Crawl)",
  ["scanned %d auctions, %d items in %.1f s (%d missing item info)"] =
    "%d Auktionen gescannt, %d Einträge in %.1f s (%d fehlende Gegenstandsinfos)",
  ["regular scan succeeded"] = "regulärer Scan erfolgreich",

  -- Shard scan --------------------------------------------------------
  ["Full scan (replicate)"] = "Vollständiger Scan (Replicate)",
  ["1/%d"] = "1/%d",
  ["%d unit%s, ~%d keys"] = "%d Einheit%s, ~%d Keys",
  ["%d unit%s"] = "%d Einheit%s",
  ["fractured scans need the browse API; using a full scan from now on"] =
    "aufgeteilte Scans benötigen die Browse-API; verwende ab jetzt einen vollständigen Scan",
  ["open the auction house to run a shard scan"] =
    "öffne das Auktionshaus, um einen Shard-Scan auszuführen",
  ["shard scan %s (shard %d, %d unit%s, ~%d keys%s)"] =
    "Shard-Scan %s (Shard %d, %d Einheit%s, ~%d Keys%s)",
  [", 1/%d items"] = ", 1/%d Gegenstände",
  [" · coverage-prioritized"] = " · abdeckungsoptimiert",

  -- Browse scan -------------------------------------------------------
  ["TradePost background scan — %s"] = "TradePost-Hintergrundscan — %s",
  ["unit %d/%d · %d keys"] = "Einheit %d/%d · %d Keys",
  ["shard scan stopped (%s); stored the pages already read"] =
    "Shard-Scan gestoppt (%s); bereits gelesene Seiten gespeichert",
  ["backup scan stopped: %s"] = "Backup-Scan gestoppt: %s",
  ["paused by user interaction"] = "durch Benutzerinteraktion pausiert",
  ["backup scan unavailable: the client has no browse API"] =
    "Backup-Scan nicht verfügbar: der Client hat keine Browse-API",
  ["open the auction house before starting a backup scan"] =
    "öffne das Auktionshaus, bevor du einen Backup-Scan startest",
  ["backup scan is already running"] = "Backup-Scan läuft bereits",
  ["backup scan started (partitioned browse crawl)"] =
    "Backup-Scan gestartet (partitionierter Browse-Crawl)",
  ["too many queries"] = "zu viele Abfragen",
  ["timed out"] = "Zeitüberschreitung",
  ["no auction pages for %d s"] = "keine Auktionsseiten für %d s",
  ["backup scan finished without usable rows"] =
    "Backup-Scan ohne verwertbare Zeilen beendet",
  ["backup scan discarded: the browse cap truncated a partition"] =
    "Backup-Scan verworfen: das Browse-Limit hat eine Partition abgeschnitten",
  ["backup scan discarded: only %d item keys (local market has %d)"] =
    "Backup-Scan verworfen: nur %d Gegenstands-Keys (lokaler Markt hat %d)",
  ["on, running (%d keys, %d queries, class %s)"] =
    "an, läuft (%d Keys, %d Abfragen, Klasse %s)",
  ["on, waiting for the replicate scan (%d keys)"] =
    "an, warte auf den Replicate-Scan (%d Keys)",
  ["on, last %d min ago"] = "an, zuletzt vor %d min",
  ["on, not run yet"] = "an, noch nicht ausgeführt",
  ["off"] = "aus",
  ["on"] = "an",

  -- Ring --------------------------------------------------------------
  ["live price data is out of sync; requesting a full snapshot."] =
    "Live-Preisdaten sind nicht synchron; fordere einen vollständigen Snapshot an.",
  ["live data ring wrapped; /reload to continue live updates"] =
    "Live-Datenring umgelaufen; /reload für weitere Live-Updates",
  ["live data ring needs the TradePost companion (not detected)."] =
    "Der Live-Datenring benötigt den TradePost-Companion (nicht erkannt).",
  ["ring window %d already applied (seq %s)"] =
    "Ring-Fenster %d bereits angewendet (Seq %s)",
  ["ring loaded window %d"] = "Ring-Fenster %d geladen",
  ["ring window %d already loaded"] = "Ring-Fenster %d bereits geladen",
  ["ring window %d not applied (missing, stale, or disabled)"] =
    "Ring-Fenster %d nicht angewendet (fehlend, veraltet oder deaktiviert)",
  ["ring: %s  slots=%s  window=%s  lastWindow=%s"] =
    "Ring: %s  Slots=%s  Fenster=%s  letztesFenster=%s",
  ["live: seq=%s  items=%d  generated=%s"] =
    "Live: Seq=%s  Einträge=%d  erzeugt=%s",
  ["usage: /tradepost ring count <n>"] =
    "Verwendung: /tradepost ring count <n>",
  ["ring slots set to %d (reload to reset loaded slots)"] =
    "Ring-Slots auf %d gesetzt (/reload, um geladene Slots zurückzusetzen)",

  -- Bridge ------------------------------------------------------------
  ["Auctionator bridge: unsupported Database layout"] =
    "Auctionator-Bridge: nicht unterstütztes Database-Layout",
  ["Auctionator display bridge active (our prices replace Auctionator's)"] =
    "Auctionator-Anzeige-Bridge aktiv (unsere Preise ersetzen die von Auctionator)",
  ["Auctionator bridge is not active"] = "Auctionator-Bridge ist nicht aktiv",
  ["Auctionator display bridge off; TP tooltips re-enabled"] =
    "Auctionator-Anzeige-Bridge aus; TP-Tooltips wieder aktiviert",
  ["Auctionator bridge: %s  (config=%s, TP tooltips=%s)"] =
    "Auctionator-Bridge: %s  (Konfig=%s, TP-Tooltips=%s)",
  ["Auctionator is not loaded"] = "Auctionator ist nicht geladen",
  ["bridgetest item=%s keys=%s"] = "Bridgetest Gegenstand=%s Keys=%s",
  ["  our=%s  source=%s  ageSec=%s"] = "  unser=%s  Quelle=%s  AlterSek=%s",
  ["  original=%s  ageDays=%s"] = "  original=%s  AlterTage=%s",
  ["  current=%s  ageDays=%s"] = "  aktuell=%s  AlterTage=%s",
  ["  bridge=%s  tooltips=%s"] = "  Bridge=%s  Tooltips=%s",

  -- OneForAll ----------------------------------------------------------
  ["Auction prices, filters, watchlist and alerts."] =
    "Auktionspreise, Filter, Beobachtungsliste und Alarme.",
  ["OneForAll is not available or disabled."] =
    "OneForAll ist nicht verfügbar oder deaktiviert.",
  ["OneForAll panel registration failed: %s"] =
    "OneForAll-Panel-Registrierung fehlgeschlagen: %s",
  ["unknown error"] = "unbekannter Fehler",

  -- Central / local ---------------------------------------------------
  ["base v%s"] = "Basis v%s",
  ["base none"] = "Basis keine",
  ["live seq %s + %s"] = "Live-Seq %s + %s",
  ["local prices cleared for %s"] = "lokale Preise gelöscht für %s",

  -- Export ------------------------------------------------------------
  ["SaveAddOns is not available; export will be written on /reload"] =
    "SaveAddOns ist nicht verfügbar; der Export wird bei /reload geschrieben",
  ["export buffer cleared"] = "Exportpuffer geleert",
  ["local DB is empty; run /tradepost scan after the client throttle"] =
    "lokale DB ist leer; führe /tradepost scan nach der Client-Drossel aus",
  ["exported %d local prices for %s (scan %s)"] =
    "%d lokale Preise exportiert für %s (Scan %s)",
  ["export: %d scan(s), last %s"] = "Export: %d Scan(s), zuletzt %s",
  [" (%d bytes)"] = " (%d Bytes)",
  ["live flush: %s (C_AddOns.SaveAddOns)"] =
    "Live-Flush: %s (C_AddOns.SaveAddOns)",
  ["last %s"] = "zuletzt %s",
  ["not yet"] = "noch nicht",
  ["SavedVariables: TRADEPOST_EXPORT (also written on /reload or logout)"] =
    "SavedVariables: TRADEPOST_EXPORT (wird auch bei /reload oder Logout geschrieben)",

  -- Meta --------------------------------------------------------------
  ["metadata sync %s (%s synced)"] =
    "Metadaten-Sync %s (%s synchronisiert)",
  ["finished"] = "beendet",
  ["complete"] = "abgeschlossen",
  ["metadata: %d item(s) not cached yet; retry pass %d in 60s"] =
    "Metadaten: %d Gegenstand/Gegenstände noch nicht zwischengespeichert; Wiederholungsdurchgang %d in 60s",
  ["metadata sync needs the TradePost companion (not detected)."] =
    "Der Metadaten-Sync benötigt den TradePost-Companion (nicht erkannt).",
  ["admin full metadata sync is disabled. Enable it in /tradepost settings under Advanced / Admin first."] =
    "Der vollständige Admin-Metadaten-Sync ist deaktiviert. Aktiviere ihn zuerst in /tradepost settings unter Erweitert / Admin.",
  ["metadata sync already ran today (%s); use /tradepost meta force to refresh now"] =
    "Der Metadaten-Sync lief heute bereits (%s); nutze /tradepost meta force, um jetzt zu aktualisieren",
  ["metadata collection complete; waiting for the next SavedVariables flush"] =
    "Metadaten-Sammlung abgeschlossen; warte auf den nächsten SavedVariables-Flush",
  ["no known items to sync yet; scan the auction house first."] =
    "noch keine bekannten Gegenstände zum Synchronisieren; scanne zuerst das Auktionshaus.",
  ["metadata sync started: %s queued, batch size %d"] =
    "Metadaten-Sync gestartet: %s eingereiht, Batch-Größe %d",
  ["metadata sync stopped. Pending batch/queue data is kept."] =
    "Metadaten-Sync gestoppt. Ausstehende Batch-/Warteschlangendaten bleiben erhalten.",
  ["waiting for ack (timed out)"] = "warte auf Bestätigung (Zeitüberschreitung)",
  ["waiting for ack"] = "warte auf Bestätigung",
  ["paused"] = "pausiert",
  ["running"] = "läuft",
  ["enabled (idle)"] = "aktiviert (inaktiv)",
  ["Admin full sync: %s   Queued %d/%d   Synced %d   Details %d"] =
    "Admin-Vollsync: %s   Eingereiht %d/%d   Synchronisiert %d   Details %d",
  ["   Last run %s"] = "   Letzter Lauf %s",
  ["   Batch %d (%d items)"] = "   Batch %d (%d Einträge)",
  ["   Batch %d"] = "   Batch %d",
  ["queue persists in TRADEPOST_META_QUEUE; details in TRADEPOST_ITEM_DETAILS"] =
    "Warteschlange bleibt in TRADEPOST_META_QUEUE; Details in TRADEPOST_ITEM_DETAILS",
  ["batches require a companion ack via TradePost_Ack_00..15; newly installed ack addons are only discovered after a client restart"] =
    "Batches benötigen eine Companion-Bestätigung über TradePost_Ack_00..15; neu installierte Ack-Addons werden erst nach einem Client-Neustart erkannt",
  ["last full pass completed; use /tradepost meta force to requeue every item"] =
    "letzter vollständiger Durchgang abgeschlossen; nutze /tradepost meta force, um jeden Gegenstand erneut einzureihen",
  ["  /tradepost meta missing [refresh]  fetch metadata/names missing for this client locale (admin)"] =
    "  /tradepost meta missing [refresh]  fehlende Metadaten/Namen für diese Client-Sprache abrufen (Admin)",
  ["requested missing item list from companion; wait a few seconds, then /reload and run /tradepost meta missing again"] =
    "fehlende Gegenstandsliste vom Companion angefordert; warte ein paar Sekunden, dann /reload und erneut /tradepost meta missing ausführen",
  ["no missing items returned by the companion; refreshing the list; wait a few seconds, then /reload and run /tradepost meta missing again"] =
    "keine fehlenden Gegenstände vom Companion erhalten; Liste wird aktualisiert; warte ein paar Sekunden, dann /reload und erneut /tradepost meta missing ausführen",
  ["queued %d missing item(s) for this locale"] =
    "%d fehlende Gegenstände für diese Sprache eingereiht",
}

-- Simplified Chinese (zhCN). Same key set as the German table above.
local zh = {
  -- Core ---------------------------------------------------------------
  ["%s error:"] = "%s 错误:",
  ["v%s ready. Market: %s. /tradepost help"] =
    "v%s 已就绪。市场: %s。/tradepost help",
  ["out of date for this client"] = "对当前客户端已过期",
  ["addon interface %s, client %s"] = "插件接口 %s，客户端 %s",
  ["Update: %s"] = "更新: %s",
  ["v%s is available"] = "v%s 可用",
  ["installed %s"] = "已安装 %s",
  ["Update via the companion or %s"] = "通过伴侣程序更新，或 %s",
  ["companion not detected."] = "未检测到伴侣程序。",
  [" Live prices, web login, watch sync and full metadata are disabled; local data still works."] =
    " 实时价格、网页登录、关注同步和完整元数据已禁用；本地数据仍可使用。",
  ["Install/run the companion for full functionality: %s"] =
    "安装/运行伴侣程序以启用完整功能: %s",
  ["Auction House returned an internal error; TradePost will retry its scan in 60 s."] =
    "拍卖行返回内部错误；TradePost 将在 60 秒后重试扫描。",
  ["auction house error"] = "拍卖行错误",
  ["auction house closed"] = "拍卖行已关闭",

  -- Commands ----------------------------------------------------------
  ["never"] = "从未",
  ["%ds ago"] = "%d 秒前",
  ["%dm ago"] = "%d 分钟前",
  ["%dh ago"] = "%d 小时前",
  ["%dd ago"] = "%d 天前",
  ["market: %s  [%s]"] = "市场: %s  [%s]",
  ["local prices: %d items, last scan %s"] =
    "本地价格: %d 件物品，上次扫描 %s",
  ["last scan: %d auctions, %d items, %d missing info, %d ms (%s)"] =
    "上次扫描: %d 个拍卖，%d 件物品，%d 条缺失信息，%d 毫秒 (%s)",
  ["central data: %s"] = "中央数据: %s",
  ["next client replicate: %d min"] = "下次客户端复制: %d 分钟",
  ["backup scan: %s"] = "备份扫描: %s",
  [" (manual)"] = " (手动)",
  [" (server)"] = " (服务器)",
  [" (default)"] = " (默认)",
  ["scan share: %s"] = "扫描份额: %s",
  ["scan shard: %d of %d, %d unit(s), ~%d keys this hour"] =
    "扫描分片: %d/%d，%d 个单元，本小时约 %d 个键",
  ["realm: '%s'"] = "服务器: '%s'",
  ["region: %s (%s)"] = "地区: %s (%s)",
  ["ruleset: %s"] = "规则集: %s",
  [" (%s)"] = " (%s)",
  ["realm sources: %s"] = "服务器来源: %s",
  ["none"] = "无",
  ["set it manually: /tradepost ruleset pve"] =
    "手动设置: /tradepost ruleset pve",
  ["faction: %s"] = "阵营: %s",
  ["house: %s"] = "拍卖行: %s",
  ["key: %s"] = "键: %s",
  ["zone: %s / %s (map %s)"] = "区域: %s / %s（地图 %s）",
  ["override"] = "覆盖",
  ["auto"] = "自动",
  ["known market"] = "已知市场",
  ["game rules"] = "游戏规则",
  ["commands:"] = "命令:",
  ["  /tradepost                  open the settings panel"] =
    "  /tradepost                  打开设置面板",
  ["  /tradepost scan [force]     scan the auction house"] =
    "  /tradepost scan [force]     扫描拍卖行",
  ["  /tradepost status           local data and throttle state"] =
    "  /tradepost status           本地数据与限流状态",
  ["  /tradepost market           market detection details"] =
    "  /tradepost market           市场检测详情",
  ["  /tradepost house auto/alliance/horde/neutral"] =
    "  /tradepost house auto/alliance/horde/neutral",
  ["  /tradepost ruleset auto/pve/pvp/rp/rp-pvp/hc"] =
    "  /tradepost ruleset auto/pve/pvp/rp/rp-pvp/hc",
  ["  /tradepost tooltips on/off  price tooltips"] =
    "  /tradepost tooltips on/off  价格提示信息",
  ["  /tradepost trend on/off     show the 24h price change in tooltips"] =
    "  /tradepost trend on/off     在提示信息中显示 24 小时价格变动",
  ["  /tradepost age on/off       show price age"] =
    "  /tradepost age on/off       显示价格时效",
  ["  /tradepost supply on/off    show total supply"] =
    "  /tradepost supply on/off    显示总供应量",
  ["  /tradepost ring [now/on/off/count N]  live data ring"] =
    "  /tradepost ring [now/on/off/count N]  实时数据环",
  ["  /tradepost backup [on/off/scan]  browse-based backup full scan"] =
    "  /tradepost backup [on/off/scan]  基于浏览的备份完整扫描",
  ["  /tradepost share [N|auto]   fractured scan share (auto = server suggestion)"] =
    "  /tradepost share [N|auto]   分散扫描份额 (auto = 服务器建议)",
  ["  /tradepost browse           open the auction data browser"] =
    "  /tradepost browse           打开拍卖数据浏览器",
  ["  /tradepost oneforall        open the browser in OneForAll"] =
    "  /tradepost oneforall        在 OneForAll 中打开浏览器",
  ["  /tradepost minimap [on/off] show or hide the minimap button"] =
    "  /tradepost minimap [on/off] 显示或隐藏小地图按钮",
  ["  /tradepost watch [id/key]   toggle a watched item / list the watchlist"] =
    "  /tradepost watch [id/key]   切换关注物品 / 列出关注列表",
  ["  /tradepost watch sync       rebuild the Auctionator watchlist"] =
    "  /tradepost watch sync       重建 Auctionator 关注列表",
  ["  /tradepost alert <id|key> above|below <gold>  set a local price alert"] =
    "  /tradepost alert <id|key> above|below <gold>  设置本地价格提醒",
  ["  /tradepost alert clear <id|key>  remove a local price alert"] =
    "  /tradepost alert clear <id|key>  移除本地价格提醒",
  ["  /tradepost alerts           list local price alerts"] =
    "  /tradepost alerts           列出本地价格提醒",
  ["  /tradepost favourites on/off mirror Auctionator favourites into the watchlist"] =
    "  /tradepost favourites on/off 将 Auctionator 收藏夹同步到关注列表",
  ["  /tradepost favorites sync   push the watchlist into the default AH stars"] =
    "  /tradepost favorites sync   将关注列表推送到拍卖行默认星标",
  ["  /tradepost login            get a short web login code"] =
    "  /tradepost login            获取简短的网页登录代码",
  ["  /tradepost bridge [on/off]  Auctionator display bridge"] =
    "  /tradepost bridge [on/off]  Auctionator 显示桥接",
  ["  /tradepost bridgetest [id]  original vs current Auctionator price"] =
    "  /tradepost bridgetest [id]  原始价格与当前 Auctionator 价格对比",
  ["  /tradepost export [clear/save/local] buffer status / flush / local test"] =
    "  /tradepost export [clear/save/local] 缓冲区状态 / 刷新 / 本地测试",
  ["  /tradepost meta status|start|stop|force|enable|disable  full item metadata backfill (admin)"] =
    "  /tradepost meta status|start|stop|force|enable|disable  完整物品元数据回填（管理员）",
  ["  /tradepost clear            clear local prices for this market"] =
    "  /tradepost clear            清除当前市场的本地价格",
  ["  /tradepost debug            toggle debug output"] =
    "  /tradepost debug            切换调试输出",
  ["  /tradepost lasterror        show the last caught error"] =
    "  /tradepost lasterror        显示上次捕获的错误",
  ["usage: /tradepost house auto/alliance/horde/neutral"] =
    "用法: /tradepost house auto/alliance/horde/neutral",
  ["house override: %s -> %s"] = "拍卖行覆盖: %s -> %s",
  ["server suggests: %s"] = "服务器建议: %s",
  [" based on %s active in 24 h"] = " 基于 24 小时内 %s 个活跃玩家",
  ["usage: /tradepost share N|auto"] = "用法: /tradepost share N|auto",
  [" (server suggestion)"] = " (服务器建议)",
  ["usage: /tradepost share 1|2|5|10|20|50|100|1000|auto"] =
    "用法: /tradepost share 1|2|5|10|20|50|100|1000|auto",
  ["backup scan on"] = "备份扫描开启",
  ["backup scan off"] = "备份扫描关闭",
  ["backup scan did not start"] = "备份扫描未启动",
  ["usage: /tradepost backup on|off|scan"] =
    "用法: /tradepost backup on|off|scan",
  ["usage: /tradepost ruleset auto/pve/pvp/rp/rp-pvp/hc"] =
    "用法: /tradepost ruleset auto/pve/pvp/rp/rp-pvp/hc",
  ["ruleset: %s (%s)"] = "规则集: %s (%s)",
  ["tooltips: %s"] = "提示信息: %s",
  ["tooltip trend: %s"] = "提示信息趋势: %s",
  ["show age: %s"] = "显示时效: %s",
  ["show supply: %s"] = "显示供应量: %s",
  ["ring off"] = "数据环关闭",
  ["minimap button shown"] = "小地图按钮已显示",
  ["minimap button hidden"] = "小地图按钮已隐藏",
  ["watchlist is empty. Use /tradepost watch <itemID> or right-click a browser row."] =
    "关注列表为空。使用 /tradepost watch <itemID> 或右键点击浏览器中的行。",
  ["watchlist (%d):"] = "关注列表 (%d):",
  ["usage: /tradepost watch <itemID / i:id / g:id:ilvl>"] =
    "用法: /tradepost watch <itemID / i:id / g:id:ilvl>",
  ["watching %s"] = "已关注 %s",
  ["unwatched %s"] = "已取消关注 %s",
  ["usage: /tradepost alert clear <id|key>"] =
    "用法: /tradepost alert clear <id|key>",
  ["alert cleared for %s"] = "已清除 %s 的提醒",
  ["no alert for %s"] = "没有 %s 的提醒",
  ["usage: /tradepost alert <id|key> above|below <gold>"] =
    "用法: /tradepost alert <id|key> above|below <gold>",
  ["alert set: %s %s %s"] = "已设置提醒: %s %s %s",
  ["Auctionator favourites sync off"] = "Auctionator 收藏夹同步关闭",
  ["Auctionator favourites sync: %s"] = "Auctionator 收藏夹同步: %s",
  ["export saved to disk"] = "导出已保存到磁盘",
  ["debug: %s"] = "调试: %s",
  ["%s: %s (%s)"] = "%s: %s (%s)",
  ["no error recorded"] = "未记录错误",
  ["above"] = "高于",
  ["below"] = "低于",

  -- Settings ----------------------------------------------------------
  ["Command:"] = "命令:",
  ["Auto"] = "自动",
  ["Alliance"] = "联盟",
  ["Horde"] = "部落",
  ["Neutral"] = "中立",
  ["Price tooltips"] = "价格提示信息",
  ["Show TradePost prices in item tooltips."] =
    "在物品提示信息中显示 TradePost 价格。",
  ["Show price age"] = "显示价格时效",
  ["Append how old the price data is."] =
    "附加价格数据的时效信息。",
  ["Show supply"] = "显示供应量",
  ["Append the total quantity listed on the auction house."] =
    "附加拍卖行中上架的总数量。",
  ["Debug output"] = "调试输出",
  ["Print extra diagnostics to the chat frame."] =
    "在聊天框中打印额外诊断信息。",
  ["Tooltip trend"] = "提示信息趋势",
  ["Append the 24h price change to item tooltips when a previous day's price is known."] =
    "已知前一日价格时，在物品提示信息中附加 24 小时价格变动。",
  ["Live data ring"] = "实时数据环",
  ["Load crowd-sourced live price snapshots from the TradePost_Data slots. Requires the companion."] =
    "从 TradePost_Data 槽位加载众包实时价格快照。需要伴侣程序。",
  ["Auctionator bridge"] = "Auctionator 桥接",
  ["Replace Auctionator's displayed prices with TradePost prices."] =
    "用 TradePost 价格替换 Auctionator 显示的价格。",
  ["Auctionator favourites sync"] = "Auctionator 收藏夹同步",
  ["Mirror Auctionator favourites into the TradePost watchlist."] =
    "将 Auctionator 收藏夹同步到 TradePost 关注列表。",
  ["Minimap button"] = "小地图按钮",
  ["Show the TradePost button on the minimap. Shift-drag moves it; shift-right-click hides it."] =
    "在小地图上显示 TradePost 按钮。Shift 拖动可移动；Shift 右键点击可隐藏。",
  ["Backup scan"] = "备份扫描",
  ["Opt-in: crawl browse pages in parallel with a full scan. Only stored when the full scan fails."] =
    "可选：与完整扫描并行抓取浏览页面。仅在完整扫描失败时保存。",
  ["Ring slots"] = "环槽位",
  ["Ring slots: %s"] = "环槽位: %s",
  ["Scan share: %s"] = "扫描份额: %s",
  ["Number of TradePost_Data ring slots. Changing it requires a /reload to reset loaded slots."] =
    "TradePost_Data 环槽位数量。更改后需要 /reload 重置已加载的槽位。",
  ["Scan share"] = "扫描份额",
  ["Right end: full scan through C_AuctionHouse.ReplicateItems. Moving left reads a weighted browse slice: units come from the local/central item counts, large classes are split into subclasses, and every shard covers roughly the same number of keys. The server suggests a share from the active players; moving the slider overrides it. Use /tradepost share auto to follow the server again."] =
    "最右端：通过 C_AuctionHouse.ReplicateItems 进行完整扫描。向左移动会读取加权的浏览片段：单元数量来自本地/中央物品计数，大型类别会拆分为子类别，每个分片覆盖大致相同数量的键。服务器会根据活跃玩家建议份额；移动滑块将覆盖该建议。使用 /tradepost share auto 可重新跟随服务器。",
  ["Auction house override"] = "拍卖行覆盖",
  ["Force this auction house market instead of detecting it from your faction and zone."] =
    "强制使用此拍卖行市场，而不是根据阵营和区域自动检测。",
  ["Status"] = "状态",
  ["Actions"] = "操作",
  ["Scan now"] = "立即扫描",
  ["Request an auction house scan now (the client throttle still applies)."] =
    "立即请求拍卖行扫描（客户端限流仍然生效）。",
  ["Browse"] = "浏览",
  ["Open the auction data browser."] = "打开拍卖数据浏览器。",
  ["Auctionator list sync"] = "Auctionator 列表同步",
  ["Rebuild the Auctionator shopping/wish list from the TradePost watchlist."] =
    "根据 TradePost 关注列表重建 Auctionator 购物/愿望列表。",
  ["AH favorites sync"] = "拍卖行收藏夹同步",
  ["Push the TradePost watchlist into the default Auction House favorites (requires the AH)."] =
    "将 TradePost 关注列表推送到拍卖行默认收藏夹（需要打开拍卖行）。",
  ["Login code"] = "登录代码",
  ["Request a short login code for the TradePost companion site. Requires the companion."] =
    "为 TradePost 伴侣程序网站请求简短的登录代码。需要伴侣程序。",
  ["Export save"] = "保存导出",
  ["Flush the export buffer to SavedVariables so the companion can pick it up."] =
    "将导出缓冲区写入 SavedVariables，以便伴侣程序读取。",
  ["Clear local data"] = "清除本地数据",
  ["Delete all locally scanned prices for the current market."] =
    "删除当前市场所有本地扫描的价格。",
  ["|cffff5555Advanced / Admin|r"] = "|cffff5555高级 / 管理员|r",
  ["|cffff5555WARNING:|r Full metadata sync collects complete item tooltips (all lines and stats). This can make SavedVariables and uploads very large, and the client will load the companion acknowledgement addons while it runs."] =
    "|cffff5555警告:|r 完整元数据同步会收集完整的物品提示信息（所有行和属性）。这会使 SavedVariables 和上传数据变得非常大，并且运行期间客户端会加载伴侣程序确认插件。",
  ["|cffff5555Enable full metadata sync|r"] =
    "|cffff5555启用完整元数据同步|r",
  ["Advanced/admin: backfill complete item tooltip details for every known item. Off by default because the payload is large. Requires the companion."] =
    "高级/管理员：为每个已知物品回填完整的物品提示信息详情。由于数据量较大，默认关闭。需要伴侣程序。",
  ["Admin full sync: off"] = "管理员完整同步: 关闭",
  ["Meta start"] = "启动元数据",
  ["Start the metadata backfill now, even if it already ran today. Requires the companion."] =
    "立即启动元数据回填，即使今天已经运行过。需要伴侣程序。",
  ["Meta stop"] = "停止元数据",
  ["Stop the metadata backfill. The pending batch and queue are kept. Requires the companion."] =
    "停止元数据回填。待处理的批次和队列会保留。需要伴侣程序。",
  ["Force refresh all"] = "强制刷新全部",
  ["Discard the pending batch and requeue every known item for a full refresh. Requires the companion."] =
    "丢弃待处理批次并将每个已知物品重新排队以完整刷新。需要伴侣程序。",
  ["enable full metadata sync first"] =
    "请先启用完整元数据同步",
  ["admin full sync must be enabled from the settings panel"] =
    "必须在设置面板中启用管理员完整同步",
  ["Addon: v%s"] = "插件: v%s",
  [" (outdated for client)"] = " (对客户端已过期)",
  [" (v%s available)"] = " (v%s 可用)",
  ["Companion: |cff33ff99running|r"] = "伴侣程序: |cff33ff99运行中|r",
  ["Companion: |cffff5555not detected|r (local data only)"] =
    "伴侣程序: |cffff5555未检测到|r（仅本地数据）",
  ["Companion: |cffff5555stale heartbeat|r (local data only)"] =
    "伴侣程序: |cffff5555心跳过期|r（仅本地数据）",
  ["Companion: |cffff5555not running|r (local data only)"] =
    "伴侣程序: |cffff5555未运行|r（仅本地数据）",
  ["companion state: %s"] = "伴侣程序状态: %s",
  ["companion heartbeat age: %ds"] = "伴侣程序心跳时间: %d 秒",
  ["companion heartbeat: none"] = "伴侣程序心跳: 无",
  ["companion updated age: %ds"] = "伴侣程序更新时间: %d 秒前",
  ["companion updated: none"] = "伴侣程序更新: 无",
  ["companion: legacy status addon (no heartbeat)"] =
    "伴侣程序: 旧版状态插件（无心跳）",
  ["companion status addon loaded: %s"] = "伴侣程序状态插件已加载: %s",
  ["companion addon latest: %s"] = "伴侣程序插件最新版本: %s",
  ["companion addon url: %s"] = "伴侣程序插件 URL: %s",
  ["companion share: %s"] = "伴侣程序份额: %s",
  ["companion active 24h: %s"] = "伴侣程序 24 小时活跃: %s",
  ["companion stale units: %d"] = "伴侣程序过期单元: %d",
  ["companion warning on"] = "伴侣程序警告开启",
  ["companion warning off"] = "伴侣程序警告关闭",
  ["companion warning: %s"] = "伴侣程序警告: %s",
  ["  /tradepost companion        companion detection diagnostics"] =
    "  /tradepost companion        伴侣程序检测诊断",
  ["  /tradepost warning on/off   show or hide the companion warning"] =
    "  /tradepost warning on/off   显示或隐藏伴侣程序警告",
  ["Disable this warning with /tradepost warning off."] =
    "使用 /tradepost warning off 禁用此警告。",
  ["Market: %s  [%s]"] = "市场: %s  [%s]",
  ["Local: %d items, last scan %s"] = "本地: %d 件物品，上次扫描 %s",
  ["Central: %s"] = "中央: %s",
  ["Live ring: seq %s (%d items)"] = "实时环: 序列 %s（%d 件物品）",
  ["|cffff5555Admin full sync: companion not detected|r"] =
    "|cffff5555管理员完整同步: 未检测到伴侣程序|r",
  ["Server suggests: %s"] = "服务器建议: %s",
  [" (%d active)"] = " (%d 活跃)",
  ["Full scan"] = "完整扫描",
  ["Clear all locally scanned TradePost prices for %s?"] =
    "清除 %s 所有本地扫描的 TradePost 价格？",
  ["|cffff5555WARNING:|r Full metadata sync collects complete item tooltip text for every known item. This can make SavedVariables and uploads very large. Enable the advanced/admin backfill?"] =
    "|cffff5555警告:|r 完整元数据同步会收集每个已知物品的完整物品提示信息文本。这会使 SavedVariables 和上传数据变得非常大。是否启用高级/管理员回填？",
  ["Force a full metadata refresh? The pending batch is discarded and every known item is queued again."] =
    "强制完整元数据刷新？待处理批次将被丢弃，并且每个已知物品都会重新排队。",

  -- Companion warning (browser banner + settings) ----------------------
  ["Companion warning"] = "伴侣程序警告",
  ["Show a warning in the browser and chat when the TradePost companion is not detected."] =
    "未检测到 TradePost 伴侣程序时，在浏览器和聊天中显示警告。",
  ["Companion not detected — live data, web login and sync disabled."] =
    "未检测到伴侣程序 — 实时数据、网页登录和同步已禁用。",
  ["Install and run the TradePost companion for live prices, web login, watchlist sync and metadata. /tradepost warning off disables this warning."] =
    "安装并运行 TradePost 伴侣程序以启用实时价格、网页登录、关注列表同步和元数据。/tradepost warning off 可禁用此警告。",
  ["Disable companion warnings. Re-enable with /tradepost warning on or in Settings."] =
    "禁用伴侣程序警告。可通过 /tradepost warning on 或在设置中重新启用。",

  -- Tooltips ----------------------------------------------------------
  ["24h: %+.1f%%"] = "24小时: %+.1f%%",
  ["tooltips disabled after an error; /tradepost tooltips on to retry"] =
    "出错后提示信息已禁用；使用 /tradepost tooltips on 重试",

  -- Browser -----------------------------------------------------------
  ["Item #%s"] = "物品 #%s",
  ["TradePost — Auction Data"] = "TradePost — 拍卖数据",
  ["Search"] = "搜索",
  ["Sort: price"] = "排序: 价格",
  ["Sort: age"] = "排序: 时效",
  ["Sort: quality"] = "排序: 品质",
  ["Sort: ilvl"] = "排序: ilvl",
  ["Sort: name"] = "排序: 名称",
  ["asc"] = "升序",
  ["desc"] = "降序",
  ["Sort key"] = "排序键",
  ["Click to cycle name, price, age, quality and item level."] =
    "点击循环切换名称、价格、时效、品质和物品等级。",
  ["Sort direction"] = "排序方向",
  ["Click to switch between ascending and descending."] =
    "点击在升序和降序之间切换。",
  ["Quality: any"] = "品质: 任意",
  ["Quality: %s"] = "品质: %s",
  ["Any quality"] = "任意品质",
  ["Class: any"] = "类别: 任意",
  ["Class: %s"] = "类别: %s",
  ["Class: %s — %s"] = "类别: %s — %s",
  ["Subclass: any"] = "子类别: 任意",
  ["Subclass: %s"] = "子类别: %s",
  ["Any class"] = "任意类别",
  ["Any category"] = "任意分类",
  ["Any subclass"] = "任意子类别",
  ["Select a category first"] = "请先选择分类",
  ["Has stats"] = "有属性",
  ["In stock"] = "有库存",
  ["ilvl"] = "ilvl",
  ["price (g)"] = "价格 (金)",
  ["ITEM"] = "物品",
  ["PRICE"] = "价格",
  ["AGE / QTY"] = "时效 / 数量",
  ["Toggle watchlist"] = "切换关注列表",
  ["Watchlist"] = "关注列表",
  ["Click to watch or unwatch this item"] =
    "点击关注或取消关注此物品",
  ["Alert: %s %s"] = "提醒: %s %s",
  ["Triggered"] = "已触发",
  ["%d / %d items  ·  %s  ·  %s"] =
    "%d / %d 件物品  ·  %s  ·  %s",
  ["minimap button hidden; /tradepost minimap or the addon settings bring it back"] =
    "小地图按钮已隐藏；使用 /tradepost minimap 或插件设置可恢复",
  ["minimap button hidden; /tradepost minimap shows it again"] =
    "小地图按钮已隐藏；使用 /tradepost minimap 可再次显示",
  ["Left click: browse auction prices"] = "左键点击: 浏览拍卖价格",
  ["Right click: open settings"] = "右键点击: 打开设置",
  ["Shift + drag: move around the minimap"] =
    "Shift + 拖动: 沿小地图移动",
  ["Shift + right click: hide the button"] =
    "Shift + 右键点击: 隐藏按钮",

  -- Browser fuzzy search ----------------------------------------------
  ["Fuzzy"] = "模糊",
  ["Fuzzy search"] = "模糊搜索",
  ["Search item names and full item tooltip text (all words must match)."] =
    "搜索物品名称和完整物品提示信息文本（所有词语都必须匹配）。",
  ["Normal Auction House search: matches item names and full item tooltip text. Loads all items in the selected category and filters them locally; narrow the category for complete results."] =
    "普通拍卖行搜索：匹配物品名称和完整物品提示信息文本。会加载所选分类中的所有物品并在本地筛选；请缩小分类范围以获得完整结果。",

  -- Watch / alerts ----------------------------------------------------
  ["Auction House favorites synced: %d item(s)"] =
    "拍卖行收藏夹已同步: %d 件物品",
  ["Auctionator favourites: %d item(s), watchlist now %d item(s)"] =
    "Auctionator 收藏夹: %d 件物品，关注列表现有 %d 件物品",
  ["Auctionator API is not available"] = "Auctionator API 不可用",
  ["Auctionator shopping list API is not available"] =
    "Auctionator 购物列表 API 不可用",
  ["no item names cached yet; hover the items or reopen the browser first"] =
    "尚未缓存物品名称；请将鼠标悬停在物品上或先重新打开浏览器",
  ["could not update Auctionator: %s"] =
    "无法更新 Auctionator: %s",
  ["Auctionator watchlist updated: %d item(s)"] =
    "Auctionator 关注列表已更新: %d 件物品",
  [" (%d waiting for item data)"] = " (%d 个等待物品数据)",
  ["login code: |cffffd100%s|r"] = "登录代码: |cffffd100%s|r",
  ["open https://tradepost.b4b0.de/ and enter it (valid 10 min)."] =
    "打开 https://tradepost.b4b0.de/ 并输入（10 分钟内有效）。",
  ["expires at %s."] = "过期时间 %s。",
  ["no login code in game. Open http://127.0.0.1:8787 to read it,"] =
    "游戏内没有登录代码。打开 http://127.0.0.1:8787 查看，",
  ["or restart the game once and try /tradepost login again."] =
    "或重启游戏一次后再次尝试 /tradepost login。",
  ["login codes need the TradePost companion (not detected)."] =
    "登录代码需要 TradePost 伴侣程序（未检测到）。",
  ["Install/run it from https://github.com/Babo96/tradepost"] =
    "从 https://github.com/Babo96/tradepost 安装/运行",
  ["requesting a login code from the companion (may take a few minutes)..."] =
    "正在向伴侣程序请求登录代码（可能需要几分钟）...",
  ["the code also appears at http://127.0.0.1:8787"] =
    "该代码也会显示在 http://127.0.0.1:8787",
  ["|cffffd100alert|r %s%s is %s %s (now %s)"] =
    "|cffffd100提醒|r %s%s 处于 %s %s（当前 %s）",
  ["no alerts for %s. Use /tradepost alert <id|key> above|below <gold>"] =
    "没有 %s 的提醒。使用 /tradepost alert <id|key> above|below <gold>",
  ["alerts (%d) for %s:"] = "提醒 (%d) 个（%s）:",
  ["no local price"] = "无本地价格",
  ["  |cffff5555[triggered]|r"] = "  |cffff5555[已触发]|r",
  ["  %s%s %s %s  now %s%s"] = "  %s%s %s %s  当前 %s%s",

  -- Scanner -----------------------------------------------------------
  ["now"] = "现在",
  ["%d min"] = "%d 分钟",
  ["no auction data after 15 min; another addon may hold the scan. Try again later or /tradepost backup scan."] =
    "15 分钟后仍无拍卖数据；可能是其他插件占用了扫描。请稍后重试或使用 /tradepost backup scan。",
  ["still waiting for auction data; retrying the full scan request..."] =
    "仍在等待拍卖数据；正在重试完整扫描请求...",
  ["a scan is already running"] = "已有扫描正在运行",
  ["already waiting for auction data; /tradepost scan force reprocesses a cached list"] =
    "已在等待拍卖数据；/tradepost scan force 可重新处理缓存的列表",
  ["Auction House error; scan retry in %s"] =
    "拍卖行错误；将在 %s 后重试扫描",
  ["reprocessing cached list (%d auctions)"] =
    "正在重新处理缓存列表（%d 个拍卖）",
  ["cached list is empty after restart; client throttle: %s"] =
    "重启后缓存列表为空；客户端限流: %s",
  ["recent scan; next scan in %s (/tradepost status)"] =
    "最近已扫描；下次扫描在 %s 后（/tradepost status）",
  ["cached auction list is from another market; client throttle: %s"] =
    "缓存的拍卖列表来自其他市场；客户端限流: %s",
  ["cached auction list is stale; client throttle: %s"] =
    "缓存的拍卖列表已过期；客户端限流: %s",
  ["client throttle active; next replicate in %s"] =
    "客户端限流生效中；下次复制在 %s 后",
  ["could not request a scan: %s"] = "无法请求扫描: %s",
  ["scan requested; waiting for auction data..."] =
    "已请求扫描；正在等待拍卖数据...",
  ["still waiting for auction data; the server can take a minute or two..."] =
    "仍在等待拍卖数据；服务器可能需要一两分钟...",
  ["scanning %d auctions..."] = "正在扫描 %d 个拍卖...",
  ["shard scan 1/%d (shard %d) stored %d auctions, %d items in %.1f s"] =
    "分片扫描 1/%d（分片 %d）已保存 %d 个拍卖，%d 件物品，用时 %.1f 秒",
  ["backup scan stored %d auctions, %d items in %.1f s (browse crawl)"] =
    "备份扫描已保存 %d 个拍卖，%d 件物品，用时 %.1f 秒（浏览抓取）",
  ["scanned %d auctions, %d items in %.1f s (%d missing item info)"] =
    "已扫描 %d 个拍卖，%d 件物品，用时 %.1f 秒（%d 条物品信息缺失）",
  ["regular scan succeeded"] = "常规扫描成功",

  -- Shard scan --------------------------------------------------------
  ["Full scan (replicate)"] = "完整扫描（复制）",
  ["1/%d"] = "1/%d",
  ["%d unit%s, ~%d keys"] = "%d 个单元%s，约 %d 个键",
  ["%d unit%s"] = "%d 个单元%s",
  ["fractured scans need the browse API; using a full scan from now on"] =
    "分散扫描需要浏览 API；从现在起使用完整扫描",
  ["open the auction house to run a shard scan"] =
    "打开拍卖行以运行分片扫描",
  ["shard scan %s (shard %d, %d unit%s, ~%d keys%s)"] =
    "分片扫描 %s（分片 %d，%d 个单元%s，约 %d 个键%s）",
  [", 1/%d items"] = "，1/%d 件物品",
  [" · coverage-prioritized"] = " · 按覆盖优先",

  -- Browse scan -------------------------------------------------------
  ["TradePost background scan — %s"] = "TradePost 后台扫描 — %s",
  ["unit %d/%d · %d keys"] = "单元 %d/%d · %d 个键",
  ["shard scan stopped (%s); stored the pages already read"] =
    "分片扫描已停止（%s）；已保存已读取的页面",
  ["backup scan stopped: %s"] = "备份扫描已停止: %s",
  ["paused by user interaction"] = "因用户交互而暂停",
  ["backup scan unavailable: the client has no browse API"] =
    "备份扫描不可用：客户端没有浏览 API",
  ["open the auction house before starting a backup scan"] =
    "开始备份扫描前请先打开拍卖行",
  ["backup scan is already running"] = "备份扫描已在运行",
  ["backup scan started (partitioned browse crawl)"] =
    "备份扫描已启动（分区浏览抓取）",
  ["too many queries"] = "查询过多",
  ["timed out"] = "超时",
  ["no auction pages for %d s"] = "%d 秒内没有拍卖页面",
  ["backup scan finished without usable rows"] =
    "备份扫描结束，没有可用行",
  ["backup scan discarded: the browse cap truncated a partition"] =
    "备份扫描已丢弃：浏览上限截断了一个分区",
  ["backup scan discarded: only %d item keys (local market has %d)"] =
    "备份扫描已丢弃：仅有 %d 个物品键（本地市场有 %d 个）",
  ["on, running (%d keys, %d queries, class %s)"] =
    "开启，运行中（%d 个键，%d 次查询，类别 %s）",
  ["on, waiting for the replicate scan (%d keys)"] =
    "开启，等待复制扫描（%d 个键）",
  ["on, last %d min ago"] = "开启，上次 %d 分钟前",
  ["on, not run yet"] = "开启，尚未运行",
  ["off"] = "关闭",
  ["on"] = "开启",

  -- Ring --------------------------------------------------------------
  ["live price data is out of sync; requesting a full snapshot."] =
    "实时价格数据不同步；正在请求完整快照。",
  ["live data ring wrapped; /reload to continue live updates"] =
    "实时数据环已回绕；使用 /reload 继续实时更新",
  ["live data ring needs the TradePost companion (not detected)."] =
    "实时数据环需要 TradePost 伴侣程序（未检测到）。",
  ["ring window %d already applied (seq %s)"] =
    "环窗口 %d 已应用（序列 %s）",
  ["ring loaded window %d"] = "已加载环窗口 %d",
  ["ring window %d already loaded"] = "环窗口 %d 已加载",
  ["ring window %d not applied (missing, stale, or disabled)"] =
    "环窗口 %d 未应用（缺失、过期或已禁用）",
  ["ring: %s  slots=%s  window=%s  lastWindow=%s"] =
    "环: %s  槽位=%s  窗口=%s  上次窗口=%s",
  ["live: seq=%s  items=%d  generated=%s"] =
    "实时: 序列=%s  物品=%d  生成=%s",
  ["usage: /tradepost ring count <n>"] =
    "用法: /tradepost ring count <n>",
  ["ring slots set to %d (reload to reset loaded slots)"] =
    "环槽位已设为 %d（/reload 以重置已加载的槽位）",

  -- Bridge ------------------------------------------------------------
  ["Auctionator bridge: unsupported Database layout"] =
    "Auctionator 桥接：不支持的数据库结构",
  ["Auctionator display bridge active (our prices replace Auctionator's)"] =
    "Auctionator 显示桥接已启用（我们的价格替换 Auctionator 的价格）",
  ["Auctionator bridge is not active"] = "Auctionator 桥接未启用",
  ["Auctionator display bridge off; TP tooltips re-enabled"] =
    "Auctionator 显示桥接已关闭；TP 提示信息已重新启用",
  ["Auctionator bridge: %s  (config=%s, TP tooltips=%s)"] =
    "Auctionator 桥接: %s  (配置=%s, TP 提示信息=%s)",
  ["Auctionator is not loaded"] = "Auctionator 未加载",
  ["bridgetest item=%s keys=%s"] = "桥接测试 物品=%s 键=%s",
  ["  our=%s  source=%s  ageSec=%s"] = "  我方=%s  来源=%s  时效秒=%s",
  ["  original=%s  ageDays=%s"] = "  原始=%s  时效天=%s",
  ["  current=%s  ageDays=%s"] = "  当前=%s  时效天=%s",
  ["  bridge=%s  tooltips=%s"] = "  桥接=%s  提示信息=%s",

  -- OneForAll ----------------------------------------------------------
  ["Auction prices, filters, watchlist and alerts."] =
    "拍卖价格、筛选、关注列表和提醒。",
  ["OneForAll is not available or disabled."] =
    "OneForAll 不可用或已禁用。",
  ["OneForAll panel registration failed: %s"] =
    "OneForAll 面板注册失败: %s",
  ["unknown error"] = "未知错误",

  -- Central / local ---------------------------------------------------
  ["base v%s"] = "基础 v%s",
  ["base none"] = "基础 无",
  ["live seq %s + %s"] = "实时序列 %s + %s",
  ["local prices cleared for %s"] = "已清除 %s 的本地价格",

  -- Export ------------------------------------------------------------
  ["SaveAddOns is not available; export will be written on /reload"] =
    "SaveAddOns 不可用；导出将在 /reload 时写入",
  ["export buffer cleared"] = "导出缓冲区已清除",
  ["local DB is empty; run /tradepost scan after the client throttle"] =
    "本地数据库为空；请在客户端限流结束后运行 /tradepost scan",
  ["exported %d local prices for %s (scan %s)"] =
    "已导出 %d 条本地价格，市场 %s（扫描 %s）",
  ["export: %d scan(s), last %s"] = "导出: %d 次扫描，上次 %s",
  [" (%d bytes)"] = " (%d 字节)",
  ["live flush: %s (C_AddOns.SaveAddOns)"] =
    "实时刷新: %s (C_AddOns.SaveAddOns)",
  ["last %s"] = "上次 %s",
  ["not yet"] = "尚未",
  ["SavedVariables: TRADEPOST_EXPORT (also written on /reload or logout)"] =
    "SavedVariables: TRADEPOST_EXPORT（也会在 /reload 或登出时写入）",

  -- Meta --------------------------------------------------------------
  ["metadata sync %s (%s synced)"] =
    "元数据同步 %s（已同步 %s）",
  ["finished"] = "已完成",
  ["complete"] = "完成",
  ["metadata: %d item(s) not cached yet; retry pass %d in 60s"] =
    "元数据: %d 件物品尚未缓存；第 %d 轮重试将在 60 秒后进行",
  ["metadata sync needs the TradePost companion (not detected)."] =
    "元数据同步需要 TradePost 伴侣程序（未检测到）。",
  ["admin full metadata sync is disabled. Enable it in /tradepost settings under Advanced / Admin first."] =
    "管理员完整元数据同步已禁用。请先在 /tradepost settings 的 高级 / 管理员 中启用。",
  ["metadata sync already ran today (%s); use /tradepost meta force to refresh now"] =
    "元数据同步今天已运行（%s）；使用 /tradepost meta force 立即刷新",
  ["metadata collection complete; waiting for the next SavedVariables flush"] =
    "元数据收集完成；等待下次 SavedVariables 刷新",
  ["no known items to sync yet; scan the auction house first."] =
    "尚无已知物品可同步；请先扫描拍卖行。",
  ["metadata sync started: %s queued, batch size %d"] =
    "元数据同步已启动: 已排队 %s，批次大小 %d",
  ["metadata sync stopped. Pending batch/queue data is kept."] =
    "元数据同步已停止。待处理的批次/队列数据已保留。",
  ["waiting for ack (timed out)"] = "等待确认（超时）",
  ["waiting for ack"] = "等待确认",
  ["paused"] = "已暂停",
  ["running"] = "运行中",
  ["enabled (idle)"] = "已启用（空闲）",
  ["Admin full sync: %s   Queued %d/%d   Synced %d   Details %d"] =
    "管理员完整同步: %s   已排队 %d/%d   已同步 %d   详情 %d",
  ["   Last run %s"] = "   上次运行 %s",
  ["   Batch %d (%d items)"] = "   批次 %d（%d 件物品）",
  ["   Batch %d"] = "   批次 %d",
  ["queue persists in TRADEPOST_META_QUEUE; details in TRADEPOST_ITEM_DETAILS"] =
    "队列保存在 TRADEPOST_META_QUEUE 中；详情保存在 TRADEPOST_ITEM_DETAILS 中",
  ["batches require a companion ack via TradePost_Ack_00..15; newly installed ack addons are only discovered after a client restart"] =
    "批次需要伴侣程序通过 TradePost_Ack_00..15 确认；新安装的确认插件仅在客户端重启后才会被发现",
  ["last full pass completed; use /tradepost meta force to requeue every item"] =
    "上次完整遍历已完成；使用 /tradepost meta force 将每个物品重新排队",
  ["  /tradepost meta missing [refresh]  fetch metadata/names missing for this client locale (admin)"] =
    "  /tradepost meta missing [refresh]  为此客户端语言获取缺失的元数据/名称（管理员）",
  ["requested missing item list from companion; wait a few seconds, then /reload and run /tradepost meta missing again"] =
    "已向配套程序请求缺失物品列表；请等待几秒，然后 /reload 并再次运行 /tradepost meta missing",
  ["no missing items returned by the companion; refreshing the list; wait a few seconds, then /reload and run /tradepost meta missing again"] =
    "配套程序未返回缺失物品；正在刷新列表；请等待几秒，然后 /reload 并再次运行 /tradepost meta missing",
  ["queued %d missing item(s) for this locale"] =
    "已为此语言排队 %d 件缺失物品",
}

local function fallback(_, key)
  return key
end

local L
if locale == "deDE" then
  L = setmetatable(de, { __index = fallback })
elseif locale == "zhCN" then
  L = setmetatable(zh, { __index = fallback })
else
  -- English is the key and the fallback for every other locale.
  L = setmetatable({}, { __index = fallback })
end
TP.L = L
