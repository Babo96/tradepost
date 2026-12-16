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
}

local function fallback(_, key)
  return key
end

local L
if locale == "deDE" then
  L = setmetatable(de, { __index = fallback })
else
  -- English is the key and the fallback for every other locale.
  L = setmetatable({}, { __index = fallback })
end
TP.L = L
