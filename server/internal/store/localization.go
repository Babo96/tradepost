package store

import (
	"fmt"
	"strings"
)

// Item names are stored in items.name (the legacy/canonical column) and in
// items.names, a JSON object keyed by client locale (enUS, enGB, zhCN, ...).
// English is always the base name. Chinese is displayed only for CN markets,
// next to the English name; other regions only see English.

const (
	LocaleEnglish           = "enUS"
	LocaleSimplifiedChinese = "zhCN"
)

// NormalizeItemLocale validates and normalizes a WoW client locale such as
// "enUS" or "zhCN". Unknown or malformed values return "".
func NormalizeItemLocale(locale string) string {
	locale = strings.TrimSpace(locale)
	if len(locale) != 4 {
		return ""
	}
	lang := strings.ToLower(locale[:2])
	region := strings.ToUpper(locale[2:])
	for _, r := range lang {
		if r < 'a' || r > 'z' {
			return ""
		}
	}
	for _, r := range region {
		if r < 'A' || r > 'Z' {
			return ""
		}
	}
	return lang + region
}

// IsEnglishLocale reports whether a normalized locale is an English client.
func IsEnglishLocale(locale string) bool {
	locale = NormalizeItemLocale(locale)
	return strings.HasPrefix(locale, "en")
}

// marketRegion returns the region prefix of a market key (eu, us, kr, tw, cn).
func marketRegion(market string) string {
	if idx := strings.IndexByte(market, ':'); idx > 0 {
		return market[:idx]
	}
	return market
}

// MarketUsesLocalizedName reports whether localized (Chinese) names should be
// returned for items on this market. Only the Simplified Chinese region (CN)
// displays localized names; us/eu/kr/tw show English only.
func MarketUsesLocalizedName(market string) bool {
	return marketRegion(market) == "cn"
}

// LocaleForMarket derives the data locale from the user-supplied auction
// house market region, not from the client's UI locale: CN uploads are stored
// as Simplified Chinese; every other region is stored as English.
func LocaleForMarket(market string) string {
	if MarketUsesLocalizedName(market) {
		return LocaleSimplifiedChinese
	}
	return LocaleEnglish
}

// EnglishItemName picks the English display name from a names map, falling
// back to the legacy name column only for rows without any locale map yet.
func EnglishItemName(name string, names map[string]string) string {
	for _, key := range []string{"enUS", "enGB", "en"} {
		if value := strings.TrimSpace(names[key]); value != "" {
			return value
		}
	}
	if len(names) == 0 {
		return strings.TrimSpace(name)
	}
	return ""
}

// LocalizedItemName returns the localized name for a market, if that region
// displays localized names.
func LocalizedItemName(names map[string]string, market string) string {
	if !MarketUsesLocalizedName(market) {
		return ""
	}
	for _, key := range []string{LocaleSimplifiedChinese, "zh"} {
		if value := strings.TrimSpace(names[key]); value != "" {
			return value
		}
	}
	return ""
}

// englishItemNameSQL is the SQL counterpart of EnglishItemName for alias.
func englishItemNameSQL(alias string) string {
	return fmt.Sprintf(
		"COALESCE(NULLIF(%[1]s.names->>'enUS',''), NULLIF(%[1]s.names->>'enGB',''), NULLIF(%[1]s.names->>'en',''), CASE WHEN COALESCE(%[1]s.names,'{}'::jsonb) = '{}'::jsonb THEN %[1]s.name ELSE '' END)",
		alias,
	)
}

// localizedItemNameSQL is the SQL counterpart of LocalizedItemName for alias.
func localizedItemNameSQL(alias string) string {
	return fmt.Sprintf(
		"COALESCE(NULLIF(%[1]s.names->>'zhCN',''), NULLIF(%[1]s.names->>'zh',''), '')",
		alias,
	)
}

// localizedNameExprForMarket returns the SQL expression for a market's
// localized display name, or an empty string when the region does not show
// localized names.
func localizedNameExprForMarket(market string) string {
	if MarketUsesLocalizedName(market) {
		return localizedItemNameSQL("i")
	}
	return "''::text"
}

// displayNameSQL returns the primary sort/display name for a market.
func displayNameSQL(alias, market string) string {
	if MarketUsesLocalizedName(market) {
		return fmt.Sprintf("COALESCE(NULLIF(%s,''), %s)", localizedItemNameSQL(alias), englishItemNameSQL(alias))
	}
	return englishItemNameSQL(alias)
}
